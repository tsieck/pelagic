// Run from this directory with `swift Icon.swift`. No application window is needed.
// Draw in 1024-point coordinates, with (0,0) in the top left.
import Foundation
import CoreGraphics
import ImageIO
import CoreText

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let scratch = root.appendingPathComponent("build/icon-test")
let iconset = scratch.appendingPathComponent("Pelagic.iconset")
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
typealias P = CGPoint
typealias C = CGColor
func color(_ hex: Int, _ alpha: CGFloat = 1) -> C {
    C(colorSpace: rgb, components: [CGFloat((hex >> 16) & 255)/255,
        CGFloat((hex >> 8) & 255)/255, CGFloat(hex & 255)/255, alpha])!
}

extension CGMutablePath {
    func m(_ x: CGFloat, _ y: CGFloat) { move(to: P(x:x, y:y)) }
    func l(_ x: CGFloat, _ y: CGFloat) { addLine(to: P(x:x,y:y)) }
    func c(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addCurve(to: P(x:x, y:y), control1: P(x:x1, y:y1), control2: P(x:x2, y:y2))
    }
}
extension CGContext {
    func paint(_ path: CGPath, _ ink: C) {
        setFillColor(ink)
        addPath(path)
        fillPath()
    }
    func line(_ path: CGPath, _ ink: C, _ width: CGFloat) {
        setStrokeColor(ink); setLineWidth(width)
        addPath(path); strokePath()
    }
    func linear(_ colors: [C], _ from: P, _ to: P) {
        let grad = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
        drawLinearGradient(grad, start: from, end: to, options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ h: Int, _ a: CGFloat) {
        saveGState()
        translateBy(x:x, y:y)
        scaleBy(x:rx, y:ry)
        let grad = CGGradient(colorsSpace: rgb, colors: [color(h,a), color(h,a*0.28), color(h,0)] as CFArray, locations: nil)!
        drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        restoreGState()
    }
    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ink: C) {
        setFillColor(ink)
        fillEllipse(in: CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    func chars(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, ink: C) {
        saveGState()
        translateBy(x:x, y:y); scaleBy(x:1, y:-1)
        let attrs: [NSAttributedString.Key:Any] = [
            .init(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, size, nil),
            .init(kCTForegroundColorAttributeName as String): ink]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:text, attributes:attrs))
        textPosition = .zero
        textMatrix = .identity
        CTLineDraw(line, self)
        restoreGState()
    }
}
func tile() -> CGPath {
    // Continuous-curvature corners.
    let p = CGMutablePath()
    p.m(512,100)
    p.c(718,100,782,92,851,147)
    p.c(936,215,924,318,924,512)
    p.c(924,718,932,782,877,851)
    p.c(809,936,706,924,512,924)
    p.c(306,924,242,932,173,877)
    p.c(88,809,100,706,100,512)
    p.c(100,306,92,242,147,173)
    p.c(215,88,318,100,512,100)
    p.closeSubpath()
    return p
}
// The notch separates two scalloped trailing edges. The lower curves meet
// the peduncle smoothly. The menu glyph uses a thicker stem and deeper notch.
func flukes(menu: Bool = false) -> CGPath {
    let p = CGMutablePath()
    p.m(188,258)
    p.c(249,308,292,278,373,295)
    p.c(457,312,469,337,494,359)
    p.c(503,367,508,menu ? 408 : 389,514,menu ? 419 : 387)
    p.c(519,menu ? 417 : 386,523,373,544,348)
    p.c(575,308,615,291,673,277)
    p.c(743,262,779,278,840,229)
    p.c(830,358,792,429,670,489)
    p.c(582,532,554,553,menu ? 583 : 556,674)
    p.c(523,682,488,682,menu ? 445 : 467,674)
    p.c(470,567,447,533,349,493)
    p.c(252,454,190,387,188,258)
    p.closeSubpath()
    return p
}

