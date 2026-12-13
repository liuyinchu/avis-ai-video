import Foundation
import CoreGraphics
import CoreText
import AVFoundation
import ImageIO

let width = 1920, height = 1080, fps = 24
let ice = 0x54E5DA, sun = 0xFFAA68, white = 0xF2F8FF, dim = 0xA5BCD0, blue = 0x81AFFF, grid = 0x345166, bg = 0x06121F
let pi = Double.pi
let space = CGColorSpaceCreateDeviceRGB()
let formatBGRA = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
func col(_ rgb:Int,_ a:Double=1) -> CGColor {
    CGColor(red: Double(rgb >> 16)/255,green: Double((rgb >> 8)&255)/255,blue: Double(rgb&255)/255,alpha:a)
}
func clamp(_ x:Double) -> Double { min(1,max(0,x)) }
func ease(_ x:Double) -> Double { let y=clamp(x);return y*y*(3-2*y) }
func pt(_ x:Double,_ y:Double)->CGPoint { CGPoint(x:x,y:y) }
func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->CGRect { CGRect(x:x,y:y,width:w,height:h) }
func number(_ x:Double,_ d:Int=1)->String { String(format:"%.*f",d,x) }
func rows(_ name:String,_ sep:Character=",",_ skip:Int=1)->[[String]] {
    let data=try! String(contentsOfFile:name,encoding:.utf8)
    return data.split(whereSeparator:{$0.isNewline}).dropFirst(skip).map{$0.split(separator:sep).map(String.init)}
}
struct Cue {
    var id:String, start:Double, end:Double, sub:String
}
let cues = rows(".build/timeline.tsv","\t",0).map{Cue(id:$0[0],start:Double($0[1])!,end:Double($0[2])!,sub:$0[3])}
let shots = cues.reduce(into:[String]()){ if $0.last != $1.id { $0.append($1.id) } }
let duration=cues.last!.end
let rawFRF=rows("results/frf.csv")
let rawMix=rows("results/mix.csv")
let rawPulses=[rows("results/pulse_D.csv"),rows("results/pulse_S.csv")]
let spread=rows("results/uncertainty.csv").map{Double($0.last!)!}.sorted()
typealias Trace=[CGPoint]
func series(_ a:[[String]],_ ix:Int,_ iy:Int)->Trace{a.map{pt(Double($0[ix])!,Double($0[iy])!)}}
func frf(_ on:String,_ iy:Int)->[Trace]{["D","S"].map{ id in series(rawFRF.filter{$0[0]==id && $0[1]==on},2,iy) }}
let ground=frf("1",3), off=frf("0",3), compliance=frf("1",4)
let mixed=[series(rawMix,0,1),series(rawMix,0,2)]
let pulses=rawPulses.map{series($0,0,1)}
let title:[String:String]=[
 "intro":"托起，还是吊起？","terms":"两种说法，描述两件事","litho":"光刻机怎样守住测量基准？","ligo":"一张吊在柔性杆下的光学台",
 "axes":"一个刚体，六个自由度","point":"质心没动，光斑也会偏","tune":"同一载荷，两种水平刚度","law":"地面摇动，和直接推台面",
 "feedback":"给共振加一道主动阻尼","floor":"地面在动，测点跟着动多少？","force":"力直接推台面，结果反过来","pulse":"一次冲击后，谁先回稳？",
 "mix":"两种扰动同时出现","match":"把两台调到同一个水平频率","sweep":"换一批参数，分界会去哪？","retune":"控制器怎么调，也会改变选择","tilt":"倾斜，也会看起来像平移",
 "choose":"选型从扰动源开始","outro":"把误差算到光落下的地方"]
