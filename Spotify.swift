import AppKit
import Foundation
import CryptoKit
import Security
import Network

// Accessory apps may not have an Edit menu to dispatch Command-V.
private final class ClipboardTextField: NSTextField {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "v" {
            if let editor = currentEditor() { editor.paste(nil); return true }
            if let value = NSPasteboard.general.string(forType: .string) { stringValue = value; return true }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class SpotifyClient {
    static let redirect = "http://127.0.0.1:43821/callback"
    private let defaults = UserDefaults.standard
    private let keychainService = "local.stillworld.wallpaper.spotify"
    private var access: String? = nil, refresh: String? = nil
    private var expires = Date.distantPast, nextPoll = Date.distantPast
    private var busy = false, suspended = false
    private var epoch = 0
    private var listener: NWListener?
    private var authorizationID: UUID?
    private var timer: Timer?
    private let session = URLSession(configuration:.ephemeral)
    private var authRetries = 0
    private var failures = 0
    private var lastGood = Date.distantPast
    var changed: ((PlayingItem?,String)->Void)?
    private(set) var status = "Not connected"
    private(set) var track: PlayingItem?
    private var clientID: String { defaults.string(forKey:"spotifyClientID") ?? "" }
    private var query: [String:Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:keychainService,kSecAttrAccount as String:clientID] }
    struct Token: Decodable { let access_token: String; let refresh_token: String?; let expires_in: Int }
    func start() {
        if !clientID.isEmpty {
            var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            if SecItemCopyMatching(q as CFDictionary,&result) == errSecSuccess, let data = result as? Data { refresh = String(data:data,encoding:.utf8) }
        }
        if refresh != nil { publish(nil,"Connecting…") }
        timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in self?.poll() }
        poll()
    }
    private func publish(_ item:PlayingItem?,_ status:String) {
        guard item != track || status != self.status else { return }
        track = item; self.status = status; changed?(item,status)
    }
    private func store(_ token:String) -> Bool {
        let attributes = [kSecValueData as String:Data(token.utf8)]
        let result = SecItemUpdate(query as CFDictionary,attributes as CFDictionary)
        if result == errSecSuccess { return true }
        guard result == errSecItemNotFound else { return false }
        var q = query; q[kSecValueData as String] = Data(token.utf8)
        return SecItemAdd(q as CFDictionary,nil) == errSecSuccess
    }
    func disconnect() {
        epoch += 1; busy = false; listener?.cancel(); listener=nil; authorizationID=nil
        if !clientID.isEmpty { SecItemDelete(query as CFDictionary) }
        access=nil; refresh=nil; expires = .distantPast; nextPoll = .distantPast; failures=0; authRetries=0; lastGood = .distantPast
        publish(nil,"Not connected")
    }
    func sleep(_ value:Bool) { suspended=value; if !value { poll() } }
    func connect() {
        let alert = NSAlert(); alert.messageText = "Connect your Spotify account"
        alert.informativeText = "Create a Personal Web API app in the Spotify Developer Dashboard. Register this redirect URL:\n\(Self.redirect)\n\nPaste the Client ID below. No Client Secret or Spotify password is required here."
        let input = ClipboardTextField(frame:NSRect(x:0,y:0,width:360,height:25)); input.stringValue=clientID; input.placeholderString="Client ID"
        alert.accessoryView=input; alert.addButton(withTitle:"Connect"); alert.addButton(withTitle:"Cancel"); alert.addButton(withTitle:"Open Dashboard"); alert.addButton(withTitle:"Paste Client ID & Connect")
        NSApp.activate(ignoringOtherApps:true)
        alert.window.initialFirstResponder = input
        alert.window.makeKeyAndOrderFront(nil)
        alert.window.makeFirstResponder(input)
        let action = alert.runModal()
        if action == .alertThirdButtonReturn { NSWorkspace.shared.open(URL(string:"https://developer.spotify.com/dashboard")!); return }
        let fromClipboard = action.rawValue == NSApplication.ModalResponse.alertThirdButtonReturn.rawValue + 1
        guard action == .alertFirstButtonReturn || fromClipboard else { return }
        let raw = fromClipboard ? (NSPasteboard.general.string(forType:.string) ?? "") : input.stringValue
        let id = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard id.count == 32, id.allSatisfy({$0.isASCII && $0.isHexDigit}) else {
            let error = NSAlert(); error.messageText = "Invalid Spotify Client ID"
            error.informativeText = "Copy the 32-character Client ID from your Spotify developer app settings, not the Client Secret or dashboard URL. Then try connecting again."
            error.runModal(); return
        }
        disconnect(); defaults.set(id,forKey:"spotifyClientID")
        authorize()
    }
    private func random() -> String {
        var bytes=[UInt8](repeating:0,count:32)
        let result=bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault,32,$0.baseAddress!) }
        if result != errSecSuccess { var rng=SystemRandomNumberGenerator(); bytes=(0..<32).map { _ in UInt8.random(in:0...255,using:&rng) } }
        return base64(Data(bytes))
    }
    private func base64(_ bytes:Data)->String { bytes.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"") }
    private func authorize() {
        let verifier=random(), state=random(), attempt=UUID(), generation=epoch
        let challenge=base64(Data(SHA256.hash(data:Data(verifier.utf8))))
        var url=URLComponents(string:"https://accounts.spotify.com/authorize")!
        url.queryItems=["client_id":clientID,"response_type":"code","redirect_uri":Self.redirect,"scope":"user-read-currently-playing","code_challenge_method":"S256","code_challenge":challenge,"state":state].map { URLQueryItem(name:$0.key,value:$0.value) }
        let p=NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:43821)
        do {
            let server=try NWListener(using:p); listener=server; authorizationID=attempt
            server.stateUpdateHandler = { [weak self] state in
                guard let self=self, self.authorizationID==attempt else { return }
                switch state {
                case .ready: self.publish(nil,"Waiting for browser authorization…"); if let u=url.url { NSWorkspace.shared.open(u) }
                case .failed: self.authorizationID=nil; self.listener?.cancel(); self.listener=nil; self.publish(nil,"Login port unavailable — retry Connect")
                default: break
                }
            }
            server.newConnectionHandler = { [weak self] connection in
                guard let self=self,self.authorizationID==attempt else { connection.cancel(); return }
                connection.start(queue:.main)
                self.receive(connection,buffer:Data(),state:state,verifier:verifier,attempt:attempt,generation:generation)
                DispatchQueue.main.asyncAfter(deadline:.now()+10) { connection.cancel() }
            }
            server.start(queue:.main)
            DispatchQueue.main.asyncAfter(deadline:.now()+180) { [weak self] in
                guard let self=self,self.authorizationID==attempt else { return }
                self.authorizationID=nil; self.listener?.cancel(); self.listener=nil; self.publish(nil,"Authorization timed out — reconnect")
            }
        } catch { publish(nil,"Could not start local login — retry Connect") }
    }
    private func receive(_ c:NWConnection,buffer:Data,state:String,verifier:String,attempt:UUID,generation:Int) {
        c.receive(minimumIncompleteLength:1,maximumLength:8192) { [weak self] data,_,complete,error in
            guard let self=self,self.authorizationID==attempt else { c.cancel(); return }
            var full=buffer; if let data=data { full.append(data) }
            guard full.count<=16384,error==nil else { c.cancel(); return }
            guard let text=String(data:full,encoding:.utf8),text.contains("\r\n\r\n") else {
                if complete { c.cancel() } else { self.receive(c,buffer:full,state:state,verifier:verifier,attempt:attempt,generation:generation) }; return
            }
            let parts=text.components(separatedBy:"\r\n").first?.split(separator:" ") ?? []
            let code = parts.count==3 && parts[0]=="GET" ? callbackCode(String(parts[1]),expectedState:state) : nil
            let body = code != nil ? "Authorization received. Return to Stillworld and check the menu bar for connection status." : "No valid authorization received. You may return to Stillworld and retry."
            let response="HTTP/1.1 \(code != nil ? "200 OK" : "400 Bad Request")\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            c.send(content:Data(response.utf8),completion:.contentProcessed { _ in c.cancel() })
            guard let code=code else { return }
            self.authorizationID=nil; self.listener?.cancel(); self.listener=nil; self.busy=true
            self.exchange(["grant_type":"authorization_code","code":code,"redirect_uri":Self.redirect,"client_id":self.clientID,"code_verifier":verifier],generation:generation)
        }
    }
    private func retry(_ response:HTTPURLResponse?, data:Data?, message:String) {
        failures=min(8,failures+1)
        let seconds=Double(response?.value(forHTTPHeaderField:"Retry-After") ?? "") ?? min(300,5*pow(2,Double(failures)))
        nextPoll=Date().addingTimeInterval(max(5,seconds))
        if response?.statusCode == 429,let data=data, String(data:data,encoding:.utf8)?.contains("QUOTA_EXCEEDED")==true { nextPoll = .distantFuture; publish(nil,"Spotify quota exceeded — reconnect later"); return }
        publish(Date().timeIntervalSince(lastGood)<20 ? track : nil,message)
    }
    private func exchange(_ values:[String:String],generation:Int) {
        var r=URLRequest(url:URL(string:"https://accounts.spotify.com/api/token")!); r.httpMethod="POST"; r.timeoutInterval=12
        r.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type"); r.httpBody=formEncode(values)
        session.dataTask(with:r) { [weak self] data,response,error in
            DispatchQueue.main.async {
                guard let self=self,self.epoch==generation else { return }; self.busy=false
                let http=response as? HTTPURLResponse
                if error==nil,http?.statusCode==200,let data=data,let token=try? JSONDecoder().decode(Token.self,from:data) {
                    self.access=token.access_token; self.expires=Date().addingTimeInterval(Double(max(0,token.expires_in-60)))
                    var stored=true
                    if let value=token.refresh_token { self.refresh=value; stored=self.store(value) }
                    self.failures=0; self.nextPoll = .distantPast; self.publish(self.track,stored ? "Connected" : "Connected for this session — Keychain unavailable"); self.poll()
                } else if http?.statusCode==400 || http?.statusCode==401 {
                    self.disconnect(); self.publish(nil,"Authorization expired or rejected — reconnect")
                } else if self.refresh == nil { self.publish(nil,"Spotify authorization failed — reconnect") }
                else { self.retry(http,data:data,message:"Spotify connection unavailable — retrying") }
            }
        }.resume()
    }
    func poll() {
        guard !suspended else { return }
        if Date().timeIntervalSince(lastGood)>25, track != nil { publish(nil,status) }
        guard !busy, Date()>=nextPoll, authorizationID==nil else { return }
        guard refresh != nil || access != nil else { return }
        if access==nil || Date()>=expires {
            guard let refresh=refresh else { disconnect(); publish(nil,"Session expired — reconnect"); return }
            busy=true; exchange(["grant_type":"refresh_token","refresh_token":refresh,"client_id":clientID],generation:epoch); return
        }
        guard let access=access else { return }
        busy=true; let generation=epoch
        var r=URLRequest(url:URL(string:"https://api.spotify.com/v1/me/player/currently-playing?additional_types=track,episode")!); r.timeoutInterval=12; r.cachePolicy = .reloadIgnoringLocalCacheData
        r.setValue("Bearer \(access)",forHTTPHeaderField:"Authorization")
        session.dataTask(with:r) { [weak self] data,response,error in
            DispatchQueue.main.async {
                guard let self=self,self.epoch==generation else { return }; self.busy=false
                let http=response as? HTTPURLResponse
                if error==nil,http?.statusCode==204 { self.failures=0; self.authRetries=0; self.lastGood=Date(); self.nextPoll=Date().addingTimeInterval(5); self.publish(nil,"Connected • idle") }
                else if error==nil,http?.statusCode==200,let data=data,let playback=try? JSONDecoder().decode(PlaybackResponse.self,from:data) {
                    self.failures=0; self.authRetries=0; self.lastGood=Date(); self.nextPoll=Date().addingTimeInterval(5); let song=playback.playing; self.publish(song,song==nil ? "Connected • idle" : "Connected • playing")
                } else if http?.statusCode==401 {
                    if self.authRetries >= 1 { self.disconnect(); self.publish(nil,"Spotify session rejected — reconnect") }
                    else { self.authRetries += 1; self.access=nil; self.nextPoll=Date().addingTimeInterval(2) }
                }
                else if http?.statusCode==403 { self.nextPoll = .distantFuture; self.publish(nil,"Access denied — check Premium, scope and app access, then reconnect") }
                else { self.retry(http,data:data,message:"Spotify temporarily unavailable — retrying") }
            }
        }.resume()
    }
}
