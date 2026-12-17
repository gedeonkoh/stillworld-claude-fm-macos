import Foundation

struct PlayingItem: Equatable {
    let title: String
    let artist: String
    let url: String?
    var displayText: String {
        let name = title.split(whereSeparator: \.isNewline).joined(separator:" ")
        let performer = artist.split(whereSeparator: \.isNewline).joined(separator:" ")
        return performer.isEmpty ? name : name + " — " + performer
    }
}
struct PlaybackResponse: Decodable {
    struct Item: Decodable {
        struct Artist: Decodable { let name: String }
        struct Show: Decodable { let name: String }
        let name: String
        let artists: [Artist]?
        let show: Show?
        let external_urls: [String:String]?
    }
    let is_playing: Bool
    let item: Item?
    var playing: PlayingItem? {
        guard is_playing, let item = item else { return nil }
        return PlayingItem(title:item.name,artist:item.artists?.map(\.name).joined(separator:", ") ?? item.show?.name ?? "",url:item.external_urls?["spotify"])
    }
}
struct MusicOverlay {
    private(set) var track: PlayingItem?
    private(set) var amount = 0.0
    private(set) var age = 0.0
    private(set) var active = false
    mutating func update(_ value: PlayingItem?) {
        active = value != nil
        if let value = value, value != track { track = value; age = 0 }
    }
    mutating func tick(_ dt: Double) {
        let dt = max(0,min(dt,0.25))
        amount = max(0,min(1,amount + dt * (active ? 3.8 : -4.5)))
        if active { age += dt }
        if amount == 0 && !active { track = nil; age = 0 }
    }
    var opacity: Double { amount * amount * (3-2*amount) }
    var scale: Double { 0.82 + 0.18 * opacity + (active ? 0.045*sin(amount * .pi) : 0) }
}
func formEncode(_ values: [String:String]) -> Data {
    let allowed = CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    return Data(values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters:allowed) ?? "")" }.joined(separator:"&").utf8)
}
func callbackCode(_ target:String, expectedState:String) -> String? {
    guard let u = URLComponents(string:"http://127.0.0.1:43821" + target), u.path == "/callback", let items = u.queryItems,
          items.filter({$0.name == "state"}).count == 1,
          items.first(where:{$0.name == "state"})?.value == expectedState,
          items.filter({$0.name == "code"}).count == 1,
          !items.contains(where:{$0.name == "error"}) else { return nil }
    return items.first(where:{$0.name == "code"})?.value.flatMap { $0.isEmpty ? nil : $0 }
}

// A short title stays stationary; long titles scroll with a pause at each end.
func musicScrollOffset(full:Double,available:Double,age:Double)->Double {
    let overflow = max(0,full-available)
    guard overflow > 0 else { return 0 }
    let travel = overflow/24, cycle = 4+2*travel
    let phase = max(0,age).truncatingRemainder(dividingBy:cycle)
    if phase < 2 { return 0 }
    if phase < 2+travel { return min(overflow,(phase-2)*24) }
    if phase < 4+travel { return overflow }
    return max(0,overflow-(phase-4-travel)*24)
}

// Persisted independently of the wallpaper palette. Missing or invalid settings use floating.
enum MusicBackdrop: Int, CaseIterable {
    case floating = 0, graphite = 1
    var label: String {
        switch self {
        case .floating: return "Floating / dim landscape characters"
        case .graphite: return "Dark graphite / Claude FM style"
        }
    }
    static func saved(_ raw: Int) -> MusicBackdrop { MusicBackdrop(rawValue: raw) ?? .floating }
    // Preserve the previous shared style on first upgrade, then save independently.
    static func savedFocus(_ raw: Int?, previousMusic: MusicBackdrop) -> MusicBackdrop {
        raw.map { saved($0) } ?? previousMusic
    }
    var dimLayers: Int { 12 }
    // Repeated translucent sky-colored fills reduce only existing scene contrast.
    // Their overlapping alpha is exactly the requested center attenuation.
    func dimLayerAlpha(visibility: Double) -> Double {
        let target = 0.86 * max(0,min(1,visibility))
        return 1 - pow(1-target,1/Double(dimLayers))
    }
}

// Shared size for both the Spotify overlay and focus timer, in native points.
func overlayPointSize(width: Double) -> Double { max(10,min(15,width/115)) }

// Smooth, local contrast reduction. No sky-colored rectangle is painted.
struct FocusFeather {
    let x: Double, y: Double, halfWidth: Double, halfHeight: Double
    let fontSize: Double, lightInk: Bool
    func strength(x px: Double, y py: Double) -> Double {
        let dx = max(0,abs(px-x)-halfWidth)/(fontSize*3.5)
        let dy = max(0,abs(py-y)-halfHeight)/(fontSize*2.8)
        let d = dx*dx+dy*dy
        guard d < 1 else { return 0 }
        let t = 1-sqrt(d)
        return 0.82*t*t*t*(t*(t*6-15)+10)
    }
    func attenuation(x: Double,y: Double,luminance: Double,sky: Double,solid: Bool) -> Double {
        let a = strength(x:x,y:y)
        let competing = lightInk ? luminance > sky : luminance < sky
        if solid && !competing { return 0 }
        return competing ? a : a*0.12
    }
}