var fonts=[String:CTFont]()
var lineCache=[String:CTLine]()
func makeLine(_ text:String,_ size:Double,_ color:Int,_ face:Int)->CTLine {
    let key="\(size)|\(face)|\(color)|\(text)"
    if let l=lineCache[key]{return l}
    let family=["PingFangSC-Regular","PingFangSC-Semibold","Menlo","HelveticaNeue-Bold","PingFangSC-Medium"][face]
    let fkey="\(size)\(family)"
    let font=fonts[fkey] ?? CTFontCreateWithName(family as CFString,size,nil)
    fonts[fkey]=font
    let at=NSAttributedString(string:text,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):font,NSAttributedString.Key(kCTForegroundColorAttributeName as String):col(color)])
    let l=CTLineCreateWithAttributedString(at)
    if lineCache.count<1600 {lineCache[key]=l}
    return l
}
struct Canvas {
    let c:CGContext
    func text(_ s:String,_ x:Double,_ y:Double,_ size:Double,_ rgb:Int=white,_ face:Int=0,_ align:Double=0,_ fit:Double=1800,_ a:Double=1) {
        let l=makeLine(s,size,rgb,face)
        let w=CTLineGetTypographicBounds(l,nil,nil,nil)
        let scale=min(1,fit/max(1,w))
        c.saveGState(); c.setAlpha(a); c.textMatrix = .identity
        c.translateBy(x:x-align*w*scale,y:y); c.scaleBy(x:scale,y:-scale);c.textPosition = .zero
        CTLineDraw(l,c);c.restoreGState()
    }
    func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ rgb:Int,_ a:Double=1,_ r:Double=0) {
        c.setFillColor(col(rgb,a));let b=rect(x,y,w,h)
        if r>0 { c.addPath(CGPath(roundedRect:b,cornerWidth:r,cornerHeight:r,transform:nil));c.fillPath() } else {c.fill(b)}
    }
    func path(_ xy:Trace,_ rgb:Int,_ w:Double=2,_ a:Double=1,_ dash:[Double]=[]) {
        if xy.count<2{return}
        c.setStrokeColor(col(rgb,a));c.setLineWidth(w);c.setLineCap(.round);c.setLineJoin(.round)
        if !dash.isEmpty { c.setLineDash(phase:0,lengths:dash.map{CGFloat($0)}) }
        c.beginPath();c.addLines(between:xy);c.strokePath()
        if !dash.isEmpty { c.setLineDash(phase:0,lengths:[]) }
    }
    func line(_ x:Double,_ y:Double,_ x1:Double,_ y1:Double,_ rgb:Int,_ w:Double=2,_ a:Double=1,_ dash:[Double]=[]) {path([pt(x,y),pt(x1,y1)],rgb,w,a,dash)}
    func arrow(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ color:Int,_ w:Double=4) {
        let t=atan2(v-y,u-x),l=16.0
        line(x,y,u,v,color,w);path([pt(u-l*cos(t-0.53),v-l*sin(t-0.53)),pt(u,v),pt(u-l*cos(t+0.53),v-l*sin(t+0.53))],color,w)
    }
    func dot(_ x:Double,_ y:Double,_ r:Double,_ rgb:Int,_ a:Double=1,_ stroke:Double=0) {
        let b=rect(x-r,y-r,2*r,2*r)
        if stroke>0 { c.setStrokeColor(col(rgb,a));c.setLineWidth(stroke);c.strokeEllipse(in:b) }
        else { c.setFillColor(col(rgb,a));c.fillEllipse(in:b) }
    }
    func glow(_ x:Double,_ y:Double,_ r:Double,_ rgb:Int,_ a:Double) {
        let colors = [col(rgb,a),col(rgb,0)] as CFArray
        let gr=CGGradient(colorsSpace:space,colors:colors,locations:nil)!
        c.drawRadialGradient(gr,startCenter:pt(x,y),startRadius:0,endCenter:pt(x,y),endRadius:r,options:[])
    }
    func pin(_ x:Double,_ y:Double,_ rgb:Int,_ t:Double) {
        dot(x,y,16+4*cos(t*3),rgb,0.5,2);dot(x,y,9,bg);dot(x,y,6,rgb)
    }
    func rig(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ isS:Bool,_ t:Double,_ e:Int=0,_ expand:Double=0,_ z:Double=0) {
        c.saveGState()
        drawRig(c,rect:rect(x,y,w,h),suspended:isS,azimuth:0.625+0.165*sin(0.31*t+z),elevation:0.37+0.065*cos(0.37*t+z),motion:3.1*t,explode:expand,emphasis:e)
        c.restoreGState()
    }
    func pair(_ x:Double,_ y:Double,_ w:Double,_ tag:String,_ value:String,_ rgb:Int,_ sub:String="",_ scale:Double=1) {
        line(x,y-6,x+42,y-6,rgb,5);text(tag,x+62,y+3,30,rgb,4,0,w-62)
        text(value,x,y+91,72*scale,white,3,0,w)
        if !sub.isEmpty{text(sub,x,y+142,29,dim,0,0,w)}
    }
}
func bitmap(_ w:Int,_ h:Int)->CGContext {
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:formatBGRA)!
    return c
}
func flip(_ c:CGContext,_ h:Int=height) { c.translateBy(x:0,y:Double(h));c.scaleBy(x:1,y:-1) }
func backdrop()->CGImage {
    let c=bitmap(width,height);flip(c);let b=Canvas(c:c)
    b.box(0,0,1920,1080,bg);b.glow(361,469,1000,0x195477,0.27);b.glow(1601,326,930,0x253C63,0.23)
    for i in 0...40 {for j in 0...18 { b.dot(Double(i*48),Double(40+48*j),1,0x7DAFCC,0.145) }}
    b.line(90,104,1830,104,grid,1);b.line(90,918,1830,918,grid,1)
    return c.makeImage()!
}
let back=backdrop()
struct Plot {
    let area:CGRect,x0:Double,x1:Double,y0:Double,y1:Double
    var logX=false,logY=false
    func x(_ v:Double)->Double{area.minX+area.width*(logX ? log(v/x0)/log(x1/x0) : (v-x0)/(x1-x0))}
    func y(_ v:Double)->Double{area.maxY-area.height*(logY ? log(max(0.000001,v)/y0)/log(y1/y0) : (v-y0)/(y1-y0))}
    func axes(_ b:Canvas,_ xt:[Double],_ yt:[Double],_ ux:String,_ uy:String){
        func tick(_ a:Double)->String{String(format:"%g",a)}
        b.text(uy,area.minX,area.minY-41,27,dim,4)
        for v in xt {b.line(x(v),area.minY,x(v),area.maxY,grid,1.5,0.55);b.text(tick(v),x(v),area.maxY+40,26,dim,2,0.5)}
        for v in yt {b.line(area.minX,y(v),area.maxX,y(v),grid,1.5,0.75);b.text(tick(v),area.minX-19,y(v)+9,25,dim,2,1)}
        b.line(area.minX,area.maxY,area.maxX,area.maxY,dim,1.6)
        b.text(ux,area.maxX,area.maxY+87,26,dim,0,1)
    }
    func curves(_ b:Canvas,_ xy:[Trace],_ p:Double,_ ghost:Bool=false){
        let c=b.c,edge=area.minX+area.width*clamp(p)
        c.saveGState();c.clip(to:area.insetBy(dx:-3,dy:-4))
        for (i,trace) in xy.enumerated(){
            let rgb=i==0 ? ice:sun
            let pts=trace.filter{$0.x>=x0*0.95 && $0.x<=x1*1.06}.map{pt(x($0.x),y($0.y))}
            if ghost {b.path(pts,rgb,2.5,0.5,[9,10]);continue}
            b.path(pts,rgb,2.5,0.18)
            c.saveGState();c.clip(to:rect(area.minX-1,area.minY-3,edge-area.minX+1,area.height+6))
            b.path(pts,rgb,13,0.088);b.path(pts,rgb,5);c.restoreGState()
            if p<1,let u=pts.last(where:{$0.x<=edge}){b.dot(u.x,u.y,8,rgb)}
        }
        c.restoreGState()
    }
}
extension Canvas {
    func draw(_ full:Double) {
        let cue=cues.last(where:{$0.start<=full})!, id=cue.id
        let group=cues.filter{$0.id==id}, first=group.first!.start, end=group.last!.end
        let t=full-first, p=t/(end-first), i=shots.firstIndex(of:id)!
        let sub=group.firstIndex(where:{$0.start==cue.start})!, within=full-cue.start
        func show(_ j:Int)->Double { ease((full-group[j].start)/0.72) }
        let chapter = ["研究问题","研究问题","文献现场","文献现场","六轴建模","六轴建模","基准算例","动力学","主动控制","数值试验  01","数值试验  02","瞬态响应","联合工况","同频对照","参数敏感性","增益重调","研究前沿","工程选型","结论"][i]
        c.draw(back,in:rect(0,0,1920,1080));flip(c)
        // restrained waveform mark and scene counter
        for j in 0..<31 {let u=Double(j);let a=3+14*pow(sin(pi*u/30),2)*abs(sin(t*1.6+u*0.52))
            line(92+u*3.8,56-a,92+u*3.8,56+a,j<16 ? ice:sun,2.7) }
        text("AVIS",228,69,35,white,3);text("六自由度主动隔振",354,68,28,dim,4)
        text(chapter,1646,68,28,white,4,1)
        text(String(format:"%02d / %02d",i+1,shots.count),1830,68,27,dim,2,1)
        line(90,104,90+1740*full/duration,104,ice,3)
        c.saveGState();let intro=ease(t/0.68)
        c.translateBy(x:0,y:18*(1-intro))
        if id != "intro" && id != "outro" { text(title[id]!,92,210,64,white,1,0,1660) }
        switch id {
        case "intro","terms","choose":
            if id=="intro" {
                text(title[id]!,960,236,97,white,1,0.5)
                text("六自由度主动隔振平台的两种承载路径",960,302,36,dim,4,0.5)
            }
            for j in 0...1 {
                let s=j==1, color=s ? sun:ice, x=s ? 1400.0:520.0
                let h=id=="intro" ? 455.0:465.0
                let y=id=="intro" ? 321.0:245.0
                let open=id=="terms" ? 0.88*pow(sin(pi*p),2):0
                rig(x-415,y,830,h,s,t,id=="terms" ? (sub==1 ? 2:0):0,open,s ? 0.4:0)
                let high=id=="intro" || (id=="terms" ? sub==0 || sub==3 || sub-1==j : sub==0 ? !s:s)
                let y0=id=="intro" ? 844.0:770.0
                text(s ? "上悬挂":"分布式下支承",x,y0,47,color,1,0.5,720,high ? 1:0.64)
                if id=="terms" {
                    text(s ? "受拉吊件承重   /   四点分布":"气浮模块承重   /   四点分布",x,842,33,white,4,0.5)
                }
                if id=="choose"{
                    text(s ? "地振主导  ·  低残余力  ·  净高充裕":"反力显著  ·  快速恢复  ·  反力分流",x,837,33,white,4,0.5)
                }
                if high {line(x-55,y0+24,x+55,y0+24,color,3)}
            }
            line(960,374,960,774,grid,1.5,0.7,[6,10])
        case "litho":
            let move=92*sin(t*2.15), a=5.0*sin(t*2.15)
            let y=719+a, z=416+a*(1-0.93*show(2))
            box(128,y,981,56,0x5F778B,1,6)
            for x in [237.0,973.0] {
                box(x-46,z+38,92,y-z-50,ice,0.12,12)
                for j in 0...5 {let yy=z+67+(y-z-119)*Double(j)/5
                    box(x-57,yy,114,18,0x2E8390,1,7);line(x-44,yy+4,x+44,yy+4,ice,2.5)}
                box(x-75,y-15,150,19,0xABC1D2,1,3)
            }
            box(128,z,981,48,0xC0D3DF,1,6);line(132,z+3,1103,z+3,ice,4)
            box(516,z+48,176,60,0x748DA2,1,5);box(552,z+108,104,37,0xBCE1F4,1,5)
            box(591,z+145,26,y-z-215,ice,0.24);line(604,z+145,604,y-70,ice,3)
            box(416+move,y-68,378,68,0x385C7F,1,6)
            box(446+move,y-78,318,11,blue,1,3)
            arrow(605+move,y-36,605+move+135*cos(t*2.15),y-36,white,4)
            arrow(610,y+28,610-202*cos(t*2.15),y+28,sun,5)
            text("计量框架",135,z-26,32,ice,1);text("投影光学",724,z+109,29,white,4)
            text("晶圆台",607+move,y-98,29,blue,1,0.5)
            text("基座承受反力",615,832,32,sun,1,0.5)
            text("两条力的路径",1214,365,45,white,1)
            for (k,s) in ["运动台换向  →  反力进入基座","计量框架  →  提供位置基准","空气弹簧承重  +  电磁作动"].enumerated(){
                text(s,1214,472+94*Double(k),33,k==0 ? sun:k==2 ? ice:white,4,0,594,0.25+0.75*show(k))}
            text("光刻机架构简图  ·  位移夸张",1214,764,26,dim)
            text("Butler et al.   /   ACC 2020, Figs. 9–13",1214,817,25,dim,2,0,602)
        case "ligo":
            let cx=556.0,cy=554.0
            for r in [320.0,301.0,217.0] {dot(cx,cy,r,grid,0.7,2)}
            for j in 0...47 {
                let v=Double(j)*pi/24
                line(cx+305*cos(v),cy+305*sin(v),cx+317*cos(v),cy+317*sin(v),dim,1.8,0.45)
            }
            let dx=6*sin(2*t),dy=3*cos(t*2.7)
            dot(cx+dx,cy+dy,206,0x1A364F);dot(cx+dx,cy+dy,206,0x789BAB,1,5)
            for j in 0..<3 {
                let v=pi*(0.5+Double(j)*2/3)
                let x=cx+278*cos(v),y=cy+278*sin(v)
                let u=cx+175*cos(v)+dx,w=cy+175*sin(v)+dy
                line(x,y,u,w,sun,19,0.28);line(x,y,u,w,sun,4)
                dot(x,y,17,sun);pin(u,w,white,t+Double(j))
                let d=show(1)*(22+20*sin(t*2+Double(j)))
                if d>2{ arrow(u,w,u-sin(v)*d*2,w+cos(v)*d*2,ice,4) }
            }
            text("HAM-ISI",cx+dx,cy+dy+3,54,white,3,0.5)
            text("三组悬挂  /  俯视示意",cx+dx,cy+dy+55,25,dim,4,0.5)
            text("Advanced LIGO",1014,351,55,white,3)
            text("单级六轴主动隔振",1014,413,37,sun,1)
            text("板簧承担竖向柔性，吊杆允许水平摆动",1014,489,33,dim,4,0,798)
            pair(1014,588,362,"水平模态","1.3 Hz",sun)
            pair(1432,588,345,"竖向模态","1.8 Hz",blue)
            text("同一实物的固有频率  ·  非衰减倍数",1014,766,29,dim)
            text("Matichard et al.   /   CQG 2015, Table 1",1014,832,25,dim,2)
        case "axes","point":
            let q=id=="axes"
            rig(70,236,1010,625,false,t,q ? 4:3,0)
            if q{
                text("q  =  [ x   y   z   φ   θ   ψ ]ᵀ",1081,401,47,white,4,0,746)
                for (j,s) in ["平移      X  /  Y  /  Z","转动      滚转  /  俯仰  /  偏航","刚体      1 200 kg   ·   2.4 × 1.6 m"].enumerated(){
                    let y=508+104*Double(j)
                    line(1081,y+29,1810,y+29,grid,1.5);text(s,1081,y,37,j==0 ? ice:j==1 ? sun:white,4,0,735)}
                text("小角度线性化  ·  不含台面弯曲",1081,817,28,dim)
            }else{
                text("光学测点 P",1081,356,45,ice,1)
                text("xₚ = x + 0.38 θ + 0.40 ψ",1081,455,49,white,4,0,754)
                text("沿 X 的位移   /   长度单位 m，转角单位 rad",1081,518,28,dim)
                text("0.40 m   ×   10 nrad",1081,634,44,dim,3,0,700,0.35+0.65*show(1))
                text("4 nm",1079,784,120,sun,3,0,680,0.12+0.88*show(2))
            }
        case "tune":
            text("1 200 kg     /     竖向 1.80 Hz     /     同一主动增益",1824,204,27,dim,4,1,885)
            let v=0.21*cos(t*2.85)
            for j in 0...1 {
                let x=j==0 ? 498.0:1390.0, color=j==0 ? ice:sun
                let x1=x+(j==0 ? 48*sin(t*3.65):290*sin(v)), y=j==0 ? 565:289+290*cos(v)
                if j==1{
                    line(x-241,287,x+241,287,dim,10)
                    line(x-151,288,x1-151,y,color,4);line(x+151,288,x1+151,y,color,4)
                    line(x,300,x,578,dim,1.8,0.65,[6,9])
                    text("L = 1.20 m",x+257,448,28,dim,2)
                }else{
                    line(x-290,627,x+290,627,dim,8);line(x-341,433,x-341,630,dim,10)
                    for s in [-1.0,1.0] {
                        for j in 0...4 {box(x1+s*167-50,584+Double(j)*8,100,6,ice,0.65,3)}
                    }
                    var spring:Trace=[pt(x-340,532)]
                    for k in 0...17 {spring.append(pt(x-329+(x1-x+98)*Double(k)/17,532+(k%2==0 ? -14:14)))}
                    spring.append(pt(x1-224,532));path(spring,ice,3)
                    text("kₕ = 68.2 kN/m",x,402,35,dim,2,0.5)
                }
                box(x1-226,y-69,452,79,0x456079,1,8);box(x1-226,y-69,452,6,color)
                text("1 200 kg",x1,y-15,39,white,3,0.5)
                text(j==0 ? "下支承   /   指定水平刚度":"上悬挂   /   小角度单摆",x,700,33,color,4,0.5)
                text(j==0 ? "1.20 Hz":"0.455 Hz",x,799,76,white,3,0.5)
                text(j==0 ? "f = √(kₕ / m) / 2π":"f = √(g / L) / 2π",x,864,32,dim,4,0.5)
            }
        case "law":
            let top=405.0,low=692.0
            for j in 0...1 {
                let y=j==0 ? top:low, color=j==0 ? ice:sun
                text(j==0 ? "基座位移  Xᵦ":"台上外力  F",119,y-38,37,color,1)
                let pts=(0...145).map{ k -> CGPoint in
                    let v=Double(k);return pt(120+2.12*v,y+32+26*sin(0.123*v-t*3)*cos(v*0.021))}
                path(pts,color,3)
                arrow(474,y+15,582,y+15,color)
                text(j==0 ? "k + cs":"1",783,y+33,57,color,4,0.5)
                path([pt(951,y+15),pt(1033,y+15),pt(1129,559)],color,4)
                let a=(t*0.65).truncatingRemainder(dividingBy:1)
                dot(954+176*a,y+15+(544-y)*a,7,color)
            }
            dot(1134,559,38,bg);dot(1134,559,38,white,0.85,2)
            text("+",1134,577,54,white,3,0.5);arrow(1180,559,1288,559,white)
            text("1",1457,537,48,white,3,0.5);line(1313,559,1601,559,white,3)
            text("D(s)",1457,629,57,white,3,0.5)
            arrow(1624,559,1721,559,white);text("X",1774,581,62,white,3,0.5)
            text("单轴示意      D(s) = ms² + (c + cₐ)s + k",960,858,37,dim,4,0.5)
        case "feedback","floor","force","pulse","mix":
            let baseArea=rect(163,357,1040,405)
            let isForce=id=="force",isPulse=id=="pulse",isMix=id=="mix",isFeedback=id=="feedback"
            let plot=Plot(area:baseArea,x0:isPulse || isMix ? 0:0.2,x1:isPulse || isMix ? 6:8,y0:isPulse ? -2:isMix ? 0:isForce ? 0.3:0.005,y1:isPulse ? 16:isMix ? 200:isForce ? 100:isFeedback ? 15:2,logX: !isMix && !isPulse,logY: !isMix && !isPulse)
            let xt=[0.2,0.5,1.0,2.0,4.0,8.0]
            let linear=[0.0,1,2,3,4,5,6]
            if isPulse{
                plot.axes(self,linear,[-2,0,4,8,12,16],"时间  /  s","测点位移  /  μm")
                let v=clamp(t/max(1,group[2].start-first))
                box(plot.x(0),plot.y(0.1),1040,plot.y(-0.1)-plot.y(0.1),white,0.34)
                plot.curves(self,pulses,v)
                for (j,z) in [1.128,5.301].enumerated() where z<=6*v {
                    let x=plot.x(z),rgb=j==0 ? ice:sun
                    line(x,plot.y(0),x,421,rgb,2,0.8,[6,9]);pin(x,plot.y(0),rgb,t)
                    text(number(z,2)+" s",x,402,29,rgb,2,0.5)
                }
                text("1 N 峰值  ·  0.25 s 半正弦",1304,323,32,white,4,0,530)
                pair(1304,425,485,"下支承","1.13 s",ice,"峰值 10.36 μm")
                pair(1304,644,485,"上悬挂","5.30 s",sun,"峰值 14.03 μm")
                text("保持在 ±0.10 μm 内  ·  自施力起算",1304,859,27,dim,4,0,521)
            } else if isMix {
                plot.axes(self,linear,[0,50,100,150,200],"残余力均方根  /  mN","测点位移均方根  /  nm")
                let x=plot.x(2.605916), y=plot.y(81.0842)
                let a=show(3)
                box(163,357,x-163,405,sun,0.075*a);box(x,357,1203-x,405,ice,0.068*a)
                plot.curves(self,mixed,0.18+0.82*ease((t-2)/max(1,group[3].start-first-2)))
                if a>0 {
                    line(x,357,x,762,white,2,a*0.7,[7,9]);pin(x,y,white,t)
                    text("2.61",x,341,29,white,2,0.5,202,a)
                    text("悬挂位移小",204,422,30,sun,4,0,333,a)
                    text("下支承位移小",x+44,422,30,ice,4,0,332,a)
                }
                text("基座 100 nm RMS",1307,335,37,white,4)
                text("独立输入   /   0.2 – 8 Hz",1307,397,30,dim)
                text("两项方差相加",1307,508,34,white,4)
                text("σ² = (T B)² + (H F)²",1307,578,40,blue,4,0,505)
                text("2.61 mN",1303,719,82,white,3,0,507,0.18+0.82*a)
                text("交点处均约 81.1 nm",1307,786,32,dim,4,0,500,0.18+0.82*a)
            } else {
                let yt:[Double]=isForce ? [0.5,1,2,5,10,30,100] : isFeedback ? [0.01,0.03,0.1,0.3,1,3,10] : [0.01,0.03,0.1,0.3,1,2]
                plot.axes(self,xt,yt,"频率  /  Hz",isForce ? "水平动柔度  |H|  /  μm·N⁻¹":"水平位移传递率  |T|")
                if !isForce {line(163,plot.y(1),1203,plot.y(1),white,2,0.45,[6,7])}
                if isFeedback {plot.curves(self,off,1,true)}
                let drawEnd=min(8.0,0.50*(end-first)), drawStart=isFeedback ? 1.5:0.0
                let v=clamp((t-drawStart)/max(1,drawEnd-drawStart))
                plot.curves(self,isForce ? compliance:ground,v)
                if v>=1 {
                    let f = 0.2*pow(40.0,clamp((t-drawEnd)/max(1,end-first-drawEnd-0.30)))
                    let x = plot.x(f)
                    line(x,357,x,762,white,1.5,0.56,[5,10])
                    let groups = isForce ? compliance:ground
                    for idx in 0...1 {
                        if let sample=groups[idx].first(where:{$0.x>=f}){
                            pin(x,plot.y(sample.y),idx==0 ? ice:sun,t)
                        }
                    }
                    text(number(f,2)+" Hz",min(1124,max(556,x)),317,25,white,2,0.5)
                }
                if isFeedback {
                    text("理想绝对速度反馈",1304,359,41,white,1)
                    text("Qₐ = −α M q̇",1304,470,57,ice,4,0,500)
                    text("α = 8.80 s⁻¹",1304,536,35,dim,4)
                    for (j,str) in ["虚线    仅被动支承","实线    加主动阻尼"].enumerated() {
                        let y=656+Double(j)*71
                        line(1306,y,1406,y,white,4,1,j==0 ? [8,10]:[])
                        text(str,1436,y+11,31,white,4)
                    }
                } else {
                    text(isForce ? "残余力 1 mN RMS":"基座 100 nm RMS",1304,337,39,white,4,0,515)
                    text("0.2 – 8 Hz   /   等对数带宽等方差",1304,396,27,dim,4,0,522)
                    pair(1304,505,490,"下支承",isForce ? "13.6 nm":"73.0 nm",ice)
                    pair(1304,706,490,"上悬挂",isForce ? "29.6 nm":"24.7 nm",sun)
                }
            }
            for j in 0...1{
                let x=1520+Double(j)*182
                line(x,191,x+42,191,j==0 ? ice:sun,5);text(j==0 ? "下支承":"上悬挂",x+58,201,26,dim,4)
            }
        case "match":
            let a=show(1), diff=72.952-(24.688+47.828*a)
            text("地振 100 nm RMS   /   测点水平位移",125,332,33,dim,4)
            for j in 0...1{
                let y=412.0+Double(j)*176, color=j==0 ? ice:sun
                let v=j==0 ? 72.952:72.952-diff
                text(j==0 ? "下支承":"上悬挂",125,y+30,35,color,1)
                text(j==0 ? "1.20 Hz":(a<0.5 ? "0.455 Hz":"1.20 Hz"),125,y+79,29,white,2)
                box(337,y,901,82,grid,0.26,5)
                box(337,y,901*v/80,82,color,0.85,5)
                text(number(v,2)+" nm",337+901*v/80-22,y+55,38,bg,3,1)
            }
            text("两者相差",1360,449,37,dim,4)
            text(number(diff,2),1355,585,116,white,3,0,450)
            text("nm  RMS",1360,656,44,white,3)
            text("只匹配水平刚度，保留支点高度和重力项。",125,819,36,white,4)
        case "sweep":
            let boxX=153.0,w=1065.0, lo=1.8,hi=3.5
            func xpos(_ v:Double)->Double{boxX+(v-lo)/(hi-lo)*w}
            var bins=[Int](repeating:0,count:34)
            for v in spread{let k=Int(floor((v-lo)/0.05));if bins.indices.contains(k){bins[k]+=1}}
            let top=Double(bins.max()!)
            let l=xpos(spread[24]),r=xpos(spread[474])
            box(l,342,r-l,392,blue,0.085)
            text("参数抽样的分界值分布  /  500 组",boxX,306,30,dim,4)
            for j in 0..<34 {
                let x=boxX+Double(j)*w/34
                let h=Double(bins[j])/top*313*ease(t/2.8-Double(j)*0.018)
                box(x+2,734-h,w/34-5,h,x>l-16 && x<r ? blue:grid,0.9,2)
            }
            line(boxX,734,boxX+w,734,dim)
            for x in [1.8,2.1,2.4,2.7,3.0,3.3] {text(number(x),xpos(x),780,26,dim,2,0.5)}
            text("残余力分界  /  mN",1219,845,27,dim,4,1)
            for (j,x) in [l,r].enumerated(){
                line(x,350,x,734,white,2,0.8,[5,9]);text(j==0 ? "P05":"P95",x,382,26,white,2,0.5)
            }
            text("中间 90% 的样本",1301,396,36,white,4)
            text("2.33 – 2.86",1301,503,70,blue,3,0,529)
            text("mN  RMS",1301,568,38,white,3)
            text("控制增益固定",1301,693,32,dim,4)
            text("仅适用于所设抽样范围",1301,758,32,dim,4)
        case "retune":
            text("折中关系  /  同一悬挂台，同一脉冲",106,316,33,sun,4)
            let a=show(1)
            for (j,lab) in ["固定增益","按阻尼比重调"].enumerated(){
                let x=j==0 ? 624.0:1273.0
                text(lab,x,407,38,j==0 ? dim:sun,1)
                let values=j==0 ? ["1.59","5.30 s","15.47 μm","2.61 mN"]:["0.70","2.97 s","26.42 μm","0.94 mN"]
                for (k,v) in values.enumerated() {
                    let y=500.0+Double(k)*105
                    if j==0{
                        text(["名义水平阻尼比","恢复时间","最大相对行程","双平台分界"][k],108,y,34,dim,4)
                        line(105,y+27,1795,y+27,grid,1.5)
                    }
                    text(v,x,y,48,j==1 && k==2 ? sun:white,3,0,500,j==0 ? 1:0.15+0.85*a)
                }
            }
            text("分界计算同时重调下支承  ·  地振 100 nm RMS",1812,208,27,dim,4,1,790)
        case "tilt":
            let theta=0.125*sin(1.55*t)
            line(130,609,948,609,dim,2,0.6,[6,9])
            c.saveGState();c.translateBy(x:524,y:609);c.rotate(by:theta)
            box(-337,-4,674,52,0x46657B,1,6);box(-337,-5,674,7,ice)
            box(-96,-132,192,125,0x375063,1,12);box(-80,-121,160,97,0x95ADC0,1,9)
            dot(0,-74,32,bg);dot(0,-74,24,ice,0.8,3)
            let d=sin(theta)*1421
            if abs(d)>9 {arrow(0,-74,d,-74,sun,6)}
            c.restoreGState()
            arrow(524,289,524,453,white);text("g",558,359,37,white,3)
            text("倾斜角度已放大",524,787,29,dim,4,0.5)
            text("重力投影   ≈   g θ",1047,365,43,white,4)
            text("等效位移   g θ / (2π f)²",1047,457,46,white,4)
            text("f = 0.1 Hz    θ = 1 nrad",1047,565,38,dim,3)
            text("24.8 nm",1044,703,104,sun,3,0,702,0.24+0.76*show(1))
            text("光学惯性读出  ·  传感器融合  ·  环外验证",1047,792,30,ice,4,0,737)
            text("Lakkis et al.   /   JLFNVAC 2025",1047,852,24,dim,2)
        case "outro":
            rig(804,155,1024,694,false,t,3,0.12)
            text("选型的最后一步",100,320,36,ice,1)
            text("把误差算到",94,447,82,white,1)
            text("光落下的地方",94,561,82,white,1)
            text("基座幅值谱   ×   传递率",102,693,37,dim,4)
            text("残余力幅值谱   ×   动柔度",102,763,37,dim,4)
            text("AVIS   /   06 DOF     ·     模型演示，非整机实测",101,868,27,dim,4)
        default: preconditionFailure("Unknown scene")
        }
        c.restoreGState()
        let subAlpha=min(0.45+0.55*ease(within/0.16),ease((cue.end-full)/0.12))
        text(cue.sub,960,1003,42,white,4,0.5,1730,subAlpha)
        let fade = min(ease((t+0.055)/0.32),ease((end-full+0.05)/0.29))
        if i>0 && fade<1 {box(0,0,1920,1080,bg,0.75*(1-fade))}
        if i==0 && end-full<0.30 {box(0,0,1920,1080,bg,0.7*(1-fade))}
        if duration-full<1.35 {box(0,0,1920,1080,bg,1-ease((duration-full)/1.35))}
    }
}
func jpeg(_ cg:CGImage,_ path:String){
    let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"public.jpeg" as CFString,1,nil)!
    CGImageDestinationAddImage(dest,cg,[kCGImageDestinationLossyCompressionQuality:0.93] as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
}
func previews(){
    let sheet=bitmap(4*480,5*270)
    for (i,id) in shots.enumerated(){
        let group=cues.filter{$0.id==id}
        let ts=group.last!.start+0.39*(group.last!.end-group.last!.start)
        let ctx=bitmap(width,height);Canvas(c:ctx).draw(ts)
        let frame=ctx.makeImage()!
        jpeg(frame,".build/\(id).jpg")
        if i==0 {let cover=bitmap(width,height);Canvas(c:cover).draw(group[0].end-0.001);jpeg(cover.makeImage()!,"output/AVIS.jpg")}
        sheet.draw(frame,in:CGRect(x:480*(i%4),y:270*(4-i/4),width:480,height:270))
    }
    jpeg(sheet.makeImage()!,".build/sheet.jpg")
    print("\(shots.count) shots, \(cues.count) cues, \(duration)s")
}
func movie() throws {
    let url=URL(fileURLWithPath:".build/silent.mp4")
    if FileManager.default.fileExists(atPath:url.path){try FileManager.default.removeItem(at:url)}
    let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
    let compression:[String:Any]=[AVVideoAverageBitRateKey:6200000,AVVideoMaxKeyFrameIntervalKey:fps*2,AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel,AVVideoExpectedSourceFrameRateKey:fps]
    let settings:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,AVVideoCompressionPropertiesKey:compression]
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
    input.expectsMediaDataInRealTime=false
    let attrs:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true,kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String:Any]]
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attrs)
    writer.add(input)
    guard writer.startWriting() else {fatalError("\(String(describing:writer.error))")}
    writer.startSession(atSourceTime:.zero)
    let pool=adaptor.pixelBufferPool!, frames=Int(ceil(duration*Double(fps))), start=CFAbsoluteTimeGetCurrent()
    for j in 0..<frames {
        autoreleasepool {
            let limit=CFAbsoluteTimeGetCurrent()+45
            while !input.isReadyForMoreMediaData {
                precondition(CFAbsoluteTimeGetCurrent()<limit && writer.status == .writing,"\(String(describing:writer.error))")
                usleep(2500)
            }
            var tmp:CVPixelBuffer?
            precondition(CVPixelBufferPoolCreatePixelBuffer(nil,pool,&tmp)==kCVReturnSuccess)
            let buf=tmp!
            CVPixelBufferLockBaseAddress(buf,[])
            let c=CGContext(data:CVPixelBufferGetBaseAddress(buf),width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buf),space:space,bitmapInfo:formatBGRA)!
            Canvas(c:c).draw(Double(j)/Double(fps))
            c.flush();CVPixelBufferUnlockBaseAddress(buf,[])
            let t=CMTime(value:CMTimeValue(j),timescale:CMTimeScale(fps))
            precondition(adaptor.append(buf,withPresentationTime:t),"\(String(describing:writer.error))")
        }
        if j%240==0 {print("frame \(j)/\(frames)   \(number(CFAbsoluteTimeGetCurrent()-start))s");fflush(stdout)}
    }
    input.markAsFinished();let done=DispatchSemaphore(value:0)
    writer.finishWriting{done.signal()};done.wait()
    precondition(writer.status == .completed,"\(String(describing:writer.error))")
    print("\(frames) frames at \(fps) fps. Elapsed \(number(CFAbsoluteTimeGetCurrent()-start))s")
}
if CommandLine.arguments.contains("--render") {try movie()} else {previews()}
