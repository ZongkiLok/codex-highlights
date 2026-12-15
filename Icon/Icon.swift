import Cocoa
_ = NSApplication.shared
func color(_ hex:Int)->NSColor{NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)}
func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ c:Int){color(c).setFill();NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()}
func poly(_ pts:[CGPoint],_ c:Int){let p=NSBezierPath();p.move(to:pts[0]);for point in pts.dropFirst(){p.line(to:point)};p.close();color(c).setFill();p.fill()}
let dir=URL(fileURLWithPath:"Highlights.iconset")
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for size in [16,32,128,256,512]{
for scale in [1,2]{
let n=size*scale
let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.saveGraphicsState()
let ctx=NSGraphicsContext(bitmapImageRep:bitmap)!
NSGraphicsContext.current=ctx
let cg=ctx.cgContext
cg.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
let tile=NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:186,yRadius:186)
cg.saveGState()
cg.setShadow(offset:CGSize(width:0,height:-12),blur:19,color:NSColor.black.withAlphaComponent(0.24).cgColor)
color(0x123947).setFill();tile.fill();cg.restoreGState()
NSGradient(starting:color(0x207776),ending:color(0x09283F))!.draw(in:tile,angle:-70)
cg.saveGState();cg.setShadow(offset:CGSize(width:0,height:-13),blur:17,color:NSColor.black.withAlphaComponent(0.25).cgColor)
rect(238,227,476,564,74,0xB8D9D9);cg.restoreGState()
rect(238,248,476,553,74,0xF8FFFC)
rect(312,652,317,36,18,0x265063)
rect(312,559,226,36,18,0x265063)
rect(302,366,287,103,18,0xFFDC52)
cg.saveGState()
cg.translateBy(x:511,y:405);cg.rotate(by:-0.615)
cg.setShadow(offset:CGSize(width:0,height:-7),blur:12,color:NSColor.black.withAlphaComponent(0.22).cgColor)
rect(-77,77,154,422,37,0xFFCD2D)
cg.setShadow(offset:.zero,blur:0,color:nil)
rect(-77,115,154,347,12,0xFFDA39)
rect(-54,163,26,269,13,0xFFF295)
rect(-77,103,154,34,6,0xEDAA22)
poly([CGPoint(x:-77,y:112),CGPoint(x:77,y:112),CGPoint(x:41,y:25),CGPoint(x:-41,y:25)],0x13374C)
poly([CGPoint(x:-31,y:29),CGPoint(x:31,y:29),CGPoint(x:31,y:-1),CGPoint(x:-31,y:-45)],0xFFB21D)
cg.restoreGState()
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"))
}}
