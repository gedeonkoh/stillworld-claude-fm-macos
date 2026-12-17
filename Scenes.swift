import Foundation

// Every scene is a continuous, seeded field. Nothing loads a map, photo or sprite.
enum Scene: String, CaseIterable {
    case landscape, blackHole, nebula, moon, ocean, aurora, rings
    var label: String {
        switch self {
        case .landscape: return "Earth / live landscape"
        case .blackHole: return "Event horizon"
        case .nebula: return "Deep-space nebula"
        case .moon: return "Lunar frontier"
        case .ocean: return "Midnight fjord"
        case .aurora: return "Aurora over the mountains"
        case .rings: return "Ringed planet / deep-space voyage"
        }
    }
    var isDark: Bool { self != .landscape }
}
enum SceneMode: String, CaseIterable {
    case auto, landscape, blackHole, nebula, moon, ocean, aurora, rings
    var scene: Scene? { Scene(rawValue: rawValue) }
    var label: String { scene?.label ?? "Automatic journey" }
}
struct ScenePlan {
    let from: Scene, to: Scene, blend: Double
    static let duration = 180.0, transition = 8.0
    static func at(_ time: Double, mode: SceneMode, seed: UInt64) -> ScenePlan {
        if let scene=mode.scene { return ScenePlan(from:scene,to:scene,blend:0) }
        let t = max(0,min(time,1e12)), cycle = Int64(floor(t/duration)), phase = t-Double(cycle)*duration
        func scene(_ index:Int64)->Scene {
            if index == 0 { return .landscape }
            // Rotate all environments, with a seeded permutation for each tour.
            let n=Int64(Scene.allCases.count), group=index/n, slot=Int(index%n)
            var order=Scene.allCases
            for i in stride(from:order.count-1,through:1,by:-1) {
                let j=Int(hash(group,Int64(i),seed &+ 850)*Double(i+1))
                order.swapAt(i,j)
            }
            // Keep landscape at the start of each tour; no identical boundary pair.
            if let p=order.firstIndex(of:.landscape) { order.swapAt(0,p) }
            return order[slot]
        }
        let a=scene(cycle)
        let fade=smooth((phase-(duration-transition))/transition)
        return ScenePlan(from:a,to:fade>0 ? scene(cycle+1) : a,blend:fade)
    }
    var darkness: Double { mix(from.isDark ? 1:0,to.isDark ? 1:0,blend) }
}

