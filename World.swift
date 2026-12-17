import Foundation

struct Weather: Codable, Equatable {
    var cloud: Double = 0.45, rain: Double = 0, wind: Double = 8, humidity: Double = 0.75
    var code: Int = 2
    var day: Bool = true
    var direction: Double = 90
    var storm: Bool { code >= 95 }
    var fog: Bool { code == 45 || code == 48 }
    var wet: Bool { rain > 0.05 || (51...99).contains(code) }
    static let clear = Weather(cloud: 0.12, rain: 0, wind: 5, humidity: 0.65, code: 0)
    static let monsoon = Weather(cloud: 0.95, rain: 5, wind: 34, humidity: 0.98, code: 95)
    static let mist = Weather(cloud: 0.55, rain: 0, wind: 3, humidity: 0.99, code: 45)
}
// Weather is opt-in. Round coordinates to a city-scale grid before saving or sending.
struct WeatherLocation: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    init?(latitude: Double, longitude: Double) {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.latitude = (latitude * 10).rounded() / 10
        self.longitude = (longitude * 10).rounded() / 10
    }
    var endpoint: URL? {
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        url?.queryItems = [URLQueryItem(name: "latitude", value: String(latitude)),
                           URLQueryItem(name: "longitude", value: String(longitude)),
                           URLQueryItem(name: "current", value: "weather_code,cloud_cover,precipitation,wind_speed_10m,wind_direction_10m,relative_humidity_2m,is_day"),
                           URLQueryItem(name: "timezone", value: "auto")]
        return url?.url
    }
}
struct Forecast: Decodable {
    struct Current: Decodable {
        let cloud_cover: Double?, precipitation: Double?, wind_speed_10m: Double?, relative_humidity_2m: Double?, weather_code: Int?, is_day: Int?, wind_direction_10m: Double?
    }
    let current: Current
    var weather: Weather {
        Weather(cloud: clamp((current.cloud_cover ?? 45)/100), rain: max(0,min(100,current.precipitation ?? 0)), wind: max(0,min(200,current.wind_speed_10m ?? 8)), humidity: clamp((current.relative_humidity_2m ?? 75)/100), code: current.weather_code ?? 2, day: current.is_day != 0, direction: current.wind_direction_10m ?? 90)
    }
}
func clamp(_ x: Double) -> Double { max(0,min(1,x)) }
func mix(_ a: Double,_ b: Double,_ t: Double) -> Double { a+(b-a)*t }
func smooth(_ x: Double) -> Double { let t = clamp(x); return t*t*(3-2*t) }
func hash(_ x: Int64,_ y: Int64,_ seed: UInt64) -> Double {
    var z = UInt64(bitPattern:x) &* 0x9e3779b185ebca87 &+ UInt64(bitPattern:y) &* 0xc2b2ae3d27d4eb4f &+ seed &+ 0x165667b19e3779f9
    z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9; z = (z ^ (z >> 27)) &* 0x94d049bb133111eb; z ^= z >> 31
    return Double(z >> 11) / 9007199254740992.0
}
func noise(_ x: Double,_ y: Double,_ seed: UInt64) -> Double {
    let ix = Int64(floor(x)), iy = Int64(floor(y)); let u = smooth(x-Double(ix)), v = smooth(y-Double(iy))
    return mix(mix(hash(ix,iy,seed),hash(ix+1,iy,seed),u),mix(hash(ix,iy+1,seed),hash(ix+1,iy+1,seed),u),v)
}
func fbm(_ x: Double,_ y: Double,_ seed: UInt64) -> Double {
    0.57*noise(x,y,seed)+0.28*noise(x*2.1,y*2.1,seed &+ 71)+0.15*noise(x*4.3,y*4.3,seed &+ 137)
}
struct Cell: Equatable, Codable { var glyph: UInt8 = 32; var shade: UInt8 = 0 }
struct Frame: Codable { let cols: Int; let rows: Int; let cells: [Cell]; let offset: Double; let event: String }
enum EventMode: String, CaseIterable { case auto, none, volcano, tornado }
struct World {
    let seed: UInt64
    let slopes = Array("///\\\\||!^v<>:;.,'`-".utf8)
    let rock = Array("///\\||<><>xx##%*=+::;".utf8)
    let grass = Array("//////\\\\||!;:.,'`iIl1".utf8)
    let water = Array("-_=~:..".utf8)
    let cloud = Array("///\\\\()||:;.,'`-".utf8)
    func pick(_ arr: [UInt8],_ q: Double) -> UInt8 { arr[min(arr.count-1,Int(clamp(q)*Double(arr.count)))] }
    func frame(cols: Int, rows: Int, time: Double, weather w: Weather, mode: EventMode = .auto, speed: Double = 1, integratedWind: Double? = nil) -> Frame {
        let c = max(1,min(cols,600)), r = max(1,min(rows,300))
        let t = max(0,min(time,1e12)), camera = t*1.65*max(0,min(speed,8)), origin = floor(camera)
        let h = Double(r), width = Double(c), direction = sin(w.direction * .pi/180), drift = (0.45 + min(w.wind,55)/12) * (direction > 0.05 ? -1 : 1)
        let windShift = integratedWind ?? t*drift, cloudShift = windShift*0.36
        let storm = w.storm, wet = w.wet
        let epoch = floor(t/220), phase = t-epoch*220, eventRoll = hash(Int64(epoch),999,seed)
        let event: String = mode == .volcano ? "volcano" : mode == .tornado ? "tornado" : mode == .none ? "none" : (phase > 45 && phase < 110 && eventRoll < 0.12 ? "volcano" : (storm && phase > 75 && phase < 135 && eventRoll > 0.55 ? "tornado" : "none"))
        let eventFade = mode == .auto ? smooth((phase-(event == "volcano" ? 45 : 75))/10)*smooth(((event == "volcano" ? 110 : 135)-phase)/10) : 1
        let eventX = width*(0.62+0.12*sin(epoch*2.1))-((mode == .auto ? phase-75 : 0)*0.25)
        var cells = [Cell](repeating:Cell(),count:c*r)
        for x in 0..<c {
            let wx = origin+Double(x), sx = Double(x)
            let biome = smooth((noise(wx/150,4,seed &+ 4)-0.33)/0.33)
            let ridge = pow(max(0,1-abs(noise(wx/53,2,seed &+ 10)*2-1)),3)
            let far = 0.715 - (0.055+0.15*biome)*pow(fbm(wx/62,2,seed &+ 11),1.3) - (0.015+0.11*biome)*ridge - 0.025*noise(wx/14,8,seed &+ 12)
            let mid = 0.755 - (0.06+0.12*biome)*pow(fbm(wx/36,6,seed &+ 25),1.7)
            let shore = 0.835 - 0.055*fbm(wx/47,1,seed &+ 39)
            let lake = smooth((noise(wx/92,11,seed &+ 40)-0.34)/0.35)
            let front = 0.925 - 0.065*fbm(wx/28,3,seed &+ 61) - (hash(Int64(wx),16,seed)>0.86 ? 0.045 : 0)
            let volcanoDist = abs(sx-eventX)/max(12,width*0.16)
            let volcanoTop = 0.65-0.27*max(0,1-volcanoDist) + 0.025*max(0,1-volcanoDist*5)
            for y in 0..<r {
                let yy = Double(y)/h, i = y*c+x
                let q = hash(Int64(wx),Int64(y),seed), q2 = hash(Int64(wx),Int64(y),seed &+ 19)
                var g: UInt8 = 32, s: UInt8 = 0
                let isVolcano = event == "volcano" && volcanoDist < 1 && yy >= volcanoTop && yy < mid && eventFade > 0.05
                if yy >= front {
                    let n = noise(wx/7,Double(y)/3,seed &+ 66)
                    if yy > front+0.045 || n+q*0.17 > 0.40 { g = 127; s = UInt8(1+Int(q*2)) }
                    else { g = pick(grass,q); s = q2 > 0.7 ? 6 : 3 }
                    if q > 0.92 && yy < 0.98 { g = pick(grass,q2); s = 7 }
                } else if yy >= shore {
                    let n = noise(wx/15,Double(y)/2.0,seed &+ 52)
                    if lake > 0.36 && n > 0.35 { g = pick(water,q2); s = UInt8(4+Int(q*3)); if sin(wx*0.15+t*1.5+Double(y)*1.4)>0.78 { s = 8 } }
                    else if n > 0.61 { g = 127; s = 2 }
                    else if q > 0.025 { g = pick(grass,q); s = q2 < 0.13 ? 3 : UInt8(5+Int(q2*3)) }
                } else if yy >= mid || isVolcano {
                    let n = fbm(wx/12,Double(y)/3.3,seed &+ 31)
                    let stripe = noise(wx/28,Double(y)/1.25,seed &+ 32)
                    if (stripe > 0.69 && n > 0.43) || n > 0.76 { g = 127; s = 2 }
                    else if q > 0.025 { g = pick(n > 0.43 ? rock : slopes,q2); s = q2 < 0.14 ? 3 : UInt8(5+Int(q*4)) }
                    if isVolcano && volcanoDist < 0.13 && q > 0.62 { g = pick(slopes,q2); s = 9 }
                } else if yy >= far {
                    let n = noise(wx/16,Double(y)/1.5,seed &+ 23)
                    if n > 0.67 && yy > far+0.035 { g = 127; s = 3 }
                    else if q > 0.07 { g = pick(slopes,q2); s = q2 < 0.26 ? 3 : UInt8(4+Int(q*3)) }
                } else {
                    // Sparse, irregular cloud islands on a largely empty sky.
                    let cx = (wx*0.62+cloudShift)/29, cy = yy*17
                    let cn = fbm(cx,cy,seed &+ 80)
                    let threshold = 0.73-0.15*clamp(w.cloud)
                    // The sky continues above the visible screen: no fixed empty top band.
                    // A gentle upper-sky bias permits cloud islands to drift behind the menu bar.
                    let band = sin((yy+0.15) * .pi * 1.35)
                    let upperSky = 0.035 * (1-smooth(yy/0.19))
                    if yy < 0.63 && cn > threshold+0.035*(1-band)-upperSky && q > 0.18 { g = pick(cloud,q2); s = q2 < 0.30 ? 3 : UInt8(5+Int(q*2)) }
                    if (w.wind > 12 || storm) && g == 32 && q > 0.96 && noise((wx+windShift)/20,Double(y)/2,seed &+ 82)>0.62 { g = 45; s = 4 }
                }
                // Mist blankets valley bottoms; it is transparent, never a solid overlay.
                let mist = w.fog ? 0.85 : clamp((w.humidity-0.77)*2.1)
                if mist > 0.12 && yy > 0.49 && yy < 0.86 && noise((wx+windShift*0.45)/33,Double(y)/3,seed &+ 92)>0.64-mist*0.20 && q2 < mist*0.70 { g = pick(water,q); s = 5 }
                if wet {
                    let rx = Int64(floor(wx + Double(y)*0.32 - windShift*0.25)), ry = Int64(floor(Double(y)-t*max(7,min(22,8+w.rain*2))))
                    if hash(rx,ry,seed &+ 100) > 0.997-max(0.006,min(0.09,w.rain*0.012)) { g = w.wind>14 ? 47 : 124; s = 6 }
                }
                if event == "volcano" && yy < volcanoTop+0.01 {
                    let lift = max(0,0.40-yy), center = eventX+lift*width*0.45+sin(yy*18+t*0.8)*3
                    let spread = 2+lift*width*0.20
                    if abs(sx-center)<spread && noise((sx-center)/5,yy*20-t*0.5,seed &+ 120)>0.43 && q < eventFade*0.75 { g = pick(cloud,q2); s = q>0.93 ? 9 : 5 }
                }
                if event == "tornado" && yy > 0.27 && yy < 0.81 {
                    let u = (yy-0.27)/0.54, center = eventX+sin(u*4+t*0.8)*6, radius = 1+width*0.065*pow(1-u,1.15)
                    if abs(sx-center)<radius && q < eventFade*(0.45+0.35*sin((sx-center)*0.35+yy*100-t*8)) { g = pick(slopes,q2); s = UInt8(5+Int(q*3)) }
                }
                if storm && Int(t*2)%137 == 0 && yy < 0.61 && abs(sx-width*0.76-sin(yy*45)*2)<0.6 { g = 124; s = 9 }
                cells[i] = Cell(glyph:g,shade:s)
            }
        }
        return Frame(cols:c,rows:r,cells:cells,offset:camera-origin,event:event)
    }
}
