// Chinese commentary and an original, procedurally scored stereo soundtrack.
// swiftc -O film/Sound.swift -o .build/sound && .build/sound [film/script.tsv]
// Source audio is read from film/breeze/*.wav, rendered on the HPC Breeze TTS 2 deployment.
import Foundation
import AVFoundation

let fm = FileManager.default
let sr = 44_100
let clock = Double(sr)
let tau = 2.0 * Double.pi
let filename = CommandLine.arguments.dropFirst().first ?? "film/script.tsv"
let locale = Locale(identifier: "en_US_POSIX")
func frames(_ seconds: Double) -> Int { Int((seconds * clock).rounded()) }
func seconds(_ n: Int) -> Double { Double(n) / clock }
func fixed(_ n: Int) -> String { String(format: "%.6f", locale: locale, seconds(n)) }
func stamp(_ n: Int) -> String {
    let ms = Int((seconds(n) * 1000).rounded())
    return String(format: "%02d:%02d:%02d,%03d", ms / 3600000, ms / 60000 % 60, ms / 1000 % 60, ms % 1000)
}
func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw NSError(domain: "AVIS.Sound", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
}
// Each WAV is a separate synthesis from the same synthetic reference voice.
// Match both text and clip number to prevent accidental use of stale recordings.
let inventory = try String(contentsOfFile:"film/breeze/lines.tsv",encoding:.utf8).split(separator:"\n").map{$0.components(separatedBy:"\t")}
func narration(_ index:Int,_ phrase: String) throws -> [Float] {
    let stem = String(format:"%03d",index+1)
    try require(index < inventory.count && inventory[index].count==3 && inventory[index][0]==stem && inventory[index][2]==phrase,"Breeze transcript mismatch in \(stem)")
    let url=URL(fileURLWithPath:"film/breeze/\(stem).wav")
    let reader = try AVAudioFile(forReading:url, commonFormat:.pcmFormatFloat32, interleaved:false)
    try require(reader.processingFormat.sampleRate==24000 && reader.processingFormat.channelCount==1,"Expected mono Breeze WAV in \(stem)")
    let fs = reader.processingFormat.sampleRate
    let buffer = AVAudioPCMBuffer(pcmFormat: reader.processingFormat, frameCapacity: AVAudioFrameCount(reader.length))!
    try reader.read(into: buffer)
    let p = buffer.floatChannelData![0]
    let n = Int(buffer.frameLength)
    var a = 0, b = n
    while a < b && abs(p[a]) < 0.0035 { a += 1 }
    while b > a && abs(p[b-1]) < 0.0035 { b -= 1 }
    try require(b > a, "The Breeze voice returned silence: \(phrase)")
    a = max(0, a - Int(fs * 0.070))
    b = min(n, b + Int(fs * 0.105))
    let count = b - a
    var raw = [Double](repeating: 0, count: count + 20)
    // 2nd-order 65 Hz Butterworth high-pass. Compute on the source clock.
    let k = tan(Double.pi * 65.0 / fs)
    let c = 1.0 / (1.0 + sqrt(2.0)*k + k*k)
    let a1 = 2.0 * (k*k - 1.0) * c
    let a2 = (1.0 - sqrt(2.0)*k + k*k) * c
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
    var rms = 0.0, active = 0, energy = 0.0
    let window = Int(fs / 40.0)
    for i in 0..<count {
        let x = Double(p[a+i])
        let y = c * (x - 2.0*x1 + x2) - a1*y1 - a2*y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        let edge = min(1.0, Double(min(i,count-1-i)) / (fs * 0.005))
        raw[i+10] = y * edge
        energy += y*y
        if (i+1) % window == 0 {
            if energy > Double(window) * 0.00004 { rms += energy; active += window }
            energy = 0
        }
    }
    try require(active > 0, "Voice level too low: \(phrase)")
    let gain = min(6.0, 0.113 / sqrt(rms / Double(active)))
    // Windowed sinc interpolation. Cache 128 fractional offsets for arbitrary system voices.
    let table: [[Double]] = (0..<128).map { phase in
        let kernel: [Double] = (-7...8).map { j in
            let d = Double(j) - Double(phase)/128.0
            let sinc = abs(d) < 1e-10 ? 1.0 : sin(Double.pi*d) / (Double.pi*d)
            return sinc * 0.5 * (1.0 + cos(Double.pi * d / 8.0))
        }
        let norm = kernel.reduce(0,+)
        return kernel.map { $0 / norm }
    }
    var output = [Float](repeating: 0, count: frames(Double(count)/fs))
    for i in output.indices {
        let u = Double(i) * fs / clock
        let j = Int(u)
        let phase = Int((u - Double(j))*128.0)
        var sample = 0.0
        if phase == 0 { sample = raw[j+10] }
        else {
            let taps = table[phase]
            for m in 0..<16 { sample += raw[j+3+m] * taps[m] }
        }
        output[i] = Float(sample * gain)
    }
    // Restrict overlong, near-silent internal gaps without changing speech speed.
    let win=frames(0.01)
    var firstQuiet:Int?=nil
    var cuts:[Range<Int>]=[]
    for h in stride(from:0,through:output.count-win,by:win) {
        var power:Float=0
        for j in h..<(h+win) { power += output[j]*output[j] }
        if power < 0.00000225*Float(win) {
            if firstQuiet==nil {firstQuiet=h}
        } else if let x=firstQuiet {
            if x>0 && h-x>frames(0.53) {
                // Preserve both sides including natural breaths and short closures.
                cuts.append((x+frames(0.21))..<(h-frames(0.21)))
            }
            firstQuiet=nil
        }
    }
    for cut in cuts.reversed(){
        let fade=frames(0.008)
        for j in 0..<fade {
            let k=Float(j)/Float(fade)
            output[cut.lowerBound-fade+j] *= 1-k
            output[cut.upperBound+j] *= k
        }
        output.removeSubrange(cut)
    }
    print(String(format:"Cue %03d  raw %.3f s  voiced %.3f s  cuts %d  gain %.2f",index+1,Double(n)/fs,seconds(output.count),cuts.count,gain))
    return output
}