func draw(_ ctx: CGContext, size: Int) {
    let shape = tile()
    let scale = CGFloat(size)/1024
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width:0,height:-10*scale),blur:24*scale,color:color(0x041126,0.32))
    ctx.paint(shape,color(0x032854))
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    ctx.linear([color(0x125DA3), color(0x06356D), color(0x021C46), color(0x031938)],P(x:350,y:75),P(x:615,y:936))
    ctx.glow(492,400,476,443,0x00BAEB,0.65)
    ctx.glow(420,109,381,238,0x57F9E8,0.36)
    ctx.glow(512,658,402,132,0x0067CF,0.55)

    if size >= 96 {
        let sparkles: [(CGFloat,CGFloat,CGFloat)] =
            [(200,226,2),(236,246,4),(260,198,3),(310,246,2.5),(362,174,5),(395,238,2),
             (477,276,3),(516,196,2.5),(568,252,4),(635,189,5),(699,221,2),(763,200,4),
             (243,521,4),(266,566,3),(282,533,2),(306,558,5),(150,490,3),(204,470,2),
             (808,482,4),(854,381,3),(738,548,4),(783,560,3),(762,483,2)]
        for (x,y,r) in sparkles { ctx.dot(x,y,r,color(0xA3FCFF,0.64)) }
        for (x,y) in [(297,213),(596,193),(823,521),(170,414)] {
            ctx.chars("+",x:CGFloat(x),y:CGFloat(y),size:30,ink:color(0xC4FAFF,0.59))
        }
        ctx.chars("~  ~",x:443,y:241,size:29,ink:color(0xA7F7FF,0.65))
    }
    let tail = flukes()
    ctx.saveGState()
    ctx.setShadow(offset:CGSize(width:0,height:-14*scale),blur:24*scale,color:color(0x00143C,0.50))
    ctx.paint(tail,color(0x043661))
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tail);ctx.clip()
    ctx.linear([color(0xFFFEED),color(0xC6FFF7),color(0x57E3EB),color(0x049AD3),color(0x1375BC)],P(x:486,y:278),P(x:529,y:669))
    let underside=CGMutablePath()
    underside.m(170,220)
    underside.c(269,462,468,366,503,577)
    underside.c(509,412,716,446,852,205)
    underside.l(870,700)
    underside.l(173,700)
    underside.closeSubpath()
    ctx.saveGState()
    ctx.addPath(underside);ctx.clip()
    ctx.linear([color(0x84FBF4),color(0x30D5E2),color(0x067ABB),color(0x015BAB)],P(x:485,y:278),P(x:526,y:676))
    ctx.glow(659,454,244,117,0x36EDFB,0.65)
    if size >= 128 {
        // An echo of the animated character grid along the underside.
        let rows=[" .: ~ . : ~ -   ~ . · : .   ~  . : ; . ~ . : .  ."," ~ : . ~   : . ~ : .  : ~ :: + . ~  . ~ : . ~ :",
                  "... . :  ~ +  ~ -~: ~  .: : + .  - ~  :  : .  . ",": . :~ . . = ~ :   .. ~ + : -  .. . .: ~ + ~ :"]
        for i in 0...12 {
            ctx.chars(rows[i%rows.count],x:169,y:CGFloat(343+23*i),size:24,ink:color(0xA2FFFF,0.60))
        }
    }
    ctx.restoreGState()
    let litEdge=CGMutablePath()
    litEdge.m(193,269)
    litEdge.c(302,335,406,239,515,394)
    litEdge.c(603,283,691,318,815,252)
    litEdge.c(735,323,613,290,518,416)
    litEdge.c(413,290,291,350,193,269)
    ctx.paint(litEdge,color(0xFFFFFB,0.55))
    let ridge=CGMutablePath()
    ridge.m(354,482)
    ridge.c(443,502,482,458,505,584)
    ridge.c(526,458,634,504,713,441)
    ridge.c(614,533,516,492,519,690)
    ridge.l(498,690)
    ridge.c(509,496,416,521,354,482)
    ctx.paint(ridge,color(0xA1FEF9,0.22))
    ctx.line(tail,color(0xB8FFF9,0.57),10)
    ctx.restoreGState()

    // Thin arcs, interrupted by points of reflected light.
    let sea=CGMutablePath()
    sea.m(90,619)
    sea.c(215,599,344,662,514,650)
    sea.c(644,632,763,608,949,616)
    sea.l(949,942); sea.l(93,947); sea.closeSubpath()
    ctx.paint(sea,color(0x052857))
    ctx.saveGState()
    ctx.addPath(sea);ctx.clip()
    ctx.linear([color(0x00659D),color(0x093F80),color(0x012756),color(0x021C42)],P(x:518,y:626),P(x:525,y:929))
    ctx.glow(510,654,336,195,0x00E8EA,0.52)
    ctx.glow(126,655,202,174,0x023569,0.63)
    ctx.glow(886,677,187,205,0x0C1A54,0.64)
    if size >= 128 {
        for (text,x,y) in [(" ~  -  :  ~ .   : ~   -- ~",338,807),(" : . ~  :.   ~  . .  :  ~ .    ~ . ~",200,860)] {
            ctx.chars(text,x:CGFloat(x),y:CGFloat(y),size:25,ink:color(0x9DEFEF,0.39))
        }
    }
    ctx.restoreGState()
    ctx.line(sea,color(0x5AF4EE,0.59),4)
    func ripple(_ x:CGFloat, _ y:CGFloat, _ r:CGFloat, _ h:CGFloat, _ w:CGFloat, _ ink:C){
        let p=CGMutablePath()
        p.m(x-r,y)
        p.c(x-0.6*r,y+h,x+0.57*r,y+h,x+r,y)
        p.c(x+0.54*r,y+h+w,x-0.56*r,y+h+w,x-r,y)
        ctx.paint(p,ink)
    }
    ripple(503,649,162,21,18,color(0xC8FFF8))
    ripple(500,667,270,42,17,color(0x76F8F7))
    ripple(470,724,295,36,11,color(0x01D1EF))
    ripple(573,692,244,46,8,color(0x04A8CF))
    ripple(500,773,203,12,9,color(0x35A4D9))
    ripple(737,659,141,-10,6,color(0x10CDE9))
    ripple(245,640,101,-5,7,color(0xC3FBF9,0.75))
    ctx.glow(481,665,160,19,0xECFFFF,0.37)
    ctx.line(shape,color(0xE4FFFF,0.16),7)
    ctx.restoreGState()
}