// Showcase bodies are anchored. Only the voyage advances through seeded sectors.
struct CelestialBody {
    let id: Int64, x: Double, y: Double, radius: Double, kind: Int, tilt: Double, salt: UInt64
}
struct Meteor {
    let x: Double, y: Double, dx: Double, dy: Double, length: Double, fade: Double
}
func spaceCamera(_ time: Double, speed: Double) -> Double {
    (max(0,min(time,1e12))-125)*speed
}
func celestialBodies(scene:Scene,time:Double,aspect:Double,seed:UInt64)->[CelestialBody] {
    if scene != .rings {
        let radius: Double = scene == .blackHole ? 0.35 : (scene == .moon ? 0.21 : 0.56)
        let y: Double = scene == .blackHole ? 0.40 : (scene == .moon ? 0.31 : 0.42)
        return [CelestialBody(id:0,x:scene == .nebula ? 0 : aspect*0.07,y:y,radius:radius,kind:0,tilt:0.23,salt:seed)]
    }
    let camera=spaceCamera(time,speed:0.009)
    let spacing = scene == .blackHole ? 2.65 : (scene == .nebula ? 2.15 : (scene == .moon ? 1.55 : 1.75))
    let start=Int64(floor((camera-aspect/2-1.6)/spacing)), end=Int64(floor((camera+aspect/2+1.6)/spacing))
    return (start...end).map { id in
        let h=hash(id,1,seed), h2=hash(id,2,seed), h3=hash(id,3,seed)
        let x=Double(id)*spacing+0.10+(h-0.5)*0.28-camera
        let radius:Double, y:Double, kind:Int
        switch scene {
        case .blackHole: radius=0.30+h2*0.055; y=0.40+h3*0.075; kind=0
        case .moon: radius=0.15+h2*0.12; y=0.23+h3*0.15; kind=1
        case .nebula: radius=0.44+h2*0.14; y=0.40+h3*0.12; kind=2
        default: radius=0.12+h2*0.16; y=0.23+h3*0.40; kind=id == 0 ? 0 : Int(hash(id,4,seed)*5)
        }
        return CelestialBody(id:id,x:x,y:y,radius:radius,kind:kind,tilt:0.12+h*0.24,salt:seed &+ UInt64(bitPattern:id) &* 7919)
    }.filter { abs($0.x)<aspect/2+1.6 }
}
func spaceRocks(time:Double,aspect:Double,seed:UInt64)->[CelestialBody] {
    var result=[CelestialBody]()
    // Two independent parallax fields, bounded by the viewport rather than travel distance.
    for layer in 0..<2 {
        let camera=spaceCamera(time,speed:layer == 0 ? 0.020 : 0.040)
        let spacing=layer == 0 ? 0.26 : 0.50
        let first=Int64(floor((camera-aspect/2-0.2)/spacing)), last=Int64(floor((camera+aspect/2+0.2)/spacing))
        let k=seed &+ UInt64(layer)*173
        for id in first...last {
            let a=hash(id,11,k), b=hash(id,12,k), d=hash(id,13,k)
            if a<0.24 { continue }
            let x=Double(id)*spacing+(b-0.5)*spacing*0.75-camera
            let radius=layer == 0 ? 0.009+d*0.027 : 0.018+d*0.065
            result.append(CelestialBody(id:id,x:x,y:0.10+0.82*hash(id,14,k),radius:radius,kind:layer,tilt:b*6.28,salt:k &+ UInt64(bitPattern:id) &* 313))
        }
    }
    return result
}
func shootingStars(time:Double,aspect:Double,seed:UInt64)->[Meteor] {
    let t=max(0,min(time,1e12)), interval=10.0, epoch=Int64(floor(t/interval))
    var stars=[Meteor]()
    for e in (epoch-1)...epoch {
        let start=Double(e)*interval+0.7+hash(e,21,seed)*5
        let age=t-start, duration=2.0+hash(e,22,seed)*0.9
        guard age>=0 && age<duration else { continue }
        let direction=hash(e,23,seed)>0.5 ? 1.0 : -1.0
        let dx=direction*(0.28+0.21*hash(e,24,seed)), dy=0.13+0.15*hash(e,25,seed)
        let x = -direction*aspect*(0.28+hash(e,26,seed)*0.18)+age*dx
        let y=0.035+hash(e,27,seed)*0.19+age*dy
        stars.append(Meteor(x:x,y:y,dx:dx,dy:dy,length:0.20+hash(e,28,seed)*0.20,fade:smooth(age/0.18)*smooth((duration-age)/0.42)))
    }
    return stars
}

