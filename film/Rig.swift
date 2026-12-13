// Optical breadboard, pneumatic isolators and overhead suspension.
// Orthographic projection, z up, 200 drawing units per metre. All geometry is
// generated in camera space every frame. Positive y points away from the viewer.
import Foundation
import CoreGraphics

private typealias R3 = SIMD3<Double>
private let rigSpace = CGColorSpaceCreateDeviceRGB()

private struct RigScene {
    let g: CGContext
    let overhead: Bool
    let ca,sa,ce,se,phase,open: Double
    let mode: Int
    let ink: Int
    let base, stage: Double
    let span: Double
    let top: Double = 36
    let foot: Double
    let gantry: Double

    init(_ context: CGContext, _ suspended: Bool, _ a: Double, _ e: Double, _ t: Double, _ u: Double, _ m: Int) {
        g = context
        overhead = suspended
        ca = cos(a); sa = sin(a); ce = cos(e); se = sin(e)
        phase = t; open = min(1, max(0, u))
        mode = m
        ink = suspended ? 0xFFAA68 : 0x54E5DA
        let wave = m == 1 ? 1.0 : 0.0
        base = 14 * sin(t) * wave
        stage = 2.2 * sin(t - 1.15) * wave
        span = 12 * open
        foot = -160 - 50 * open
        gantry = 276 + 54 * open
    }
    func p(_ v: R3) -> CGPoint {
        CGPoint(x: ca*v.x + sa*v.y, y: se*(sa*v.x - ca*v.y) - ce*v.z)
    }
    func p(_ x: Double,_ y: Double,_ z: Double) -> CGPoint { p(R3(x,y,z)) }
    func color(_ rgb: Int, _ a: Double = 1) -> CGColor {
        CGColor(red: Double((rgb >> 16) & 255)/255, green: Double((rgb >> 8) & 255)/255,
                blue: Double(rgb & 255)/255, alpha: a)
    }
    func path(_ points: [CGPoint], _ closed: Bool = false) {
        g.beginPath()
        g.addLines(between: points)
        if closed { g.closePath() }
    }
    func line(_ points: [CGPoint], _ rgb: Int, _ w: Double = 1, _ alpha: Double = 1, _ close: Bool = false) {
        path(points, close)
        g.setStrokeColor(color(rgb, alpha)); g.setLineWidth(w); g.strokePath()
    }
    func wire(_ a: R3, _ b: R3, _ rgb: Int, _ w: Double = 1, _ alpha: Double = 1) {
        line([p(a),p(b)], rgb,w,alpha)
    }
    func fill(_ points: [CGPoint], _ rgb: Int, _ alpha: Double = 1) {
        path(points,true); g.setFillColor(color(rgb,alpha)); g.fillPath()
    }
    func gradient(_ points: [CGPoint], _ stops: [Int], _ start: CGPoint, _ end: CGPoint) {
        if let grad = CGGradient(colorsSpace: rigSpace, colors: stops.map { color($0) } as CFArray, locations: nil) {
            g.saveGState(); path(points,true); g.clip()
            g.drawLinearGradient(grad, start:start, end:end, options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
            g.restoreGState()
        }
    }
    func dot(_ c: CGPoint, _ radius: Double, _ rgb: Int, _ alpha: Double = 1, _ aspect: Double = 1) {
        let h = radius * aspect
        g.setFillColor(color(rgb,alpha)); g.fillEllipse(in:CGRect(x:c.x-radius, y:c.y-h, width:radius*2, height:h*2))
    }
    func circle(_ v: R3,_ radius: Double,_ rgb: Int,_ w: Double = 1,_ alpha: Double = 1) {
        let c = p(v), h = radius * se
        g.setStrokeColor(color(rgb,alpha)); g.setLineWidth(w)
        g.strokeEllipse(in:CGRect(x:c.x-radius, y:c.y-h, width:radius*2, height:h*2))
    }
    func glow(_ c: CGPoint, _ r: Double, _ rgb: Int, _ alpha: Double) {
        if let grad = CGGradient(colorsSpace: rigSpace, colors: [color(rgb,alpha),color(rgb,alpha*0.32),color(rgb,0)] as CFArray, locations:nil) {
            g.drawRadialGradient(grad, startCenter:c, startRadius:0, endCenter:c, endRadius:r, options:[])
        }
    }
    func outline(_ center: R3, _ w: Double, _ d: Double, _ bevel: Double) -> [R3] {
        let x = w/2, y = d/2, k = min(bevel, min(x,y)*0.99)
        return [R3(-x+k,-y,0),R3(x-k,-y,0),R3(x,-y+k,0),R3(x,y-k,0),
                R3(x-k,y,0),R3(-x+k,y,0),R3(-x,y-k,0),R3(-x,-y+k,0)].map { $0+center }
    }
    // Plates have separate brushed, black-anodized and illuminated finishes.
    func plate(_ v: R3,_ w: Double,_ d: Double,_ h: Double,_ bevel: Double,_ kind: Int = 0) {
        let corners = outline(v,w,d,bevel)
        let a = corners.map { p($0) }
        let b = corners.map { p($0 - R3(0,0,h)) }
        for i in 0..<8 {
            let j = (i+1)%8
            if a[j].x <= a[i].x { continue }
            let wall = [a[i],a[j],b[j],b[i]]
            let right = i == 2
            if kind == 2 { fill(wall,ink,0.96) }
            else if kind == 3 { fill(wall,0x081524) }
            else if i % 2 == 1 {
                fill(wall,kind == 1 ? (i == 1 ? 0x7393AC : 0x36516A) : (i == 1 ? 0xD8E7F2 : 0x7991AA))
            } else {
                let palette = kind == 1 ?
                  (right ? [0x243D51,0x102237,0x192E43] : [0x3B556C,0x263E59,0x182E42]) :
                  (right ? [0x6F869C,0x425D78,0x35495F] : [0xA5BED0,0x718BA4,0x516A84])
                gradient(wall,palette,a[i],b[j])
            }
            line([b[i],b[j]],0x081625,0.95,0.86)
            line([a[i],b[i]],0xCAE2EE,0.75,0.5)
        }
        switch kind {
        case 1: gradient(a,[0x566E83,0x2D465C,0x435E77],a[7],a[3])
        case 2: fill(a,ink)
        case 3: fill(a,0x102236)
        default: gradient(a,[0xE0EDF6,0x92ABC1,0xB6CCDB,0x8097AE],a[6],a[2])
        }
        line(a, kind == 1 ? 0x8EAEC4 : 0xEDF8FF,1.0,kind == 3 ? 0.3 : 0.84,true)
    }
    // Coaxial machined parts. The visible wall is tangent to the front semicircles.
    func cylinder(_ v: R3, _ r: Double, _ h: Double, _ finish: Int = 0, _ shear: Double = 0) {
        let u = p(v), b = p(v-R3(shear,0,h)), ry = se*r
        let edge: Int, lid: Int, stops: [Int]
        switch finish {
        case 1:
            edge=0x69829B; lid=0x344D62
            stops=[0x0B1829,0x2A465D,0x466279,0x253E52,0x142639,0x0B1522,0x203E53]
        case 2:
            edge=0xE7FFFF; lid=ink; stops=[0x286573,ink,0xF1FFFF,ink,ink]
        case 3:
            edge=0xD7966A; lid=0x9C694A
            stops=[0x5B3427,0xBE7844,0xFED09B,0xBD6743,0x884326,0xD59161]
        case 4:
            edge=0x344B60; lid=0x111E2E; stops=[0x070E17,0x304557,0x172B3F,0x070C13,0x253747]
        default:
            edge=0xD7E8F4; lid=0x8FA7BA
            stops=[0x354B60,0x718B9D,0xE1EDF7,0x98B0C6,0x4E677D,0x38546E,0x93ADC3]
        }
        let lip = (0...18).map { (i: Int) -> CGPoint in
            let a = Double(i)*Double.pi/18
            return CGPoint(x:b.x+r*cos(a),y:b.y+ry*sin(a))
        }
        let wall = [CGPoint(x:u.x-r,y:u.y),CGPoint(x:u.x+r,y:u.y)] + lip
        gradient(wall,stops,CGPoint(x:u.x-r,y:u.y),CGPoint(x:u.x+r,y:u.y))
        line(lip,finish == 2 ? ink : 0x051422,0.8,0.87)
        dot(u,r,lid,1,se); circle(v,r,edge,0.85,0.86)
    }
    func fastener(_ v: R3,_ r: Double = 3.1) {
        let u = p(v)
        dot(CGPoint(x:u.x,y:u.y+0.65),r+0.5,0xEBF7FF,0.74,se)
        dot(u,r,0x122737,0.97,se)
        dot(u,r*0.53,0x829BAC,1,se)
    }
    func arrow(_ a: R3, _ b: R3, _ paint: Int, _ width: Double = 2.3) {
        arrow2([p(a),p(b)],paint,width)
    }
    func arrow2(_ points: [CGPoint],_ paint: Int,_ width: Double) {
        guard let b = points.last, points.count > 1 else { return }
        let a = points[points.count-2], theta = atan2(b.y-a.y,b.x-a.x)
        let length = CGFloat(5.2*width)
        let x = b.x-length*cos(theta), y = b.y-length*sin(theta)
        let dx = length*0.39*sin(theta), dy = length*0.39*cos(theta)
        let head = [b,CGPoint(x:x+dx,y:y-dy),CGPoint(x:x-dx,y:y+dy)]
        line(points,0x031325,width+3.5,0.6)
        line(points,paint,width)
        line(head,0x051323,1.8,0.75,true); fill(head,paint)
        glow(b,12,paint,0.24)
    }

    // The support footprint is (+/-0.98, +/-0.62) m. The load paths terminate
    // at z = +/-0.18 m. Decorative detail above the deck is common to both rigs.
    func foundation() {
        plate(R3(base,0,foot-8),530,356,18,22,3)
        plate(R3(base,0,foot),534,360,13,22,1)
        for i in [-1.0,1.0] {
            for j in [-1.0,1.0] {
                fastener(R3(base+i*244,j*161,foot),5)
            }
        }
        let east = R3(base+267,0,foot-6), front = R3(base,-180,foot-6)
        wire(east-R3(0,142,0),east+R3(0,142,0),0x6D97B4,1.4)
        wire(front-R3(222,0,0),front+R3(222,0,0),0x6D97B4,1.4)
        for i in -2...2 {
            let x = Double(i)*11
            wire(front+R3(x-3,0,0),front+R3(x+3,0,0),ink,2)
        }
    }
    func airPod(_ x: Double,_ y: Double) {
        let height = -36-foot
        func point(_ z: Double) -> R3 { R3(x+base+(stage-base)*(z-foot)/height,y,z) }
        func part(_ z: Double,_ r: Double,_ h: Double, _ finish: Int) {
            cylinder(point(z),r,h,finish,(stage-base)*h/height)
        }
        dot(p(x+base,y,foot),60,0x031221,0.48,se)
        part(foot+8,48,8,0)
        part(foot+19,42,11,1)
        part(foot+23,42.5,4,2)
        part(foot+57,41,34,1)
        for j in 0...3 {
            part(foot+32+Double(j)*5,41.4,1.6,4)
        }
        part(foot+63,42.5,6,0)
        let gap = (-53-foot-63)
        part(-53,28,gap,4)
        for j in 0..<4 {
            let z = foot+63+gap*Double(j+1)/4
            part(z,36,gap*0.19,4)
        }
        part(-49,39,5,0); part(-45,40,4,2); part(-36,44,9,1)
        // Outboard moving-coil assembly, parallel to each pneumatic element.
        let adj = R3(x < 0 ? 57.0 : -57.0,0,0)
        func motor(_ z: Double,_ r: Double,_ h: Double,_ m: Int) {
            cylinder(point(z)+adj,r,h,m,(stage-base)*h/height)
        }
        motor(foot+6,16,6,0); motor(foot+45,14,39,1)
        motor(foot+49,15,4,0); motor(foot+75,11,26,3)
        motor(foot+78,13,3,2); motor(-45,7,-45-foot-78,0); motor(-36,15,9,1)
        glow(p(point(foot+21)+R3(14,-35,0)),18,ink,0.24)
    }
    func hanger(_ x: Double,_ y: Double) {
        let endpoint = R3(x+stage,y,top), anchor = R3(x+base,y,gantry)
        let delta = anchor-endpoint
        func at(_ h: Double) -> R3 { endpoint + delta * (h/delta.z) }
        let h = delta.z
        func part(_ z: Double, _ r: Double,_ len: Double,_ kind: Int) {
            cylinder(at(z),r,len,kind,delta.x*len/h)
        }
        wire(at(3),at(h),0x04111E,5.5)
        wire(at(3),at(h),0xBDD4E6,3.1)
        wire(at(3)+R3(-1,0,0),at(h)+R3(-1,0,0),0xF3F9FF,0.9)
        part(6,18,6,1); part(9,15,3,2); part(14,13,5,0)
        part(25,7,11,1); part(34,4.5,9,0)
        // Extension spring, rendered as a true helix. Rear arcs are dimmer.
        let bottom = h-137
        part(bottom,6,10,1)
        part(bottom+4,11,4,0)
        for j in 0..<16 {
            let strand = (0...10).map { (k: Int) -> CGPoint in
                let i = Double(j)+Double(k)*0.1, a = i*Double.pi
                return p(at(bottom+4+i*3.75)+R3(cos(a)*10,sin(a)*10,0))
            }
            line(strand,0x071B2E,3.8)
            line(strand,j%2 == 0 ? 0x7691A4 : 0xF1C69F,2.2)
        }
        part(h-69,13,4,0); part(h-56,8,13,3)
        part(h-53,14,3,2); part(h-18,15,35,1)
        part(h-14,15,4,0); part(h-10,12,4,2); part(h,19,10,0)
    }
    func rail() {
        let z = gantry+19
        for j in [1.0,-1.0] {
            let y = j*124
            if j < 0 {
                for k in [-1.0,1.0] {
                    plate(R3(base+k*196,0,z),32,218,19,2,1)
                }
            }
            plate(R3(base,y,z),462,36,19,6,1)
            plate(R3(base,y,z+2),459,33,2,5,0)
            let center = R3(base,y-18,z-9)
            wire(center-R3(198,0,0),center+R3(198,0,0),0x07192A,4)
            wire(center-R3(188,0,0),center+R3(188,0,0),ink,1.35,0.94)
            for k in [-1.0,1.0] {
                let x = base+k*196
                cylinder(R3(x,y,z+6),13,4,1)
                fastener(R3(x,y,z+6),6)
                fastener(R3(x+k*21,y,z+2))
            }
        }
    }
    func deck() {
        plate(R3(stage,0,-24-span),454,300,12,16,1)
        plate(R3(stage,0,-20-span),460,304,4,14,2)
        plate(R3(stage,0,18),474,314,38,15,1)
        // Access panels and connector recesses on the chassis.
        for k in -2...2 {
            let u = R3(stage+Double(k)*82,-157,0)
            let panel = [R3(-36,0,-12),R3(36,0,-12),R3(36,0,12),R3(-36,0,12)].map { p(u+$0) }
            fill(panel,0x12283A,0.75); line(panel,0x7192A8,0.75,0.8,true)
            if k == 0 {
                for j in 0...5 {
                    let t = u+R3((Double(j)-2.5)*7,0,0)
                    wire(t-R3(0,0,3),t+R3(0,0,3),j < 4 ? ink : 0x547388,2.8)
                }
            } else {
                for j in -3...3 {
                    let t = u+R3(Double(j)*7,0,0)
                    wire(t-R3(1,0,6),t+R3(1,0,6),0x071425,2.9)
                    wire(t+R3(1,0,-6),t+R3(3,0,6),0x4B6D85,0.75)
                }
            }
            dot(p(u+R3(31,0,7)),1.55,0x9CBCCF)
            dot(p(u+R3(-31,0,-7)),1.55,0x9CBCCF)
        }
        for j in [-1.0,1.0] {
            let u = R3(stage+237,j*87,0)
            wire(u-R3(0,36,0),u+R3(0,36,0),0x071729,14)
            wire(u-R3(0,29,0),u+R3(0,29,0),ink,1.65,0.8)
        }
        let z = top+span
        plate(R3(stage,0,z-14),477,317,4,16,3)
        plate(R3(stage,0,z),480,320,14,16)
        let contour = outline(R3(stage,0,z),457,297,11).map { p($0) }
        line(contour,0x597A90,0.95,0.92,true)
        // Tapped mounting holes. Batch the two passes for efficient animation.
        for i in [1.0,0.0] {
            g.beginPath()
            for j in -8...8 {
                for k in -5...5 {
                    let c = p(stage+Double(j)*26,Double(k)*26,z)
                    let r = i == 1 ? 2.45 : 2.18
                    g.addEllipse(in:CGRect(x:c.x-r,y:c.y-se*r+i*0.78,width:r*2,height:se*r*2))
                }
            }
            g.setFillColor(color(i == 1 ? 0xEFFAFF : 0x1A3046,0.92)); g.fillPath()
        }
        for a in [-1.0,1.0] {
            for b in [-1.0,1.0] {
                let t = R3(stage+a*196,b*124,z)
                circle(t,22,0x314E67,1.2)
                circle(t,20,0xE2F0FB,0.75)
                fastener(t,6)
            }
        }
        if mode != 4 { optics(z) }
    }
    func optics(_ z: Double) {
        // Objective and compact metrology block.
        let q = R3(stage-108,23,z)
        dot(p(q),82,0x162D41,0.20,se)
        plate(q+R3(0,0,8),133,118,8,12,1)
        for a in [-1.0,1.0] {
            for b in [-1.0,1.0] {
                fastener(q+R3(56*a,49*b,8),4)
            }
        }
        let lift = open*19
        cylinder(q+R3(0,0,14),52,6,0)
        cylinder(q+R3(0,0,17),49,3,1)
        cylinder(q+R3(0,0,37),43,20,0)
        cylinder(q+R3(0,0,41),45,4,2)
        cylinder(q+R3(0,0,49),45,8,1)
        cylinder(q+R3(0,0,57+lift),40,8,0)
        cylinder(q+R3(0,0,71+lift),42,14,1)
        let front = q+R3(0,0,74+lift)
        cylinder(front,42,3,0)
        dot(p(front),36,0x081A28,1,se)
        circle(front,32,0x557C98,2)
        dot(p(front),29,0x164B65,1,se)
        dot(p(front),25,0x0B253F,1,se)
        dot(p(front+R3(-6,7,0)),11,0x66DDEA,0.42,se)
        dot(p(front+R3(-11,10,0)),4,0xBAF6FF,0.84,se)
        circle(front,26,0x6AE5EA,1,0.68)
        // Silicon wafer and linear guides on the moving payload.
        let w = R3(stage+72,-21,z)
        dot(p(w),103,0x061B2D,0.21,se)
        for j in [-1.0,1.0] {
            let center = w+R3(0,j*53,7)
            plate(center,213,19,7,3,1)
            wire(center-R3(98,0,0),center+R3(98,0,0),0xD6EAF6,3)
        }
        plate(w+R3(0,0,14),163,154,7,9,0)
        cylinder(w+R3(0,0,20),74,6,1)
        cylinder(w+R3(0,0,23),69,3,0)
        let disk = w+R3(0,0,24+lift*0.6)
        let edge = (0..<56).map { (i: Int) -> CGPoint in
            let a = Double(i)*Double.pi/28
            return p(disk+R3(65*cos(a),65*sin(a),0))
        }
        gradient(edge,[0x162944,0x405587,0x509BAC,0x243E69,0x152744],edge[22],edge[50])
        for i in -5...5 {
            let u = Double(i)*11, r = sqrt(64*64-u*u)
            wire(disk+R3(u,-r,0),disk+R3(u,r,0),0xB8E7F0,0.65,0.7)
            wire(disk+R3(-r,u,0),disk+R3(r,u,0),0xB8E7F0,0.65,0.7)
        }
        circle(disk,65,0xB4EAF3,1.25)
        // Metrology fiducial P = (+0.78, -0.40, +0.38) m.
        let m = R3(stage+156,-80,z)
        plate(m+R3(0,0,15),36,36,8,4,1)
        cylinder(m+R3(0,0,32),12,17,0)
        cylinder(m+R3(0,0,36),12,4,2)
        cylinder(m+R3(0,0,40),12,4,1)
        dot(p(m+R3(0,0,40)),7,ink,1,se)
    }
    func focus() {
        let u = R3(stage+156,-80,76+span)
        let c = p(u)
        glow(c,39,ink,0.68)
        dot(c,5,0xFFFFFF)
        for j in 0...1 {
            let t = (phase/(2*Double.pi)+Double(j)*0.5).truncatingRemainder(dividingBy:1)
            let r = 12+25*t
            g.setStrokeColor(color(ink,1-t)); g.setLineWidth(1.9)
            g.strokeEllipse(in:CGRect(x:c.x-r,y:c.y-r,width:2*r,height:2*r))
        }
        let t = p(u+R3(0,0,78))
        line([CGPoint(x:c.x,y:c.y-9),t,CGPoint(x:t.x+41,y:t.y-24)],0x042539,3.5,0.65)
        line([CGPoint(x:c.x,y:c.y-9),t,CGPoint(x:t.x+41,y:t.y-24)],0xDFFFFF,1.5)
        dot(CGPoint(x:t.x+41,y:t.y-24),3.7,ink)
    }
    func force() {
        let power = 1+0.13*sin(phase)
        for i in [-1.0,1.0] {
            let a = R3(i*196,-124,overhead ? 82 : -85), c = p(a)
            let b = CGPoint(x:c.x-35,y:c.y+8)
            glow(c,53,ink,0.59)
            line([c,b],ink,1.3,0.85)
            dot(c,4,0xFFFFFF)
            let h = i*47*power
            arrow2([CGPoint(x:b.x,y:b.y+h),CGPoint(x:b.x,y:b.y-h)],ink,3.3)
        }
    }
    func axes() {
        let o = R3(0,0,36+span)
        let dirs = [R3(1,0,0),R3(0,1,0),R3(0,0,1)]
        let paints = [0xFF9275,0x54E5DA,0x80ABFF]
        let radii = [311.0,252.0,180.0]
        for i in 0...2 {
            let u = dirs[i],v = dirs[(i+1)%3],w = dirs[(i+2)%3]
            let scale = radii[i], ink = paints[i]
            arrow(o,o+u*scale,ink,3.3)
            let c = o+u*(scale-56)
            let pts = (0...42).map { (k: Int) -> CGPoint in
                let a = Double(k)*0.123+phase*0.17
                return p(c+v*(cos(a)*37)+w*(sin(a)*37))
            }
            arrow2(pts,ink,2.55)
        }
        dot(p(o),6,0x071725); dot(p(o),4,0xFFFFFF)
    }
    func draw(_ rect: CGRect) {
        g.saveGState(); defer { g.restoreGState() }
        g.setLineCap(.round); g.setLineJoin(.round)
        // Fit a static envelope of the swept geometry, including moving arrows.
        var bounds = CGRect.null
        func include(_ x: Double,_ y: Double,_ z: Double) {
            for i in [-1.0,1.0] {
                for j in [-1.0,1.0] {
                    let a = p(i*x,j*y,z)
                    bounds = bounds.union(CGRect(x:a.x,y:a.y,width:0.1,height:0.1))
                }
            }
        }
        include(244,161,-36-span); include(244,161,top+span)
        if mode == 4 { include(0,0,216+span); include(328,35,36); include(35,264,36) }
        else {
            include(164,86,110+open*31)
            if overhead { include(249,144,gantry+26) }
            else { include(281,180,foot-27) }
            if mode == 3 { include(156,80,182+span) }
            if mode == 2 { include(245,126,overhead ? 145 : -154) }
        }
        let fit = min(rect.width/bounds.width,rect.height/bounds.height)*0.968
        g.translateBy(x:rect.midX,y:rect.midY)
        g.scaleBy(x:fit,y:fit)
        g.translateBy(x:-bounds.midX,y:-bounds.midY)
        let anchors = [(-196.0,124.0),(196.0,124.0),(-196.0,-124.0),(196.0,-124.0)]
        if mode != 4 && !overhead {
            foundation()
            for (x,y) in anchors { airPod(x,y) }
        }
        deck()
        if mode != 4 && overhead {
            for (x,y) in anchors { hanger(x,y) }
            rail()
        }
        switch mode {
        case 1:
            let u = overhead ? R3(base,-142,gantry+47) : R3(base,-180,foot-43)
            let l = 61.0, v = R3(l,0,0)
            arrow(u-v,u+v,ink,2.5); arrow(u+v,u-v,ink,2.5)
        case 2: force()
        case 3: focus()
        case 4: axes()
        default: break
        }
    }
}

func drawRig(_ ctx: CGContext, rect: CGRect, suspended: Bool, azimuth: Double, elevation: Double, motion: Double, explode: Double, emphasis: Int) {
    guard rect.width > 0 && rect.height > 0 else { return }
    RigScene(ctx,suspended,azimuth,elevation,motion,explode,emphasis).draw(rect)
}
