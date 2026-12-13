// macOS • swiftc -O film/Mux.swift -o .build/mux && .build/mux [video.mp4 mix.wav out.mp4]
import AVFoundation
import CryptoKit
import Foundation

struct MuxFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func require(_ ok: Bool, _ message: String) throws {
    if !ok { throw MuxFailure(message) }
}
func asset(_ url: URL) -> AVURLAsset {
    AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
}
func track(_ asset: AVAsset, _ type: AVMediaType) async throws -> AVAssetTrack {
    guard let t = try await asset.loadTracks(withMediaType: type).first else {
        throw MuxFailure("Missing \(type.rawValue) track")
    }
    return t
}

// Hash the compressed video samples. MP4 headers and interleaving may differ.
struct Payload {
    var hash = SHA256()
    var count = 0
    mutating func add(_ sample: CMSampleBuffer) throws {
        // Zero-sample buffers carry edit-list metadata. Forward them but hash only media.
        if CMSampleBufferGetNumSamples(sample) == 0 { return }
        guard let block = CMSampleBufferGetDataBuffer(sample) else {
            throw MuxFailure("Missing compressed video payload")
        }
        let n = CMBlockBufferGetDataLength(block)
        var data = Data(count:n)
        let status = data.withUnsafeMutableBytes { p in
            CMBlockBufferCopyDataBytes(block, atOffset:0, dataLength:n, destination:p.baseAddress!)
        }
        try require(status == noErr, "Cannot read compressed frame")
        hash.update(data:data)
        count += CMSampleBufferGetNumSamples(sample)
    }
}