struct Cue {
    var shot: String, text: String
    var start: Int, end: Int, voiceIn: Int, voiceOut: Int
}

typealias Pair = SIMD2<Float>
func hz(_ midi: Int) -> Double { 440.0 * exp2((Double(midi) - 69.0) / 12.0) }

// Distant strings, soft electric keys and sine bass share the same bank of oscillators.
// Per-partial panning, envelope and drift keep the voice's centre band clear.
struct Score {
    var field: [Pair]
    let length: Double
    init(_ count: Int) {
        field = [Pair](repeating: .zero, count: count)
        length = seconds(count)
    }
    mutating func tone(_ t: Double, _ duration: Double, _ frequency: Double, _ level: Double, _ pan: Double,
                       _ attack: Double, _ release: Double, _ decay: Double = 0.0, _ phase: Double = 0) {
        let start = frames(t), len = frames(duration)
        let final = min(start + len, field.count)
        if start >= final || start < 0 { return }
        let stereo = Pair(Float(sqrt(1.0-pan)*level),Float(sqrt(1.0+pan)*level))
        let w = tau * frequency / clock, damp = exp(-decay / clock)
        let r1 = 2.0*cos(w)*damp, r2 = damp*damp
        var p1 = sin(phase-w) / damp, p2 = sin(phase-2.0*w) / r2
        let aa = 1.0 / max(1,attack * clock), rr = 1.0 / max(1,release * clock)
        for index in start..<final {
            let f = min(1.0, min(Double(index-start)*aa, Double(start+len-1-index)*rr))
            let env = f*f*(3.0-2.0*f)
            let p = r1*p1 - r2*p2
            field[index] += stereo * Float(p * env)
            p2 = p1; p1 = p
        }
    }
    mutating func key(_ t: Double, _ pitch: Int, _ amp: Double, _ pan: Double) {
        let f = hz(pitch)
        tone(t, 2.5, f, amp, pan, 0.024, 0.52, 2.25)
        tone(t, 1.25, f * 2.002, amp * 0.23, -pan, 0.012, 0.35, 3.9)
        tone(t+0.231, 1.7, f * 0.999, amp * 0.21, -pan, 0.07, 0.47, 2.65)
    }
    mutating func compose(_ markers: [Int]) {
        let beat = 60.0 / 82.0
        let chords = [
            [38, 57, 62, 65, 76], [34, 53, 57, 62, 72], [41, 53, 60, 64, 69], [36, 55, 60, 62, 76],
            [38, 57, 62, 65, 72], [31, 53, 58, 62, 69], [34, 53, 57, 62, 72], [36, 55, 60, 64, 74]
        ]
        let phrase = [1, 3, 2, 4, 3, 1, 2, 3]
        var bar = 0
        var t = 0.0
        while t < length {
            let notes = chords[bar % chords.count]
            let air = [0.86, 1.0, 0.79, 0.64][(bar / 4) % 4]
            let hold = beat * 8
            let root = hz(notes[0])
            tone(t, hold + 0.48, root, 0.020 * air, 0, 0.36, 1.0, 0.055)
            tone(t, hold + 0.65, root*2, 0.008 * air, 0, 0.53, 1.07, 0.09)
            for j in 1...4 {
                let f = hz(notes[j])
                let side = ((j+bar) % 2 == 0) ? 0.62 : -0.62
                let v = air * (j == 4 ? 0.0036 : 0.0065)
                tone(t, hold + 1.64, f, v, side, 1.32, 1.81, 0, Double(bar+j))
                tone(t, hold + 1.38, f*1.0019, v*0.83, -side, 1.18, 1.68)
            }
            if bar % 8 != 6 {
                for j in 0..<8 where j % 2 == 0 || (j+bar) % 3 == 1 {
                    let offset = beat * (Double(j) + (j % 2 == 0 ? 0.0 : 0.5))
                    let pitch = notes[phrase[(j+bar*2) % 8]]
                    key(t+offset, pitch, air * (j == 0 ? 0.014 : 0.0095), j % 3 == 0 ? -0.44 : 0.45)
                }
            }
            if bar % 8 != 7 {
                for j in 0..<4 {
                    let start = t + Double(j)*beat*2
                    tone(start, 0.46, root, 0.016, 0, 0.018, 0.24, 8.1)
                    tone(start, 0.28, root*2, 0.006, 0, 0.014, 0.14, 12.0)
                }
            }
            t += hold; bar += 1
        }
        // A short glass-like two-note figure at shot boundaries. Use local harmony.
        for (index, mark) in markers.enumerated() {
            let s = seconds(mark)
            let chord = chords[Int(s / (8*beat)) % chords.count]
            let p = index % 2 == 0 ? -0.47 : 0.47
            let gain = index == 0 ? 0.038 : 0.020
            let f = hz(chord[2])
            if s >= 0.48 { tone(s-0.45, 0.70, f*0.5, 0.013, -p, 0.43, 0.27) }
            tone(s, 1.47, f*2, gain, p, 0.017, 0.4, 3.95)
            tone(s+0.090, 1.64, hz(chord[3]+12), gain*0.56, -p, 0.03, 0.6, 3.0)
            tone(s+0.015, 0.64, f*4.008, gain*0.17, -p, 0.012, 0.22, 6.0)
        }
    }
}