func menuIcon() throws {
    var rect = CGRect(x:0,y:0,width:18,height:18)
    guard let ctx = CGContext(root.appendingPathComponent("Menu.pdf") as CFURL,
                              mediaBox:&rect,nil) else {throw CocoaError(.fileWriteUnknown)}
    ctx.beginPDFPage(nil)
    ctx.translateBy(x:9,y:9)
    ctx.scaleBy(x:0.026,y:-0.026)
    ctx.translateBy(x:-512,y:-490)
    let black = color(0x000000)
    ctx.paint(flukes(menu:true),black)
    let water=CGMutablePath()
    water.m(249,626)
    water.c(382,660,654,660,777,626)
    water.c(718,726,302,715,249,626)
    water.closeSubpath()
    ctx.paint(water,black)
    ctx.endPDFPage();ctx.closePDF()
}

try FileManager.default.createDirectory(at:iconset,withIntermediateDirectories:true)
try menuIcon()
for points in [16,32,128,256,512] {
    for density in 1...2 {
        let size=points*density
        let ctx=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,
                          space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x:0,y:CGFloat(size))
        ctx.scaleBy(x:CGFloat(size)/1024,y:-CGFloat(size)/1024)
        draw(ctx,size:size)
        let name="icon_\(points)x\(points)\(density==2 ? "@2x" : "").png"
        let file=iconset.appendingPathComponent(name)
        let dest=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
let task=Process()
task.executableURL=URL(fileURLWithPath:"/usr/bin/iconutil")
task.arguments=["--convert","icns","--output",root.appendingPathComponent("Pelagic.icns").path,iconset.path]
try task.run()
task.waitUntilExit()
if task.terminationStatus != 0 {
    // iconutil may reject valid PNGs when sandboxed. An ICNS file can also
    // store each resolution as a PNG chunk with a big-endian length header.
    func chunk(_ code: String, _ body: Data) -> Data {
        var result = Data(code.utf8)
        var size = UInt32(body.count + 8).bigEndian
        withUnsafeBytes(of: &size) { result.append(contentsOf: $0) }
        result.append(body)
        return result
    }
    var images = Data()
    for (points, normal, retina) in [(16, "icp4", "ic11"), (32, "icp5", "ic12"),
                                    (128, "ic07", "ic13"), (256, "ic08", "ic14"),
                                    (512, "ic09", "ic10")] {
        for code in [normal, retina] {
            let name = "icon_\(points)x\(points)\(code==retina ? "@2x" : "").png"
            let png = try Data(contentsOf: iconset.appendingPathComponent(name))
            images.append(chunk(code,png))
        }
    }
    try chunk("icns",images).write(to: root.appendingPathComponent("Pelagic.icns"),options:.atomic)
}