func run(_ videoURL: URL, _ soundURL: URL, _ dest: URL) async throws {
    let fm = FileManager.default
    try require(dest != videoURL && dest != soundURL, "Use a distinct output path")
    let dir = dest.deletingLastPathComponent()
    try fm.createDirectory(at:dir, withIntermediateDirectories:true)
    let tmp = dir.appendingPathComponent(".mux-\(UUID().uuidString).mp4")
    defer { try? fm.removeItem(at:tmp) }

    let v = asset(videoURL), a = asset(soundURL)
    let vt = try await track(v,.video), at = try await track(a,.audio)
    let vd = try await vt.load(.timeRange).duration.seconds, ad = try await at.load(.timeRange).duration.seconds
    try require(vd > 0 && ad > 0 && abs(vd - ad) < 0.15,
                "Duration mismatch: video \(vd)s, audio \(ad)s")
    let vr = try AVAssetReader(asset:v), ar = try AVAssetReader(asset:a)
    let vo = AVAssetReaderTrackOutput(track:vt, outputSettings:nil)
    let ao = AVAssetReaderTrackOutput(track:at, outputSettings:nil)
    try require(vr.canAdd(vo) && ar.canAdd(ao), "Cannot configure input tracks")
    vr.add(vo)
    ar.add(ao)
    let w = try AVAssetWriter(outputURL:tmp,fileType:.mp4)
    w.shouldOptimizeForNetworkUse = true
    guard let hint = try await vt.load(.formatDescriptions).first else { throw MuxFailure("Missing video format") }
    let vi = AVAssetWriterInput(mediaType:.video, outputSettings:nil,
                                sourceFormatHint:hint)
    vi.transform = try await vt.load(.preferredTransform)
    vi.mediaTimeScale = try await vt.load(.naturalTimeScale)
    let ai = AVAssetWriterInput(mediaType:.audio, outputSettings:[
        AVFormatIDKey:kAudioFormatMPEG4AAC, AVNumberOfChannelsKey:2,
        AVSampleRateKey:44100.0, AVEncoderBitRateKey:192000])
    try require(w.canAdd(vi) && w.canAdd(ai), "Cannot pass video through to MP4 or configure AAC")
    w.add(vi)
    w.add(ai)
    guard vr.startReading(), ar.startReading(), w.startWriting() else {
        throw vr.error ?? ar.error ?? w.error ?? MuxFailure("Cannot start media pipeline")
    }
    w.startSession(atSourceTime:.zero)
    var src = Payload()
    var doneV = false, doneA = false
    var lastActivity = ProcessInfo.processInfo.systemUptime
    while !doneV || !doneA {
        let progress = try autoreleasepool { () throws -> Bool in
            var advanced = false
            if !doneV && vi.isReadyForMoreMediaData {
                if let frame = vo.copyNextSampleBuffer() {
                    try src.add(frame)
                    guard vi.append(frame) else { throw w.error ?? MuxFailure("Video append failed") }
                } else {
                    guard vr.status == .completed else { throw vr.error ?? MuxFailure("Video read failed") }
                    vi.markAsFinished()
                    doneV = true
                }
                advanced = true
            }
            if !doneA && ai.isReadyForMoreMediaData {
                if let packet = ao.copyNextSampleBuffer() {
                    guard ai.append(packet) else { throw w.error ?? MuxFailure("Audio append failed") }
                } else {
                    guard ar.status == .completed else { throw ar.error ?? MuxFailure("Audio read failed") }
                    ai.markAsFinished()
                    doneA = true
                }
                advanced = true
            }
            return advanced
        }
        let now = ProcessInfo.processInfo.systemUptime
        if progress { lastActivity = now }
        else {
            guard w.status == .writing && now - lastActivity < 60 else {
                throw w.error ?? MuxFailure("MP4 writer stalled")
            }
            try await Task.sleep(nanoseconds:1_000_000)
        }
    }
    await w.finishWriting()
    guard w.status == .completed else { throw w.error ?? MuxFailure("MP4 finalization failed") }

    let final = asset(tmp)
    let video = try await track(final,.video), audio = try await track(final,.audio)
    let videoLen = try await video.load(.timeRange).duration.seconds, audioLen = try await audio.load(.timeRange).duration.seconds
    try require(abs(videoLen-vd) < 0.05 && abs(audioLen-ad) < 0.05, "Output duration changed")
    guard let format = try await audio.load(.formatDescriptions).first,
          CMFormatDescriptionGetMediaSubType(format) == kAudioFormatMPEG4AAC
    else { throw MuxFailure("Expected AAC output") }
    let verify = try AVAssetReader(asset:final)
    let out = AVAssetReaderTrackOutput(track:video,outputSettings:nil)
    verify.add(out)
    guard verify.startReading() else { throw verify.error ?? MuxFailure("Cannot verify MP4") }
    var dst = Payload()
    while verify.status == .reading {
        try autoreleasepool {
            if let frame = out.copyNextSampleBuffer() { try dst.add(frame) }
        }
    }
    let fingerprint = src.hash.finalize()
    try require(verify.status == .completed && dst.count > 0 && dst.count == src.count &&
                dst.hash.finalize() == fingerprint, "Video samples changed during mux")
    if fm.fileExists(atPath:dest.path) { _ = try fm.replaceItemAt(dest,withItemAt:tmp) }
    else { try fm.moveItem(at:tmp,to:dest) }
    print(String(format:"Verified %d original video samples, %.3fs video / %.3fs AAC", dst.count, videoLen, audioLen))
    print("Video payload \(fingerprint)\n\(dest.path)")
}

do {
    let args = Array(CommandLine.arguments.dropFirst())
    try require(args.isEmpty || args.count == 3, "Usage: mux [video.mp4 mix.wav out.mp4]")
    let paths = args.isEmpty ? [".build/silent.mp4",".build/mix.wav","output/AVIS.mp4"] : args
    let urls = paths.map { URL(fileURLWithPath:$0).standardizedFileURL }
    try await run(urls[0], urls[1], urls[2])
} catch {
    fputs("mux: \(error.localizedDescription)\n",stderr)
    exit(1)
}
