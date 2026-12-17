import AppKit
import CoreText
import Foundation
import CoreGraphics

final class State {
    let world: World
    var target = Weather(), current = Weather()
    var mode: EventMode = .auto
    var override: Weather? = nil
    var theme = 0
    var fps = 15.0
    var paused = false
    var time: Double = 125
    var windTravel: Double = 0
    var sceneTime: Double = 0
    var sceneMode: SceneMode = .auto
    var scenePlan: ScenePlan { ScenePlan.at(sceneTime,mode:sceneMode,seed:world.seed) }
    var music = MusicOverlay()
    var musicEnabled = true
    var musicBackdrop: MusicBackdrop = .floating
    var weatherStatus = "Offline • live weather not configured"
    var location: WeatherLocation?
    let defaults = UserDefaults.standard
    init() {
        let saved = defaults.string(forKey:"seed").flatMap { UInt64($0) }
        let seed = saved ?? UInt64.random(in:1...UInt64.max-1)
        world = World(seed:seed)
        defaults.set(String(seed),forKey:"seed")
        theme = max(0,min(2,defaults.integer(forKey:"theme")))
        sceneMode = defaults.string(forKey:"sceneMode").flatMap(SceneMode.init(rawValue:)) ?? .auto
        musicEnabled = defaults.object(forKey:"musicEnabled") as? Bool ?? true
        musicBackdrop = MusicBackdrop.saved(defaults.integer(forKey:"musicBackdrop"))
        if let data = defaults.data(forKey:"weatherLocation"), let saved = try? JSONDecoder().decode(WeatherLocation.self,from:data) {
            location = WeatherLocation(latitude:saved.latitude,longitude:saved.longitude)
        }
        if location != nil, let data = defaults.data(forKey:"weather"), let w = try? JSONDecoder().decode(Weather.self,from:data) {
            target = w; current = w; weatherStatus = "Cached weather (offline until refresh)"
        }
    }
    func advance(_ dt: Double) {
        if !paused {
            time += dt; sceneTime += dt
            let direction = sin(current.direction * .pi/180)
            windTravel += dt*(0.45+min(current.wind,55)/12)*(direction > 0.05 ? -1 : 1)
        }
        let w = override ?? target, a = 1-exp(-dt/5)
        current.cloud = mix(current.cloud,w.cloud,a); current.rain = mix(current.rain,w.rain,a)
        current.wind = mix(current.wind,w.wind,a); current.humidity = mix(current.humidity,w.humidity,a)
        let angle = (w.direction-current.direction+540).truncatingRemainder(dividingBy:360)-180
        current.direction = (current.direction+angle*a+360).truncatingRemainder(dividingBy:360)
        current.code = w.code; current.day = w.day
    }
}
final class WallpaperView: NSView {
    let state: State
    private var font: CTFont?
    private var fontSize: CGFloat = 0
    private var mapping = [CGGlyph](repeating:0,count:128)
    init(frame:NSRect,state:State) { self.state=state; super.init(frame:frame); wantsLayer=true; layer?.isOpaque=true }
    required init?(coder:NSCoder) { fatalError("No storyboard") }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect:NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, bounds.width > 0, bounds.height > 0 else { return }
        // Native point sizes scale with the display's backing scale; no image interpolation.
        let size = max(7,min(15,bounds.width/185))
        if font == nil || abs(size-fontSize)>0.1 {
            let f = CTFontCreateWithName("Menlo" as CFString,size,nil); font = f; fontSize=size
            var chars = (0..<128).map { UniChar($0) }
            chars.withUnsafeMutableBufferPointer { cp in
                mapping.withUnsafeMutableBufferPointer { gp in
                    _ = CTFontGetGlyphsForCharacters(f,cp.baseAddress!,gp.baseAddress!,128)
                }
            }
        }
        guard let f = font else { return }
        var glyph = mapping[77], advance = CGSize.zero
        _ = CTFontGetAdvancesForGlyphs(f,.horizontal,&glyph,&advance,1)
        let cw = max(3,advance.width), ch = max(6,ceil(size*0.97))
        let cols = Int(ceil(bounds.width/cw))+2, rows = Int(ceil(bounds.height/ch))+1
        let plan = state.scenePlan
        let frame = state.world.sceneFrame(cols:cols,rows:rows,time:state.time,weather:state.current,eventMode:state.mode,plan:plan,wind:state.windTravel)
        let palettes: [[CGFloat]] = [
            [0.34,0.045,0.065,0.10,0.74,0.82,0.88,0.93,0.96,0.99],
            [0.90,0.13,0.20,0.31,0.62,0.54,0.44,0.35,0.25,0.12],
            [0.16,0.045,0.075,0.10,0.28,0.36,0.47,0.58,0.70,0.83]
        ]
        let spacePalette: [CGFloat] = [0.13,0.065,0.12,0.19,0.40,0.54,0.68,0.80,0.91,0.98]
        let darkness = CGFloat(plan.darkness)
        let palette = zip(palettes[state.theme],spacePalette).map { $0.0*(1-darkness)+$0.1*darkness }
        let dim: CGFloat = state.current.day || state.theme == 2 ? 0 : 0.025
        func color(_ shade:Int)->CGColor {
            let v = max(0,palette[shade] - (shade == 0 || state.theme != 0 ? dim : 0))
            if state.theme == 0 && shade >= 4 {
                return CGColor(red:v,green:max(0,v-0.008),blue:max(0,v-0.035),alpha:1)
            }
            return CGColor(gray:v,alpha:1)
        }
        ctx.setFillColor(color(0)); ctx.fill(bounds)
        ctx.setAllowsAntialiasing(true); ctx.setShouldAntialias(true); ctx.textMatrix = .identity
        var gs = [[CGGlyph]](repeating:[],count:10), ps = [[CGPoint]](repeating:[],count:10), rects = [[CGRect]](repeating:[],count:10)
        let baseline = (ch-CTFontGetAscent(f)-CTFontGetDescent(f))/2+CTFontGetDescent(f)
        for y in 0..<frame.rows {
            let py = bounds.height-CGFloat(y+1)*ch
            for x in 0..<frame.cols {
                let cell = frame.cells[y*frame.cols+x]; if cell.glyph == 32 { continue }
                let px = (CGFloat(x)-CGFloat(frame.offset))*cw, s = Int(cell.shade)
                if cell.glyph == 127 { rects[s].append(CGRect(x:px,y:py,width:cw+0.15,height:ch+0.15)) }
                else { gs[s].append(mapping[Int(cell.glyph)]); ps[s].append(CGPoint(x:px,y:py+baseline)) }
            }
        }
        for s in 1..<10 {
            ctx.setFillColor(color(s))
            if !rects[s].isEmpty { ctx.fill(rects[s]) }
            if !gs[s].isEmpty {
                gs[s].withUnsafeBufferPointer { gp in ps[s].withUnsafeBufferPointer { pp in
                    CTFontDrawGlyphs(f,gp.baseAddress!,pp.baseAddress!,gp.count,ctx)
                } }
            }
        }
        ctx.setAlpha(1)
        drawMusic(ctx:ctx,sky:color(0),lightSky:palette[0]>0.65)
    }
    // Native typography and backdrop renderer for the music overlay.
    private func overlayFont() -> CTFont {
        CTFontCreateWithName("Menlo" as CFString,CGFloat(overlayPointSize(width:Double(bounds.width))),nil)
    }
    private func overlayInk(lightSky:Bool, style:MusicBackdrop) -> CGColor {
        lightSky && style == .floating ? CGColor(gray:0.10,alpha:1) : CGColor(red:0.98,green:0.97,blue:0.94,alpha:1)
    }
    private func drawOverlayBackdrop(ctx:CGContext, panel:CGRect, sky:CGColor, opacity:Double, style:MusicBackdrop) {
        switch style {
        case .floating:
            ctx.setFillColor(sky)
            ctx.setAlpha(CGFloat(style.dimLayerAlpha(visibility:opacity)))
            let layers = style.dimLayers
            for i in 0..<layers {
                let spread = CGFloat(layers-1-i)/CGFloat(layers-1)*13
                let soft = panel.insetBy(dx:-spread,dy:-spread)
                ctx.addPath(CGPath(roundedRect:soft,cornerWidth:4+spread,cornerHeight:4+spread,transform:nil))
                ctx.fillPath()
            }
        case .graphite:
            ctx.setAlpha(CGFloat(opacity))
            ctx.setFillColor(CGColor(red:0.13,green:0.13,blue:0.13,alpha:0.96))
            ctx.fill(panel)
        }
    }
    private func drawMusic(ctx:CGContext,sky:CGColor,lightSky:Bool) {
        let music = state.music
        guard music.amount > 0, let track = music.track, bounds.width > 180, bounds.height > 120 else { return }
        let f = overlayFont()
        let ink = overlayInk(lightSky:lightSky,style:state.musicBackdrop)
        func line(_ value:String)->CTLine {
            let attrs:[NSAttributedString.Key:Any] = [NSAttributedString.Key(kCTFontAttributeName as String):f,NSAttributedString.Key(kCTForegroundColorAttributeName as String):ink]
            return CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:attrs))
        }
        func measure(_ l:CTLine)->CGFloat { CGFloat(CTLineGetTypographicBounds(l,nil,nil,nil)) }
        let note = line("♪  "), title = line(track.displayText)
        let prefix = measure(note), full = measure(title)
        let margin:CGFloat = 24
        let maxWidth = min(bounds.width-2*margin,max(180,bounds.width*0.34))
        let available = min(full,max(0,maxWidth-prefix))
        let width = prefix+available
        let ascent = CTFontGetAscent(f), descent = CTFontGetDescent(f)
        let height = ceil(ascent+descent+2)
        var menuHeight = NSStatusBar.system.thickness
        if #available(macOS 12.0, *) { menuHeight = max(menuHeight,window?.screen?.safeAreaInsets.top ?? 0) }
        let top = bounds.height-menuHeight-17
        guard width > prefix, top-height >= 0 else { return }
        ctx.saveGState(); defer { ctx.restoreGState() }
        ctx.translateBy(x:bounds.width-margin,y:top)
        ctx.scaleBy(x:CGFloat(music.scale),y:CGFloat(music.scale))
        ctx.translateBy(x:-width,y:-height)
        // Background uses the same transform as text, so both pop in/out together.
        // Match the exact sky color in floating mode: untouched sky is unchanged.
        let panel = CGRect(x:-9,y:-5,width:width+18,height:height+10)
        drawOverlayBackdrop(ctx:ctx,panel:panel,sky:sky,opacity:music.opacity,style:state.musicBackdrop)
        ctx.setAlpha(CGFloat(music.opacity)); ctx.textMatrix = .identity
        let baseline = descent+1
        ctx.textPosition = CGPoint(x:0,y:baseline); CTLineDraw(note,ctx)
        ctx.clip(to:CGRect(x:prefix,y:0,width:available,height:height))
        let offset = musicScrollOffset(full:Double(full),available:Double(available),age:music.age)
        ctx.textPosition = CGPoint(x:prefix-CGFloat(offset),y:baseline)
        CTLineDraw(title,ctx)
    }
}
final class DesktopWindow: NSWindow {
    // AppKit can otherwise constrain a window to the usable desktop area.
    // Keep this noninteractive desktop window at the full physical screen frame.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
final class Controller: NSObject, NSApplicationDelegate {
    let state = State()
    let spotify = SpotifyClient()
    var demoMusic = false
    var musicWasVisible = false
    var windows:[DesktopWindow]=[]
    var item:NSStatusItem!
    var timer:Timer?, weatherTimer:Timer?
    var last = ProcessInfo.processInfo.systemUptime
    var sleeping=false, fetching=false
    var weatherGeneration = 0
    var weatherRequest: URLSessionDataTask?
    private let weatherSession = URLSession(configuration:.ephemeral)

