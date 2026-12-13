// Decode the finished movie and save samples for visual and audio checks.
import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
let src=URL(fileURLWithPath:"output/AVIS.mp4")
let a=AVURLAsset(url:src,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
let movie=try await a.loadTracks(withMediaType:.video)[0],voice=try await a.loadTracks(withMediaType:.audio)[0]
let size=try await movie.load(.naturalSize),fps=try await movie.load(.nominalFrameRate)
let vt=try await movie.load(.timeRange).duration.seconds,at=try await voice.load(.timeRange).duration.seconds
let cues=try String(contentsOfFile:".build/timeline.tsv",encoding:.utf8).split(separator:"\n").map{$0.split(separator:"\t")}
let final=Double(cues.last![2])!
precondition(size.width==1920 && size.height==1080 && fps==24 && abs(vt-at)<0.05 && abs(at-final)<0.05)
print("Video \(size), fps \(fps), duration \(vt), audio \(at)")
let vr=try AVAssetReader(asset:a)
let output=AVAssetReaderTrackOutput(track:movie,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
output.alwaysCopiesSampleData=false;vr.add(output);precondition(vr.startReading())
var n=0,low=255,high=0
while vr.status == .reading {
    autoreleasepool {
        if let sample=output.copyNextSampleBuffer(){
            let t=CMSampleBufferGetPresentationTimeStamp(sample).seconds
            precondition(abs(t-Double(n)/24)<0.002)
            let img=CMSampleBufferGetImageBuffer(sample)!
            if n%24==12 {
                CVPixelBufferLockBaseAddress(img,.readOnly)
                let pitch=CVPixelBufferGetBytesPerRowOfPlane(img,0),p=CVPixelBufferGetBaseAddressOfPlane(img,0)!.assumingMemoryBound(to:UInt8.self)
                var maxY=0,minY=255
                for j in stride(from:5,to:1080,by:12){for i in stride(from:3,to:1920,by:12){let x=Int(p[j*pitch+i]);maxY=max(x,maxY);minY=min(x,minY)}}
                if t<vt-1.6 {low=min(low,maxY-minY);high=max(high,maxY-minY)}
                CVPixelBufferUnlockBaseAddress(img,.readOnly)
            }
            n+=1
        }
    }
}
precondition(vr.status == .completed && n==Int(ceil(final*24)) && low>15)
print("Decoded \(n) frames, sampled luma range min/max \(low) \(high)")
let snapshots=AVAssetImageGenerator(asset:a)
snapshots.maximumSize=CGSize(width:1056,height:594)
for idx in [0,18,31,44,54,63] {
    let t = Int((Double(cues[idx][1])! + Double(cues[idx][2])!) * 0.5)
    let img=try await snapshots.image(at:CMTime(seconds:Double(t),preferredTimescale:24)).image
    let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:".build/check\(t).jpg") as CFURL,"public.jpeg" as CFString,1,nil)!
    CGImageDestinationAddImage(dest,img,nil);precondition(CGImageDestinationFinalize(dest))
}
let ar=try AVAssetReader(asset:a)
let ao=AVAssetReaderTrackOutput(track:voice,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM, AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false])
ar.add(ao);precondition(ar.startReading())
var energy=[Double](repeating:0,count:cues.count),count=0,peak=0,ci=0,excerpt=Data()
while ar.status == .reading {
    autoreleasepool{
        if let buf=ao.copyNextSampleBuffer(),let data=CMSampleBufferGetDataBuffer(buf) {
            let length=CMBlockBufferGetDataLength(data)
            var a=[Int16](repeating:0,count:length/2)
            let ok=a.withUnsafeMutableBytes{ CMBlockBufferCopyDataBytes(data,atOffset:0,dataLength:length,destination:$0.baseAddress!) }
            precondition(ok==kCMBlockBufferNoErr)
            let t=CMSampleBufferGetPresentationTimeStamp(buf).seconds
            if ci+1<cues.count && t>Double(cues[ci][2])!{ci+=1}
            for v in a{peak=max(peak,abs(Int(v)));energy[ci]+=pow(Double(v)/32768,2);count+=1}
            if (t>0.4 && t<Double(cues[2][2])!) || (t>Double(cues[44][1])! && t<Double(cues[44][2])!){
                for i in stride(from:0,to:a.count,by:4){var x=a[i];withUnsafeBytes(of:&x){excerpt.append(contentsOf:$0)}}
            }
        }
    }
}
precondition(ar.status == .completed && ci==cues.count-1 && energy.min()!>1 && peak<32767)
print("Decoded \(count) PCM values, \(energy.count) voiced intervals above threshold, peak \(peak)/32768")
var wav=Data()
func s(_ x:String){wav.append(x.data(using:.ascii)!)}
func u(_ x:Int,_ bytes:Int=4){for k in 0..<bytes{wav.append(UInt8((x>>(8*k))&255))}}
s("RIFF");u(36+excerpt.count);s("WAVEfmt ");u(16);u(1,2);u(1,2);u(22050);u(44100);u(2,2);u(16,2);s("data");u(excerpt.count);wav.append(excerpt)
try wav.write(to:URL(fileURLWithPath:".build/excerpt.wav"))