// Stereo PCM written in bounded blocks. Match gain across sentences and leave
// headroom below full scale for AAC reconstruction. Only the music fades at the ends.
func render(_ wave: [Float], _ cues: [Cue], _ changes: [Int]) throws {
    var score = Score(wave.count)
    score.compose(changes)
    let url = URL(fileURLWithPath: ".build/mix.wav")
    let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: clock, channels: 2, interleaved: true)!
    let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    let window = 16_384
    let block = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(window))!
    let out = block.floatChannelData!
    var peak: Float = 0, total = 0.0, music = 0.0, speech = 0.0, c = 0
    for start in stride(from: 0, to: wave.count, by: window) {
        let count = min(window,wave.count-start)
        block.frameLength = AVAudioFrameCount(count)
        for j in 0..<count {
            let i = start+j
            if i >= cues[c].end && c+1 < cues.count { c += 1 }
            let cue = cues[c]
            let gap = max(0,max(cue.voiceIn-i, i-cue.voiceOut))
            let pump = min(1.0, seconds(gap) / 0.41)
            let fade = min(1.0, min(seconds(i)/0.12, seconds(wave.count-i-1)/1.75))
            let gain = (0.77 + 0.42 * pump*pump*(3-2*pump)) * fade*fade*(3-2*fade)
            let bed = score.field[i] * Float(gain)
            let sum = bed + Pair(repeating: wave[i])
            let level = max(abs(sum.x),abs(sum.y))
            let ceiling: Float = 0.84
            var factor: Float = 1
            if level > 0.57 { factor = (0.57 + (ceiling-0.57)*tanh((level-0.57)/(ceiling-0.57))) / level }
            let y = sum * factor
            out[0][j] = y.x; out[1][j] = y.y
            peak = max(peak,level*factor)
            total += Double(y.x*y.x + y.y*y.y)*0.5
            music += Double(bed.x*bed.x + bed.y*bed.y)*0.5
            speech += Double(wave[i]*wave[i])
        }
        try file.write(from:block)
    }
    func db(_ x: Double) -> Double { 10.0*log10(x/Double(wave.count)) }
    print(String(format:"Mix peak %.2f dBFS, RMS %.2f dBFS, narration %.2f dBFS, score %.2f dBFS",20.0*log10(Double(peak)),db(total),db(speech),db(music)))
}
func run() throws {
    for dir in ["output"] { try fm.createDirectory(atPath: dir, withIntermediateDirectories:true) }
    let lines = try String(contentsOfFile: filename, encoding: .utf8).split(whereSeparator: { $0.isNewline })
    var cues = [Cue](), changes = [Int](), wave = [Float]()
    var timeline = "", srt = ""
    for (i,line) in lines.enumerated() {
        let parts = line.components(separatedBy:"\t").map { $0.trimmingCharacters(in:.whitespaces) }
        guard parts.count == 4, let pause = Double(parts[3]), pause.isFinite, pause >= 0, pause <= 120,
              !parts[0].isEmpty, !parts[1].isEmpty, !parts[2].isEmpty else {
            throw NSError(domain:"AVIS.Sound", code:2,userInfo:[NSLocalizedDescriptionKey:"Expected shot TAB subtitle TAB narration TAB pause at line \(i+1)"])
        }
        let shot = parts[0], caption = parts[1]
        let start = wave.count
        let transition = cues.last?.shot != shot
        if transition { changes.append(start) }
        let lead = i == 0 ? 0.65 : transition ? 0.18 : 0.0
        wave.append(contentsOf: repeatElement(Float.zero,count:frames(lead)))
        let voiceIn = wave.count
        let samples = try autoreleasepool { try narration(i,parts[2]) }
        wave.append(contentsOf:samples)
        let voiceOut = wave.count
        wave.append(contentsOf: repeatElement(Float.zero,count:frames(pause)))
        let end = wave.count
        cues.append(Cue(shot:shot,text:caption,start:start,end:end,voiceIn:voiceIn,voiceOut:voiceOut))
        timeline += "\(shot)\t\(fixed(start))\t\(fixed(end))\t\(caption)\n"
        srt += "\(i+1)\n\(stamp(voiceIn)) --> \(stamp(min(end,voiceOut+frames(0.32))))\n\(caption)\n\n"
        if (i+1) % 10 == 0 || i == lines.count-1 { print("\(i+1)/\(lines.count)  \(shot)  \(stamp(end))"); fflush(stdout) }
    }
    try require(!cues.isEmpty,"Empty shot list")
    try timeline.write(toFile: ".build/timeline.tsv", atomically:true, encoding:.utf8)
    try srt.write(toFile: "output/旁白.srt", atomically:true, encoding:.utf8)
    print("\(changes.count) shots, \(wave.count) frames, \(fixed(wave.count)) s")
    fflush(stdout)
    try render(wave,cues,changes)
}
do { try run() } catch { fputs("\(error.localizedDescription)\n",stderr); exit(1) }
