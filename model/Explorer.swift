// swiftc -O model/Explorer.swift film/Rig.swift -o .build/explorer && .build/explorer
// Run from project root after the frequency sweep and speech timing stage.
import Foundation
import CoreGraphics
import ImageIO

private func read(_ file: String) throws -> String {
    try String(contentsOfFile: file,encoding: .utf8)
}
private func table(_ file: String, separator: Character = ",") throws -> [[String]] {
    try read(file).split(whereSeparator: \.isNewline).map { $0.split(separator: separator).map(String.init) }
}
private func pairPoster() -> String {
    let w = 1536, h = 864
    let space = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data:nil, width:w, height:h, bitsPerComponent:8, bytesPerRow:w*4,
                        space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.translateBy(x:0, y:CGFloat(h)); ctx.scaleBy(x:1, y:-1)
    ctx.setFillColor(red:0.026,green:0.077,blue:0.128,alpha:1)
    ctx.fill(CGRect(x:0,y:0,width:w,height:h))
    func glow(_ x:CGFloat, _ y:CGFloat, _ r:CGFloat,_ g:CGFloat,_ b:CGFloat) {
        let grad = CGGradient(colorSpace:space, colorComponents:[r,g,b,0.2,r,g,b,0],locations:[0,1],count:2)!
        let p=CGPoint(x:x,y:y)
        ctx.drawRadialGradient(grad,startCenter:p,startRadius:10,endCenter:p,endRadius:610,options:[])
    }
    glow(380,395,0.17,0.86,0.81); glow(1160,395,0.97,0.57,0.26)
    ctx.setStrokeColor(red:0.58,green:0.77,blue:0.84,alpha:0.14)
    ctx.setLineWidth(1.25)
    for i in -32...32 {
        let x = CGFloat(i)*82
        for j:CGFloat in [-1,1] {
            ctx.move(to:CGPoint(x:x,y:440))
            ctx.addLine(to:CGPoint(x:x+j*1100,y:864))
        }
    }
    ctx.strokePath()
    for j in [0,1] {
        drawRig(ctx,rect:CGRect(x:22+j*798,y:106,width:694,height:624),
                suspended:j==1,azimuth:0.59,elevation:0.37,motion:0,explode:0.07,emphasis:0)
    }
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data as CFMutableData,"public.jpeg" as CFString,1,nil)!
    let quality=[kCGImageDestinationLossyCompressionQuality:0.92] as CFDictionary
    CGImageDestinationAddImage(dest,ctx.makeImage()!,quality)
    precondition(CGImageDestinationFinalize(dest))
    return (data as Data).base64EncodedString()
}

@main struct Explorer {
    static func main() throws {
        let summary = try read("results/summary.txt").split(whereSeparator:\.isNewline)
        func coefficients(_ rig:String)->[Double] {
            let row=summary.first { $0.hasPrefix(rig+" 1 modes") }!
            return row.components(separatedBy:"|")[1].split(separator:" ").dropFirst().map{ Double($0)! }
        }
        let d=coefficients("D"), s=coefficients("S")
        let nominal=[d[0],s[0],d[1],s[1]]
        let sweep=try table("results/sweep.csv")
        let equal=sweep.first { $0[0]=="same_fh_Hz" && Double($0[1])==1.2 }![2...5].map{Double($0)!}
        let peaks=summary.filter{$0.hasPrefix("pulse ")}.map { $0.split(separator:" ").suffix(4).map{Double($0)!} }
        let frf=try table("results/frf.csv").dropFirst()
        let data=try ["D","S"].map { rig -> [String:Any] in
            let time=try table("results/pulse_"+rig+".csv").dropFirst().filter { Double($0[0])!<=6 }
            let freq=frf.filter { $0[0]==rig && $0[1]=="1" }
            precondition(time.count==1201 && freq.count==901)
            return [
                "time":time.map{[Double($0[0])!,Double($0[1])!]},
                "frf":freq.map{[Double($0[2])!,Double($0[3])!,Double($0[4])!]}
            ]
        }
        let sample=try table("results/uncertainty.csv").dropFirst().map{Double($0.last!)!}.sorted()
        precondition(sample.count==500)
        let quantiles=[0.05,0.5,0.95].map{ sample[Int(Double(sample.count-1)*$0)] }
        let timeline=try table(".build/timeline.tsv",separator:"\t")
        var chapters=[String:Double]()
        for line in timeline where chapters[line[0]]==nil { chapters[line[0]]=Double(line[1])! }
        let duration=Double(timeline.last![2])!
        func clock(_ t:Double)->String {String(format:"%02d:%02d",Int(t)/60,Int(t)%60)}
        var html=try read("model/Explorer.html")
        for shot in ["intro","axes","floor","mix","choose"] {
            let t=chapters[shot]!
            html=html.replacingOccurrences(of:"@SEC_\(shot)@",with:String(t))
                     .replacingOccurrences(of:"@AT_\(shot)@",with:clock(t))
        }
        // Check against the nominal two-input CSV. Precision there is six significant digits.
        let mix=try table("results/mix.csv").dropFirst()
        for row in mix {
            for j in 0...1 {
                let computed=hypot(nominal[j]*100,nominal[j+2]*Double(row[0])!)
                precondition(abs(computed-Double(row[j+1])!)<0.001)
            }
        }
        let ctrl=try table("results/control.csv").filter{$0[0]=="matched"}
        let tuned=[ctrl[0][4],ctrl[1][4],ctrl[0][5],ctrl[1][5]].map{ Double($0)! }
        let payload:[String:Any]=["base":nominal,"tuned":tuned,"equal":equal,"data":data,"peaks":peaks,"q":quantiles]
        let json=try JSONSerialization.data(withJSONObject:payload,options:[.sortedKeys])
        html=html.replacingOccurrences(of:"@MODEL@",with:String(data:json,encoding:.utf8)!)
                 .replacingOccurrences(of:"@LENGTH@",with:clock(duration.rounded()))
                 .replacingOccurrences(of:"@COVER@",with:pairPoster())
        let output="output/研究导览.html"
        try html.write(toFile:output,atomically:true,encoding:.utf8)
        print("\(output)  \(html.utf8.count) bytes  \(mix.count) validated RMS pairs  \(chapters.count) shots")
    }
}