    func applicationDidFinishLaunching(_ notification:Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.title = "≋"
        item.button?.toolTip = "Stillworld — ASCII live wallpaper"
        spotify.changed = { [weak self] song,_ in
            guard let self=self else { return }
            if !self.demoMusic { self.state.music.update(self.state.musicEnabled ? song : nil) }
            self.rebuildMenu()
        }
        rebuildMenu(); rebuildWindows(); startTimer(); fetchWeather(); spotify.start()
        weatherTimer = Timer.scheduledTimer(withTimeInterval:600,repeats:true) { [weak self] _ in self?.fetchWeather() }
        NotificationCenter.default.addObserver(self,selector:#selector(screenChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self,selector:#selector(screenChanged),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        nc.addObserver(self,selector:#selector(sleepNow),name:NSWorkspace.screensDidSleepNotification,object:nil)
        nc.addObserver(self,selector:#selector(wakeNow),name:NSWorkspace.screensDidWakeNotification,object:nil)
        nc.addObserver(self,selector:#selector(sleepNow),name:NSWorkspace.willSleepNotification,object:nil)
        nc.addObserver(self,selector:#selector(wakeNow),name:NSWorkspace.didWakeNotification,object:nil)
    }
    @objc func screenChanged(_ n:Notification) {
        if n.name == NSWorkspace.activeSpaceDidChangeNotification { for w in windows { w.orderFrontRegardless() } }
        else { rebuildWindows() }
    }
    @objc func sleepNow(_ n:Notification) { sleeping=true; spotify.sleep(true) }
    @objc func wakeNow(_ n:Notification) { sleeping=false; spotify.sleep(false); last=ProcessInfo.processInfo.systemUptime; rebuildWindows(); fetchWeather() }
    func rebuildWindows() {
        for w in windows { w.orderOut(nil); w.close() }; windows.removeAll()
        for screen in NSScreen.screens {
            let w = DesktopWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false,screen:screen)
            w.isReleasedWhenClosed=false; w.setFrame(screen.frame,display:false)
            w.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))-1)
            w.collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle]
            w.ignoresMouseEvents=true; w.hasShadow=false; w.isOpaque=true; w.backgroundColor=NSColor(white:0.35,alpha:1)
            w.contentView=WallpaperView(frame:NSRect(origin:.zero,size:screen.frame.size),state:state)
            windows.append(w); w.orderFrontRegardless()
            w.setFrame(screen.frame,display:true)
        }
    }
    func startTimer() {
        timer?.invalidate(); last=ProcessInfo.processInfo.systemUptime
        let t=Timer(timeInterval:1/state.fps,repeats:true) { [weak self] _ in self?.tick() }
        t.tolerance=0.008; RunLoop.main.add(t,forMode:.common); timer=t
    }
    func tick() {
        let now=ProcessInfo.processInfo.systemUptime, dt=min(0.25,max(0,now-last)); last=now
        guard !sleeping else { return }
        state.advance(dt)
        state.music.tick(dt)
        guard !state.paused || state.music.amount>0 || musicWasVisible else { return }
        musicWasVisible = state.music.amount>0
        for w in windows { w.contentView?.needsDisplay=true }
    }
    func fetchWeather() {
        guard !sleeping, !fetching, let endpoint=state.location?.endpoint else { return }; fetching=true
        let generation=weatherGeneration
        var request=URLRequest(url:endpoint); request.timeoutInterval=12
        weatherRequest = weatherSession.dataTask(with:request) { [weak self] data,response,error in
            let http=response as? HTTPURLResponse
            let result:Weather? = (error == nil && http?.statusCode == 200) ? data.flatMap { try? JSONDecoder().decode(Forecast.self,from:$0).weather } : nil
            DispatchQueue.main.async {
                guard let self=self, self.weatherGeneration == generation else { return }; self.fetching=false; self.weatherRequest=nil
                if let w=result {
                    self.state.target=w
                    self.state.defaults.set(try? JSONEncoder().encode(w),forKey:"weather")
                    let clock=DateFormatter(); clock.timeStyle = .short
                    self.state.weatherStatus="Live • \(w.storm ? "Thunderstorm" : w.wet ? "Rain" : w.fog ? "Mist" : w.cloud>0.65 ? "Cloudy" : "Fair") • \(clock.string(from:Date()))"
                } else { self.state.weatherStatus="Offline • using last available conditions" }
                self.rebuildMenu()
            }
        }
        weatherRequest?.resume()
    }
    func add(_ title:String,_ action:Selector?,_ menu:NSMenu,tag:Int=0,checked:Bool=false) {
        let m=NSMenuItem(title:title,action:action,keyEquivalent:""); m.target=self; m.tag=tag; m.state=checked ? .on : .off; menu.addItem(m)
    }
    func rebuildMenu() {
        let m=NSMenu(); add("stillworld.v1.8.3 lite",nil,m)
        m.addItem(.separator()); add(state.weatherStatus,nil,m); m.addItem(.separator())
        add(state.paused ? "Resume animation" : "Pause animation",#selector(togglePause),m)
        add("Refresh local weather",#selector(refresh),m)
        add("Set weather location…",#selector(configureLocation),m)
        add("Disable live weather",#selector(disableLocation),m)
        let weather=NSMenu(); for (i,label) in ["Live weather","Clear skies","Monsoon","Mist"].enumerated() { add(label,#selector(setWeather(_:)),weather,tag:i,checked:i==0 ? state.override==nil : state.override == ([Weather.clear,.monsoon,.mist][i-1])) }
        let wi=NSMenuItem(title:"Weather preview",action:nil,keyEquivalent:""); wi.submenu=weather; m.addItem(wi)
        let events=NSMenu(); for (i,mode) in EventMode.allCases.enumerated() { add(mode.rawValue.capitalized,#selector(setEvent(_:)),events,tag:i,checked:state.mode==mode) }
        let ei=NSMenuItem(title:"Fictional terrain events",action:nil,keyEquivalent:""); ei.submenu=events; m.addItem(ei)
        let scenes=NSMenu(); for (i,mode) in SceneMode.allCases.enumerated() { add(mode.label,#selector(setScene(_:)),scenes,tag:i,checked:state.sceneMode==mode) }
        let si=NSMenuItem(title:"Scene",action:nil,keyEquivalent:""); si.submenu=scenes; m.addItem(si)
        let themes=NSMenu(); for (i,label) in ["Graphite / milk & ink","Paper / Claude FM inspired","Midnight"].enumerated() { add(label,#selector(setTheme(_:)),themes,tag:i,checked:state.theme==i) }
        let ti=NSMenuItem(title:"Appearance",action:nil,keyEquivalent:""); ti.submenu=themes; m.addItem(ti)
        let rate=NSMenu(); for i in [8,15,24] { add("\(i) FPS",#selector(setRate(_:)),rate,tag:i,checked:Int(state.fps)==i) }
        let ri=NSMenuItem(title:"Frame rate",action:nil,keyEquivalent:""); ri.submenu=rate; m.addItem(ri)
        let music=NSMenu()
        add("Spotify: \(spotify.status)",nil,music)
        add("Connect / reconnect Spotify…",#selector(connectSpotify),music)
        add("Disconnect Spotify",#selector(disconnectSpotify),music)
        add("Show music overlay",#selector(toggleMusic),music,checked:state.musicEnabled)
        let backdrop = NSMenu()
        for style in MusicBackdrop.allCases {
            add(style.label,#selector(setMusicBackdrop(_:)),backdrop,tag:style.rawValue,checked:state.musicBackdrop==style)
        }
        let bi = NSMenuItem(title:"Music background",action:nil,keyEquivalent:""); bi.submenu=backdrop; music.addItem(bi)
        add("Preview sample animation",#selector(previewMusic),music,checked:demoMusic)
        if let track=spotify.track {
            music.addItem(.separator()); add(track.title,nil,music); add(track.artist,nil,music)
            if track.url != nil { add("Open track on Spotify",#selector(openTrack),music) }
        }
        let mi=NSMenuItem(title:"Spotify now playing",action:nil,keyEquivalent:""); mi.submenu=music; m.addItem(mi)
        m.addItem(.separator()); add("Quit Stillworld",#selector(quit),m); item.menu=m
    }
    func redraw() { for w in windows { w.contentView?.needsDisplay=true }; rebuildMenu() }
    @objc func togglePause() { state.paused.toggle(); redraw() }
    @objc func refresh() { fetchWeather() }
    private func changeLocation(_ location: WeatherLocation?) {
        weatherGeneration += 1; weatherRequest?.cancel(); weatherRequest=nil; fetching=false
        state.location=location
        state.defaults.removeObject(forKey:"weather")
        state.defaults.removeObject(forKey:"weatherLocation")
        if let location=location, let data=try? JSONEncoder().encode(location) { state.defaults.set(data,forKey:"weatherLocation") }
        state.target=Weather(); state.current=state.override ?? state.target
        state.weatherStatus=location == nil ? "Offline • live weather disabled" : "Fetching weather…"
        redraw(); fetchWeather()
    }
    @objc func disableLocation() { changeLocation(nil) }
    @objc func configureLocation() {
        DispatchQueue.main.async { [weak self] in
            guard let self=self else { return }
            let alert=NSAlert(); alert.messageText="Weather location"
            alert.informativeText="Enter approximate city latitude and longitude, separated by a comma. Coordinates are rounded to 0.1 degrees, stored on this Mac and sent to Open-Meteo. No GPS is used."
            let input=NSTextField(frame:NSRect(x:0,y:0,width:320,height:25))
            input.placeholderString="Latitude, longitude"
            if let l=self.state.location { input.stringValue="\(l.latitude), \(l.longitude)" }
            alert.accessoryView=input; alert.addButton(withTitle:"Enable live weather"); alert.addButton(withTitle:"Cancel"); alert.addButton(withTitle:"Use clipboard")
            NSApp.activate(ignoringOtherApps:true); alert.window.initialFirstResponder=input
            let result=alert.runModal()
            guard result == .alertFirstButtonReturn || result == .alertThirdButtonReturn else { return }
            let raw=result == .alertThirdButtonReturn ? (NSPasteboard.general.string(forType:.string) ?? "") : input.stringValue
            let parts=raw.split(separator:",",omittingEmptySubsequences:false).map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
            guard parts.count==2, let lat=Double(parts[0]), let lon=Double(parts[1]), let location=WeatherLocation(latitude:lat,longitude:lon) else {
                let error=NSAlert(); error.messageText="Invalid coordinates"; error.informativeText="Latitude must be between -90 and 90, longitude between -180 and 180."; error.runModal(); return
            }
            self.changeLocation(location)
        }
    }
    @objc func setWeather(_ sender:NSMenuItem) { state.override=sender.tag==0 ? nil : [Weather.clear,.monsoon,.mist][sender.tag-1]; state.current=state.override ?? state.target; redraw() }
    @objc func setEvent(_ sender:NSMenuItem) { state.mode=EventMode.allCases[sender.tag]; redraw() }
    @objc func setScene(_ sender:NSMenuItem) {
        state.sceneMode=SceneMode.allCases[sender.tag]; state.sceneTime=0
        state.defaults.set(state.sceneMode.rawValue,forKey:"sceneMode"); redraw()
    }
    @objc func setTheme(_ sender:NSMenuItem) { state.theme=sender.tag; state.defaults.set(sender.tag,forKey:"theme"); redraw() }
    @objc func setRate(_ sender:NSMenuItem) { state.fps=Double(sender.tag); startTimer(); rebuildMenu() }
    @objc func connectSpotify() {
        // Wait until the status menu has finished tracking before presenting a modal.
        DispatchQueue.main.async { [weak self] in
            guard let self=self else { return }
            self.demoMusic=false; self.state.music.update(nil); self.spotify.connect()
            if self.state.musicEnabled { self.state.music.update(self.spotify.track) }; self.redraw()
        }
    }
    @objc func disconnectSpotify() { demoMusic=false; spotify.disconnect(); state.music.update(nil); redraw() }
    @objc func setMusicBackdrop(_ sender:NSMenuItem) {
        state.musicBackdrop = MusicBackdrop.saved(sender.tag)
        state.defaults.set(state.musicBackdrop.rawValue,forKey:"musicBackdrop")
        redraw()
    }
    @objc func toggleMusic() {
        state.musicEnabled.toggle(); state.defaults.set(state.musicEnabled,forKey:"musicEnabled")
        if !state.musicEnabled { demoMusic=false }
        state.music.update(state.musicEnabled ? (demoMusic ? sample : spotify.track) : nil); redraw()
    }
    private var sample:PlayingItem { PlayingItem(title:"Somewhere, beyond the hills",artist:"Stillworld / demo",url:nil) }
    @objc func previewMusic() {
        demoMusic.toggle(); if demoMusic { state.musicEnabled=true; state.defaults.set(true,forKey:"musicEnabled") }
        state.music.update(demoMusic ? sample : (state.musicEnabled ? spotify.track : nil)); redraw()
    }
    @objc func openTrack() {
        guard let value=spotify.track?.url,let url=URL(string:value),url.scheme=="https",url.host=="open.spotify.com" else { return }
        NSWorkspace.shared.open(url)
    }
    @objc func quit() { NSApplication.shared.terminate(nil) }
}
@main struct Stillworld {
    static func main() {
        let app=NSApplication.shared; let delegate=Controller(); app.delegate=delegate
        app.setActivationPolicy(.accessory); app.run()
    }
}