extension World {
    func sceneFrame(cols:Int,rows:Int,time:Double,weather:Weather,eventMode:EventMode,plan:ScenePlan,wind:Double?=nil)->Frame {
        func make(_ scene:Scene)->Frame {
            if scene == .landscape { return frame(cols:cols,rows:rows,time:time,weather:weather,mode:eventMode,integratedWind:wind) }
            return cosmicFrame(scene:scene,cols:cols,rows:rows,time:time,weather:weather)
        }
        let a=make(plan.from)
        guard plan.blend>0, plan.from != plan.to else { return a }
        let b=make(plan.to)
        // A fixed spatial threshold makes the dissolve monotonic, not random flicker.
        let cells=a.cells.enumerated().map { i, cell in
            hash(Int64(i%a.cols),Int64(i/a.cols),seed &+ 992) < plan.blend ? b.cells[i] : cell
        }
        return Frame(cols:a.cols,rows:a.rows,cells:cells,offset:mix(a.offset,b.offset,plan.blend),event:plan.blend<0.5 ? a.event:b.event)
    }
    func cosmicFrame(scene:Scene,cols:Int,rows:Int,time:Double,weather w:Weather)->Frame {
        if scene == .landscape { return frame(cols:cols,rows:rows,time:time,weather:w) }
        let c=max(1,min(cols,600)), r=max(1,min(rows,300)), t=max(0,min(time,1e12))
        let aspect=max(0.65,min(3.5,Double(c)/Double(r)*0.62))
        let scroll=t*0.72, base=Int64(floor(scroll))
        let sid=UInt64(Scene.allCases.firstIndex(of:scene) ?? 0)
        let k=seed &+ sid &* 1937
        let dust=Array("..:;-=+ox#".utf8)
        let ridgeGlyph=Array("/\\/\\xXo#=+:.".utf8)
        let waveGlyph=Array("..::-=~".utf8), orbitGlyph=Array("--=::..".utf8)
        var cells=[Cell](repeating:Cell(),count:c*r)
        let bodies=celestialBodies(scene:scene,time:t,aspect:aspect,seed:k)
        let rocks=scene == .rings ? spaceRocks(time:t,aspect:aspect,seed:k &+ 300) : []
        let meteors=[Scene.blackHole,.nebula,.moon,.rings].contains(scene) ? shootingStars(time:t,aspect:aspect,seed:k &+ 440) : []
        let starTravel=scene == .rings ? Int64(floor(spaceCamera(t,speed:0.0015)*Double(c)/aspect)) : 0
        for x in 0..<c {
            let wx=Double(x)+Double(base), u=(Double(x)+0.5)/Double(c), px=(u-0.5)*aspect
            let body=bodies.min { abs(px-$0.x)<abs(px-$1.x) }!
            let nearbyRocks=rocks.filter { abs(px-$0.x)<$0.radius*1.35 }
            let ridge=fbm(wx/38,4,k &+ 7), fine=fbm(wx/12,1,k &+ 19)
            let peaks=pow(1-abs(2*noise(wx/44,8,k &+ 42)-1),3)
            let relief=noise(wx/150,3,k &+ 98)
            let back=0.79-0.23*relief-0.22*ridge-0.12*peaks-0.05*fine
            // Three independent ridges with directional normals, not a single outlined silhouette.
            let mountainX = Double(x) / Double(c) * 230 + t * 0.13
            func ridgeHeight(_ x:Double,_ layer:Int)->Double {
                let salt=k &+ UInt64(layer)*211
                let f=fbm(x/(layer == 0 ? 48 : layer == 1 ? 31 : 22),4,salt)
                let jag=fbm(x/8,9,salt &+ 17)
                return 0.84+Double(layer)*0.065 - (0.34-Double(layer)*0.055)*pow(f,1.15)-0.11*jag
            }
            let ridges=(0..<3).map { ridgeHeight(mountainX*Double($0+2)/2,$0) }
            let normals=(0..<3).map { layer -> Double in
                let z=mountainX*Double(layer+2)/2
                return clamp(0.52+(ridgeHeight(z+1.5,layer)-ridgeHeight(z-1.5,layer))*16)
            }
            let voyageX=px+spaceCamera(t,speed:0.003)
            let curtainFold=0.5+0.5*sin(px*10+1.7*sin(px*3+t*0.045)+t*0.07)
            let curtainTop=0.10+0.075*sin(px*4+t*0.06)+0.055*sin(px*9-t*0.045)
            let curtainLength=0.24+0.23*curtainFold
            let filament=0.48+0.52*pow(0.5+0.5*sin(px*142+4*sin(px*8+t*0.09)),2)

            for y in 0..<r {
                let v=(Double(y)+0.5)/Double(r), i=y*c+x
                let q=hash(Int64(x)+base,Int64(y),k), q2=hash(Int64(x)+base,Int64(y),k &+ 55)
                let star=hash(Int64(x)+starTravel,Int64(y),k &+ 5)
                let surfaceX=Int64(floor((px-body.x)*Double(c)/aspect)), surfaceY=Int64(floor((v-body.y)*Double(r)))
                let bq=hash(surfaceX,surfaceY,body.salt), bq2=hash(surfaceX,surfaceY,body.salt &+ 55)
                var g:UInt8=32, s:UInt8=0
                func ink(_ glyph:UInt8,_ shade:UInt8) { g=glyph; s=shade }
                if star>0.992 { ink(star>0.999 ? 42:46,UInt8(4+Int(q2*5))) }
                switch scene {
                case .blackHole:
                    // Stylized gravitational lensing: a dark shadow, a bent image of
                    // the rear accretion disk, and the foreground disk crossing it.
                    // These are analytic emission fields, not a relativistic ray tracer.
                    let dx=px-body.x, dy=v-body.y
                    let tilt=body.tilt
                    let rx=dx*cos(tilt)-dy*sin(tilt), ry=dx*sin(tilt)+dy*cos(tilt)
                    let d=hypot(dx,dy), angle=atan2(ry,rx), radius=body.radius
                    let front=ry>=0
                    // Relativistic-looking asymmetry and moving, differential filaments.
                    let boost=0.78+0.22*cos(angle+0.55)
                    let arcWidth=(front ? 0.13:0.19)*(0.30+0.70*abs(sin(angle)))
                    let arcDistance=d-radius
                    let arcEnvelope=arcDistance>0 ? exp(-pow(arcDistance/max(0.001,arcWidth)*1.7,1.55)) : 0
                    let arcFade=smooth((arcWidth*1.85-arcDistance)/0.035)
                    let arcPhase=arcDistance*260+4*sin(angle*3-t*0.28)+2*sin(angle*9+t*0.15)
                    let arcThreads=0.62+0.38*pow(0.5+0.5*sin(arcPhase),2)
                    let arc=arcEnvelope*arcFade*arcThreads*boost*(front ? 0.80:1.18)
                    let photon=exp(-pow((d-radius-0.008)/0.006,2))*0.97
                    // The near side of a thin inclined disk is visible in front of the
                    // shadow; the far side is hidden by it and reappears in the arcs.
                    let diskY=ry-0.012
                    let rho=hypot(rx,diskY/0.205)
                    let inner=radius*1.03, outer=radius*3.6
                    let radialFade=smooth((rho-inner)/0.05)*smooth((outer-rho)/0.24)
                    let diskEnvelope=radialFade*exp(-max(0,rho-inner)*1.9)
                    let diskAngle=atan2(diskY/0.205,rx)
                    let diskPhase=rho*178+3*sin(diskAngle*3-t*(0.18+0.18/(rho+0.22)))+1.8*sin(rho*39+t*0.17)
                    let threads=0.46+0.54*pow(0.5+0.5*sin(diskPhase),2)
                    let disk=(d>=radius || diskY>0) ? diskEnvelope*threads*(1.0+0.22*cos(diskAngle+0.65))*1.65 : 0
                    // Stable dark core: no stars may shine through the shadow.
                    if d<radius { ink(127,1) }
                    let emission=clamp(max(arc,photon,disk))
                    if emission>0.055 {
                        // Density and glyph weight both encode brightness. Use the
                        // local tangent of each filament rather than random V texture.
                        let coverage=clamp(emission*2.25)
                        if bq<coverage || photon>0.65 {
                            let tangent: Double
                            if disk>max(arc,photon) {
                                let tx = -sin(diskAngle), ty = 0.205*cos(diskAngle)
                                tangent=atan2(-tx*sin(tilt)+ty*cos(tilt),tx*cos(tilt)+ty*sin(tilt))
                            } else { tangent=atan2(dx,-dy) }
                            let slope=sin(tangent)*cos(tangent)
                            let mark:UInt8 = abs(sin(tangent))<0.26 ? (bq2>0.5 ? 45:61) : (abs(cos(tangent))<0.26 ? 124 : (slope>0 ? 92:47))
                            let glyph:UInt8 = emission>0.80 && bq2>0.62 ? 35 : (emission<0.22 && bq2<0.65 ? 46 : mark)
                            ink(glyph,UInt8(4+Int(clamp(emission*0.87+0.13)*5)))
                        }
                    }
                    // Variable-height alien ridges occlude the lower disk in world space.
                    let horizon=0.86-0.22*relief-0.22*ridge-0.17*peaks-0.05*fine
                    if v>=horizon {
                        g=32; s=0
                        let depth=v-horizon, n=fbm(wx/11,Double(y)/3.4,k &+ 31)
                        let density=clamp(0.69-depth*1.45+n*0.25)
                        if q<density { ink(pick(ridgeGlyph,q2),UInt8(4+Int(clamp((1-depth*2)*n)*5))) }
                        if depth<0.035 && n>0.50 && q>0.32 { ink(pick(dust,q2),8) }
                    }
                case .nebula:
                    let drift=t*0.025
                    let dx=px-body.x, dy=v-body.y
                    let d=sqrt(dx*dx+dy*dy), a=atan2(dy,dx)
                    let spiral=pow(0.5+0.5*sin(a*2-d*17+t*0.08),2.6)
                    let n=fbm(dx*8+0.22*sin(a*3-d*6+drift),dy*10+0.17*cos(a*4+drift),k &+ 30)
                    let cloud=exp(-d*d/(body.radius*body.radius)*0.9)*(0.33+0.67*spiral)*n
                    if bq<cloud*1.7 && cloud>0.10 { ink(pick(dust,bq2),UInt8(4+Int(clamp(cloud*2.2+bq2*0.25)*5))) }
                    if d<0.085 && bq>0.20 { ink(pick(dust,0.6+bq2*0.4),9) }
                case .moon:
                    let dx=px-body.x, dy=v-body.y
                    let d=sqrt(dx*dx+dy*dy), radius=body.radius
                    if d<radius {
                        let n=fbm(dx*37+0.30*sin(t*0.035),dy*37,body.salt &+ 40)
                        let light=clamp((dx/radius+0.65)*1.4)
                        g=32; s=0
                        if bq<0.30+light*0.65 { ink(pick(dust,clamp(n*0.7+light*0.3)),UInt8(4+Int(clamp(n*0.45+light*0.55)*5))) }
                    }
                    if v>=back {
                        let depth=v-back, n=fbm(wx/16,Double(y)/4,k &+ 44)
                        g=32; s=0
                        if q<clamp(0.74-depth*0.5+n*0.20) { ink(pick(depth<0.055 ? ridgeGlyph:dust,q2),UInt8(4+Int(clamp(n*0.8+(depth<0.05 ? 0.3:0))*5))) }
                        if n<0.34 && depth>0.07 { g=32; s=0 }
                    }
                case .ocean:
                    // Open sea at night: no mountain mask or hard cloud cutoff.
                    let waterline=0.69
                    let cloud=fbm(wx/48+t*0.018,v*12,k &+ 50)
                    let cloudStrength=smooth((cloud-0.46)/0.29)*smooth((waterline-v)/0.22)
                    if v<waterline && q<cloudStrength*0.72 {
                        ink(pick(dust,cloudStrength),UInt8(4+Int(clamp(cloudStrength*0.64)*5)))
                    }
                    if v>=waterline {
                        g=32; s=0
                        let depth=(v-waterline)/(1-waterline)
                        let wave=noise(wx/(18+depth*25)+t*0.11,Double(y)/(0.9+depth*1.0),k &+ 51)
                        let crest=clamp((wave-0.32)*2.15)*smooth(depth*8+0.25)
                        let ripple = 0.5+0.5*sin(Double(y)*2.1 + noise(wx/34,depth*7,k &+ 52)*5 - t*0.8)
                        let coverage = clamp(0.12+crest*0.83+ripple*0.09)
                        if q<coverage { ink(pick(waveGlyph,clamp(crest*0.62+q2*0.38)),UInt8(4+Int(clamp(crest*0.69+q2*0.15)*5))) }
                    }
                case .aurora:
                    // Folded, overlapping ribbons: bright lower hems and fading vertical rays.
                    let lower=curtainTop+curtainLength
                    let z=(lower-v)/curtainLength
                    let ray=fbm(px*36+t*0.025,v*2,k &+ 61)
                    let edge=smooth(z/0.045)*exp(-max(0,z)*3.2)*smooth((1-z)/0.32)
                    let hem=exp(-pow((z-0.065)/0.055,2))
                    let secondLower=0.40+0.09*sin(px*6-t*0.035)+0.07*sin(px*13+t*0.03)
                    let z2=(secondLower-v)/0.30
                    let second=smooth(z2/0.07)*exp(-max(0,z2)*4)*smooth((1-z2)/0.22)
                    let intensity=clamp((edge*1.45+hem*0.85)*filament*(0.65+ray*0.65)+second*0.45)
                    if q<intensity*1.9 && intensity>0.065 {
                        let mark:UInt8 = intensity<0.16 ? 46 : (q2<0.65 ? 124 : (curtainFold>0.5 ? 47:92))
                        ink(mark,UInt8(4+Int(clamp(intensity*1.18)*5)))
                    }
                    // Back-to-front opaque terrain layers with distinct depth palettes.
                    for layer in 0..<3 where v>=ridges[layer] {
                        let depth=v-ridges[layer]
                        let n=fbm(mountainX/(7+Double(layer)*2),v*28,k &+ UInt64(layer)*117)
                        let slope=normals[layer]
                        let snow=clamp(1-depth/(0.065+0.07*n))*smooth((n-0.24)/0.45)
                        let face=clamp(0.10+0.80*slope+0.35*(n-0.5)+snow*0.30)
                        ink(127,UInt8(layer == 0 ? 3 : layer == 1 ? 2 : 1))
                        if q<clamp(0.32+face*0.45-depth*0.35) {
                            let g=face>0.55 ? pick(dust,clamp(face*0.8+q2*0.2)) : pick(ridgeGlyph,q2)
                            let light=clamp(face*(0.49+Double(layer)*0.16)+snow*0.30)
                            ink(g,UInt8(4+Int(light*5)))
                        }
                    }
                case .rings:
                    // A distant dust lane and star clusters add scale without filling the sky.
                    let lane=0.42+0.17*sin(voyageX*2.1)+0.09*sin(voyageX*5.2)
                    let mist=fbm(voyageX*4.8,v*12,k &+ 95)
                    let haze=exp(-pow((v-lane)/0.19,2))*smooth((mist-0.39)/0.43)
                    if g==32 && star<haze*0.42 { ink(star<haze*0.055 ? 43:46,UInt8(4+Int(haze*4))) }
                    // Far-off spiral galaxy in its own slow-moving parallax sector.
                    let gs=Int64(floor((voyageX+0.9)/1.8))
                    let gx=voyageX-Double(gs)*1.8, gy=v-(0.17+0.22*hash(gs,31,k))
                    let gd=hypot(gx,gy*1.9), ga=atan2(gy*1.9,gx)
                    let arm=pow(0.5+0.5*sin(ga*2-gd*28+t*0.018),3)
                    let glow=exp(-gd*gd/0.035)*(0.14+0.86*arm)*smooth((0.29-gd)/0.09)
                    if hash(gs,32,k)>0.45 && g==32 && star<glow*0.66 {
                        ink(gd<0.023 ? 42 : pick(dust,glow),UInt8(4+Int(clamp(glow)*5)))
                    }
                    // Occasional slow comet with a curved dust tail and a brighter core.
                    let ce=Int64(floor(t/95)), ca=t-Double(ce)*95
                    if ca>8 && ca<39 && hash(ce,5,k)>0.22 {
                        let age=(ca-8)/31, cx=aspect*(0.68-1.36*age), cy=0.16+0.31*age+0.06*hash(ce,6,k)
                        let tx=px-cx, ty=v-cy, fade=smooth(age*8)*smooth((1-age)*8)
                        let tail=tx>=0 ? exp(-tx*5)*exp(-pow((ty+0.22*tx-0.26*tx*tx)/(0.013+tx*0.09),2))*fade : 0
                        if hypot(tx,ty)<0.014 && fade>0.1 { ink(42,9) }
                        else if tail>0.045 && q<tail*0.72 { ink(tail>0.38 ? 45:46,UInt8(4+Int(clamp(tail)*5))) }
                    }
                    let dx=px-body.x, dy=v-body.y, angle = -body.tilt
                    let rx=dx*cos(angle)-dy*sin(angle), ry=dx*sin(angle)+dy*cos(angle)
                    let ring=hypot(rx,ry*3.5), planet=hypot(dx,dy), radius=body.radius
                    let ringVisible=(body.kind==0 || body.kind==3) && ring>radius*1.26 && ring<radius*2.4 && (planet>radius || ry>0)
                    if planet<radius {
                        let nx=dx/radius, ny=dy/radius, nz=sqrt(max(0,1-nx*nx-ny*ny))
                        let light=clamp(0.55*nz-0.46*nx-0.30*ny+0.16)
                        let n=fbm(nx*4,ny*6,body.salt &+ 74)
                        let band=0.5+0.5*sin(ny*32+n*5+t*0.018)
                        let texture=body.kind==0 || body.kind==2 ? 0.30+0.45*band+0.25*n : (body.kind==1 ? 0.35+0.65*n : 0.30+0.70*pow(n,1.7))
                        let shade=clamp(light*texture*1.55)
                        // Keep the planet's night side gray, not a solid black pixel mass.
                        let rim=exp(-pow((planet/radius-0.975)/0.025,2))*clamp(0.45-nx*0.6-ny*0.2)
                        ink(127,3)
                        if bq<0.31+shade*0.92 || rim>0.35 {
                            let value=clamp(0.10+shade*0.83+rim*0.32)
                            ink(pick(dust,value),UInt8(4+Int(value*5)))
                        }
                    }
                    if ringVisible && bq>0.16 && sin(ring/radius*36+t*0.045) > -0.60 { ink(pick(orbitGlyph,bq2),UInt8(5+Int(bq2*4))) }
                    // A small companion moon is attached to its host, not the viewport.
                    if body.kind==1 || body.kind==4 {
                        let mx=dx-radius*1.75, my=dy+radius*0.55, md=hypot(mx,my), mr=radius*0.20
                        if md<mr { ink(127,3); if bq<clamp(0.7-mx/mr*0.45) { ink(pick(dust,bq2),UInt8(4+Int(bq2*4))) } }
                    }
                    // Irregular asteroid silhouettes pass in front at two different speeds.
                    for rock in nearbyRocks {
                        let ax=(px-rock.x)/rock.radius, ay=(v-rock.y)/rock.radius
                        let theta=atan2(ay,ax)+rock.tilt
                        let edge=0.83+0.13*sin(theta*3)+0.10*cos(theta*5+rock.tilt)
                        if hypot(ax,ay)<edge {
                            ink(127,3)
                            let n=fbm(ax*3,ay*3,rock.salt)
                            let light=clamp(0.40-ax*0.35-ay*0.30+n*0.45)
                            let rq=hash(Int64(floor(ax*rock.radius*Double(c)/aspect)),Int64(floor(ay*rock.radius*Double(r))),rock.salt)
                            if rq<0.42+light*0.55 { ink(pick(ridgeGlyph,clamp(light*0.7+n*0.3)),UInt8(4+Int(light*4))) }
                        }
                    }
                case .landscape: break
                }
                // Keep foreground silhouettes and the dark black-hole shadow intact.
                let holeHorizon=0.86-0.22*relief-0.22*ridge-0.17*peaks-0.05*fine
                let meteorSky = scene == .blackHole ? (v<holeHorizon && hypot(px-body.x,v-body.y)>body.radius) : (scene == .moon ? v<back && hypot(px-body.x,v-body.y)>body.radius : true)
                if meteorSky {
                for m in meteors {
                    let dx=px-m.x, dy=v-m.y, norm=hypot(m.dx,m.dy)
                    let along = -(dx*m.dx+dy*m.dy)/norm, across=abs(dx*m.dy-dy*m.dx)/norm
                    let thickness=max(aspect/Double(c),1/Double(r))*1.05
                    if along >= -thickness && along<m.length && across<thickness {
                        let glow=clamp((1-max(0,along)/m.length)*m.fade)
                        if glow>0.055 { ink(along<thickness ? 42 : (glow<0.25 ? 46 : (m.dx>0 ? 92:47)),UInt8(5+Int(glow*4))) }
                    }
                }
                }
                cells[i]=Cell(glyph:g,shade:s)
            }
        }
        return Frame(cols:c,rows:r,cells:cells,offset:0,event:scene.rawValue)
    }
}
