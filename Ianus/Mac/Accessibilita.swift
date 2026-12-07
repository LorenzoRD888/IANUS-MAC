import AppKit
import ApplicationServices
import Carbon

/// Lettura del campo in cui si sta scrivendo, in qualsiasi app (permesso Accessibilita').
enum AX {
    static let sistema: AXUIElement = {
        let s = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(s, 0.25)   // un'app bloccata non blocca Ianus
        return s
    }()
    static let ruoliTesto: Set<String> = ["AXTextArea", "AXTextField", "AXComboBox", "AXWebArea", "AXGroup", "AXSearchField"]
    static let browser: Set<String> = ["com.google.Chrome", "com.microsoft.edgemac", "com.apple.Safari", "company.thebrowser.Browser",
                                       "org.mozilla.firefox", "com.brave.Browser"]
    /// Quando si e' chiesto l'ultima volta a ogni app di mostrare il testo (si richiede ogni pochi secondi:
    /// Chrome ed Electron possono spegnere da soli l'accessibilita' dopo un po', e IANUS non vedeva piu' la chat).
    private static var abilitatiIl: [pid_t: Date] = [:]

    static func autorizzato(chiedi: Bool = false) -> Bool {
        let chiave = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([chiave: chiedi] as CFDictionary)
    }

    static func attributo(_ el: AXUIElement, _ nome: String) -> AnyObject? {
        var v: AnyObject?
        let err = AXUIElementCopyAttributeValue(el, nome as CFString, &v)
        return err == .success ? v : nil
    }

    /// Un valore e' davvero un elemento AX? (niente conversioni forzate: un'app strana non fa cadere Ianus)
    static func elemento(_ v: AnyObject?) -> AXUIElement? {
        guard let v = v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    static func valoreAX(_ v: AnyObject?) -> AXValue? {
        guard let v = v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        return (v as! AXValue)
    }

    static func stringa(_ el: AXUIElement, _ nome: String) -> String? {
        return attributo(el, nome) as? String
    }

    static var appInPrimoPiano: NSRunningApplication? { return NSWorkspace.shared.frontmostApplication }
    static var bundleAttivo: String { return appInPrimoPiano?.bundleIdentifier ?? "" }

    static func elementoApp() -> AXUIElement? {
        guard let pid = appInPrimoPiano?.processIdentifier else { return nil }
        let el = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(el, 0.3)
        return el
    }

    /// Chrome ed Electron (ChatGPT, Claude, Slack...) mostrano il testo solo se un lettore lo chiede.
    static func abilitaTestoWeb() {
        guard let app = appInPrimoPiano else { return }
        if let t = abilitatiIl[app.processIdentifier], Date().timeIntervalSince(t) < 5 { return }
        guard let el = elementoApp() else { return }
        AXUIElementSetAttributeValue(el, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let b = app.bundleIdentifier ?? ""
        // Pages, Keynote, Numbers mostrano il testo del documento solo a chi lo chiede come un lettore di schermo
        if browser.contains(b) || b.hasPrefix("com.apple.iWork.") {
            AXUIElementSetAttributeValue(el, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        }
        abilitatiIl[app.processIdentifier] = Date()
    }

    /// Il campo non si legge piu' (l'app ha spento l'accessibilita', la pagina e' cambiata): si dimentica cio' che
    /// si sapeva dell'app e si richiede tutto da capo, come appena aperto IANUS (prima bisognava riavviarlo).
    static func riprendi() {
        abilitatiIl.removeAll()
        insistito.removeAll()
        ultimoFocus = nil
        webDi = nil
        ultimaRicerca = .distantPast
    }

    /// Il campo attivo: prima lo chiedo all'app in primo piano, poi al sistema.
    static func elementoAttivo() -> AXUIElement? {
        var el: AXUIElement?
        if let app = elementoApp() { el = elemento(attributo(app, kAXFocusedUIElementAttribute as String)) }
        if el == nil { el = elemento(attributo(sistema, kAXFocusedUIElementAttribute as String)) }
        if el == nil { el = focusNascosto() }
        // ogni domanda al campo aspetta al massimo 0,3 s (di serie sarebbero 6 s: Pages bloccava Ianus)
        if let e = el { AXUIElementSetMessagingTimeout(e, 0.3) }
        return el
    }

    private static var insistito = Set<pid_t>()
    private static var ultimoFocus: (pid: pid_t, el: AXUIElement)?
    private static var ultimaRicerca = Date.distantPast

    /// Alcune app (la nuova app di ChatGPT/Codex) non dicono dov'e' il cursore: glielo chiedo come un lettore
    /// di schermo e, se serve, cerco nella finestra l'elemento che ha il cursore (al massimo una volta al secondo).
    private static func focusNascosto() -> AXUIElement? {
        guard let app = appInPrimoPiano, let ea = elementoApp() else { return nil }
        let pid = app.processIdentifier
        if !insistito.contains(pid) {
            insistito.insert(pid)
            AXUIElementSetAttributeValue(ea, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(ea, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            if let e = elemento(attributo(ea, kAXFocusedUIElementAttribute as String)) { return e }
        }
        if let u = ultimoFocus, u.pid == pid, (attributo(u.el, kAXFocusedAttribute as String) as? Bool) == true {
            return u.el
        }
        if Date().timeIntervalSince(ultimaRicerca) < 1 { return nil }
        ultimaRicerca = Date()
        guard let finestra = elemento(attributo(ea, kAXFocusedWindowAttribute as String)) else { return nil }
        AXUIElementSetMessagingTimeout(finestra, 0.3)
        var coda: [(AXUIElement, Int)] = [(finestra, 0)]
        var visti = 0
        while !coda.isEmpty && visti < 500 {
            let (e, livello) = coda.removeFirst()
            visti += 1
            if livello > 0, (attributo(e, kAXFocusedAttribute as String) as? Bool) == true {
                let ruolo = stringa(e, kAXRoleAttribute as String) ?? ""
                if ruoliTesto.contains(ruolo) || attributo(e, kAXSelectedTextRangeAttribute as String) != nil {
                    ultimoFocus = (pid, e)
                    return e
                }
            }
            if livello < 30, let figli = attributo(e, kAXChildrenAttribute as String) as? [AnyObject] {
                for f in figli.prefix(40) {
                    if let x = elemento(f) {
                        AXUIElementSetMessagingTimeout(x, 0.2)
                        coda.append((x, livello + 1))
                    }
                }
            }
        }
        return nil
    }

    /// Il Mac ha attivato l'"inserimento protetto": c'e' un campo password in primo piano (in qualsiasi app).
    static var inserimentoProtetto: Bool { return IsSecureEventInputEnabled() }

    static let indiziPassword = ["password", "passwd", "passcode", "parola chiave", "pin", "otp", "codice di verifica",
                                 "verification code", "one-time", "cvv", "cvc", "security code", "codice di sicurezza"]

    /// Un campo e' (o sembra) una password: non va letto, nemmeno per controllare.
    static func campoPassword(_ el: AXUIElement) -> Bool {
        if inserimentoProtetto { return true }
        if stringa(el, kAXSubroleAttribute as String) == "AXSecureTextField" { return true }
        if (stringa(el, kAXRoleDescriptionAttribute as String) ?? "").lowercased().contains("secure") { return true }
        let etichette = [kAXPlaceholderValueAttribute as String, kAXTitleAttribute as String, kAXDescriptionAttribute as String,
                         "AXIdentifier", "AXDOMIdentifier"]
        let t = etichette.compactMap { stringa(el, $0) }.joined(separator: " ").lowercased()
        return indiziPassword.contains { t.contains($0) }
    }

    /// (elemento, testo) del campo in cui si sta scrivendo. Mai i campi password.
    static func campoAttivo() -> (AXUIElement, String)? {
        if inserimentoProtetto { return nil }   // prima ancora di guardare il campo
        guard var el = elementoAttivo() else { return nil }
        if campoPassword(el) { return nil }
        // Pages: il cursore risulta nella zona di scorrimento; la casella di testo e' li' dentro
        if stringa(el, kAXRoleAttribute as String) == "AXScrollArea", let dentro = casellaDentro(el) {
            el = dentro
            if campoPassword(el) { return nil }
        }
        let ruolo = stringa(el, kAXRoleAttribute as String) ?? ""
        if !ruoliTesto.contains(ruolo) && attributo(el, kAXSelectedTextRangeAttribute as String) == nil { return nil }
        if let t = stringa(el, kAXValueAttribute as String) { return (el, t) }
        if let a = attributo(el, kAXValueAttribute as String) as? NSAttributedString { return (el, a.string) }   // Pages, TextEdit
        if let t = testoPerIntervallo(el) { return (el, t) }
        return nil
    }

    /// Cerca, pochi livelli sotto, l'elemento che contiene il cursore di testo (prima quello col cursore, poi la prima casella).
    static func casellaDentro(_ el: AXUIElement) -> AXUIElement? {
        var coda: [(AXUIElement, Int)] = [(el, 0)]
        var prima: AXUIElement?
        var visti = 0
        while !coda.isEmpty && visti < 60 {
            let (e, livello) = coda.removeFirst()
            visti += 1
            if livello > 0 {
                let ruolo = stringa(e, kAXRoleAttribute as String) ?? ""
                let haCursore = attributo(e, kAXSelectedTextRangeAttribute as String) != nil
                if haCursore && (attributo(e, "AXNumberOfCharacters") as? Int ?? 0) > 0 { return e }
                if prima == nil && (ruolo == "AXTextArea" || ruolo == "AXLayoutArea" || haCursore) { prima = e }
            }
            if livello < 4, let figli = attributo(e, kAXChildrenAttribute as String) as? [AnyObject] {
                for f in figli.prefix(20) {
                    if let x = elemento(f) {
                        AXUIElementSetMessagingTimeout(x, 0.3)
                        coda.append((x, livello + 1))
                    }
                }
            }
        }
        return prima
    }

    /// La parte della casella che si vede davvero: la cornice del campo tagliata da quelle dei contenitori
    /// (nei siti il campo e' piu' lungo della finestra che lo fa scorrere).
    static func parteVisibile(_ el: AXUIElement) -> CGRect? {
        guard var r = cornice(el) else { return nil }
        var cur = el
        for _ in 0..<8 {
            guard let padre = elemento(attributo(cur, kAXParentAttribute as String)) else { break }
            let ruolo = stringa(padre, kAXRoleAttribute as String) ?? ""
            if ruolo == "AXApplication" { break }
            if let c = cornice(padre), c.width > 20, c.height > 10 {
                let i = r.intersection(c)
                if !i.isNull && i.width > 10 && i.height > 10 { r = i }
            }
            if ruolo == "AXWindow" { break }
            cur = padre
        }
        return r
    }

    /// Il campo sta in una pagina web (browser o app Electron come ChatGPT e Claude)?
    private static var webDi: (AXUIElement, Bool)?
    static func inPaginaWeb(_ el: AXUIElement) -> Bool {
        if let w = webDi, CFEqual(w.0, el) { return w.1 }
        let v = cercaWeb(el)
        webDi = (el, v)
        return v
    }
    private static func cercaWeb(_ el: AXUIElement) -> Bool {
        var cur = el
        for _ in 0..<40 {
            if stringa(cur, kAXRoleAttribute as String) == "AXWebArea" { return true }
            guard let padre = elemento(attributo(cur, kAXParentAttribute as String)) else { return false }
            cur = padre
        }
        return false
    }

    /// In quel punto dello schermo si vede davvero il campo (o un suo pezzo di testo)?
    /// false = li' c'e' altro (il testo e' scorso fuori dalla casella); nil = l'app non sa rispondere.
    static func sivedeCampo(_ el: AXUIElement, in p: CGPoint, app: AXUIElement) -> Bool? {
        var trovato: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(p.x), Float(p.y), &trovato) == .success,
              var cur = trovato else { return nil }
        for _ in 0..<12 {
            if CFEqual(cur, el) { return true }
            if stringa(cur, kAXRoleAttribute as String) == "AXWebArea" { return false }
            guard let padre = elemento(attributo(cur, kAXParentAttribute as String)) else { return false }
            cur = padre
        }
        return false
    }

    static func testoPerIntervallo(_ el: AXUIElement) -> String? {
        guard let n = attributo(el, "AXNumberOfCharacters") as? Int else { return nil }
        if n == 0 { return "" }
        if n > 50_000 { return nil }
        var r = CFRange(location: 0, length: n)
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        var v: AnyObject?
        let err = AXUIElementCopyParameterizedAttributeValue(el, "AXStringForRange" as CFString, rv, &v)
        return err == .success ? v as? String : nil
    }

    /// Dove sta il cursore di testo nel campo (coordinate dello schermo, origine in alto a sinistra) e, se l'app
    /// lo dice, la grandezza del carattere che si sta scrivendo. Le pagine web non rispondono tutte allo stesso
    /// modo: si provano piu' strade, dalla piu' precisa.
    static func cursore(_ el: AXUIElement) -> (rett: CGRect, corpo: CGFloat?)? {
        var dove = -1
        if let v = valoreAX(attributo(el, kAXSelectedTextRangeAttribute as String)) {
            var r = CFRange(location: 0, length: 0)
            if AXValueGetValue(v, .cfRange, &r) { dove = r.location + r.length }
        }
        let corpo = dove > 0 ? grandezzaCarattere(el, dove - 1) : nil
        // 1) Chrome, Safari, ChatGPT, Claude: il cursore come "text marker" della pagina
        if let m = attributo(el, "AXSelectedTextMarkerRange"),
           let r = limiti(el, "AXBoundsForTextMarkerRange", m), r.height >= 6, r.origin != .zero {
            return (CGRect(x: r.maxX, y: r.minY, width: 0, height: r.height), corpo)
        }
        if dove >= 0 {
            // 2) intervallo vuoto proprio al cursore
            if let r = limiti(el, dove, 0), r.height >= 6, r.origin != .zero {
                return (CGRect(x: r.minX, y: r.minY, width: 0, height: r.height), corpo)
            }
            // 3) il carattere prima del cursore: si parte dal suo bordo destro
            if dove > 0, let r = limiti(el, dove - 1, 1), r.height >= 6, r.origin != .zero {
                return (CGRect(x: r.maxX, y: r.minY, width: 0, height: r.height), corpo)
            }
        }
        // 4) l'ultimo carattere del testo (mentre scrivi il cursore e' quasi sempre in fondo)
        if let n = attributo(el, "AXNumberOfCharacters") as? Int, n > 0,
           let r = limiti(el, n - 1, 1), r.height >= 6, r.origin != .zero {
            return (CGRect(x: r.maxX, y: r.minY, width: 0, height: r.height), corpo ?? grandezzaCarattere(el, n - 1))
        }
        return nil
    }

    private static func limiti(_ el: AXUIElement, _ nome: String, _ parametro: AnyObject) -> CGRect? {
        var v: AnyObject?
        guard AXUIElementCopyParameterizedAttributeValue(el, nome as CFString, parametro, &v) == .success,
              let vr = valoreAX(v) else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(vr, .cgRect, &r) else { return nil }
        return r
    }

    private static func limiti(_ el: AXUIElement, _ a: Int, _ n: Int) -> CGRect? {
        var r = CFRange(location: a, length: n)
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        return limiti(el, "AXBoundsForRange", rv)
    }

    /// Grandezza (in punti) del carattere in posizione a, se l'app la comunica.
    static func grandezzaCarattere(_ el: AXUIElement, _ a: Int) -> CGFloat? {
        var r = CFRange(location: a, length: 1)
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        var v: AnyObject?
        guard AXUIElementCopyParameterizedAttributeValue(el, "AXAttributedStringForRange" as CFString, rv, &v) == .success,
              let s = v as? NSAttributedString, s.length > 0 else { return nil }
        let att = s.attributes(at: 0, effectiveRange: nil)
        if let f = att[NSAttributedString.Key("AXFont")] as? [String: Any], let n = f["AXFontSize"] as? NSNumber {
            return CGFloat(n.doubleValue)
        }
        if let f = att[.font] as? NSFont { return f.pointSize }
        return nil
    }

    /// Cornice del campo sullo schermo (origine in alto a sinistra dello schermo principale).
    static func cornice(_ el: AXUIElement) -> CGRect? {
        guard let p = attributo(el, kAXPositionAttribute as String), let s = attributo(el, kAXSizeAttribute as String) else { return nil }
        var punto = CGPoint.zero, misura = CGSize.zero
        guard let vp = valoreAX(p), let vs = valoreAX(s),
              AXValueGetValue(vp, .cgPoint, &punto), AXValueGetValue(vs, .cgSize, &misura) else { return nil }
        return CGRect(origin: punto, size: misura)
    }

    /// Riquadro sullo schermo dei caratteri [a, a+n) (posizioni UTF-16).
    static func riquadro(_ el: AXUIElement, _ a: Int, _ n: Int) -> CGRect? {
        var r = CFRange(location: a, length: n)
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        var v: AnyObject?
        guard AXUIElementCopyParameterizedAttributeValue(el, "AXBoundsForRange" as CFString, rv, &v) == .success,
              let valore = v else { return nil }
        var rett = CGRect.zero
        guard let vr = valoreAX(valore), AXValueGetValue(vr, .cgRect, &rett), rett.width >= 1, rett.height >= 1 else { return nil }
        return rett
    }

    /// Dominio della pagina web del campo attivo (risale fino all'AXWebArea).
    static func dominioPagina() -> String {
        var el = elementoAttivo()
        for _ in 0..<40 {
            guard let e = el else { return "" }
            if stringa(e, kAXRoleAttribute as String) == "AXWebArea" {
                if let u = attributo(e, "AXURL") as? URL { return (u.host ?? "").lowercased() }
                if let s = attributo(e, "AXURL") as? String { return (URL(string: s)?.host ?? "").lowercased() }
                return ""
            }
            el = elemento(attributo(e, kAXParentAttribute as String))
        }
        return ""
    }

    /// Il punto dello schermo e' sopra un pulsante di invio (freccia di ChatGPT, Claude...)?
    static let paroleInvio = ["send", "invia", "submit", "envoyer", "senden", "enviar", "manda"]

    static func pulsanteInvio(in p: CGPoint) -> Bool {
        var trovato: AXUIElement?
        guard AXUIElementCopyElementAtPosition(sistema, Float(p.x), Float(p.y), &trovato) == .success,
              var e = trovato else { return false }
        for _ in 0..<4 {
            if stringa(e, kAXRoleAttribute as String) == "AXButton" {
                let nomi = [kAXTitleAttribute as String, kAXDescriptionAttribute as String, kAXHelpAttribute as String,
                            "AXIdentifier", "AXDOMIdentifier"]
                let testo = nomi.compactMap { stringa(e, $0) }.joined(separator: " ").lowercased()
                return paroleInvio.contains { testo.contains($0) }
            }
            guard let padre = elemento(attributo(e, kAXParentAttribute as String)) else { break }
            e = padre
        }
        return false
    }

    /// Prova a sostituire tutto il testo del campo; vero se ci e' riuscito davvero.
    static func scriviValore(_ el: AXUIElement, _ testo: String) -> Bool {
        guard AXUIElementSetAttributeValue(el, kAXValueAttribute as CFString, testo as CFString) == .success else { return false }
        return stringa(el, kAXValueAttribute as String) == testo
    }
}

/// Permesso Accessibilita' senza fatica: Ianus esce da Xcode, pulisce le sue vecchie voci e chiede da capo.
enum Permesso {
    private static var giaPulito = false

    /// Avviato da Xcode (dalla cartella DerivedData)?
    static var dentroXcode: Bool {
        let p = Bundle.main.bundlePath
        return p.contains("/DerivedData/") || p.contains("/Build/Products/")
    }

    /// Lanciato con ▶︎ in Xcode: si copia in ~/Applicazioni, si riapre da li' come app normale e chiude
    /// questa copia. Cosi' il Mac collega il permesso a Ianus (non a Xcode) e sempre allo stesso posto.
    /// Restituisce true se ha avviato la copia e questa istanza deve chiudersi.
    static func spostaFuoriDaXcode() -> Bool {
        guard dentroXcode, ProcessInfo.processInfo.environment["IANUS_RESTA_IN_XCODE"] == nil else { return false }
        let fm = FileManager.default
        let cartella = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        let dest = cartella.appendingPathComponent("Ianus.app")
        do {
            try fm.createDirectory(at: cartella, withIntermediateDirectories: true)
            // chiude eventuali copie gia' aperte da ~/Applicazioni
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
                where app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                app.terminate()
            }
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: Bundle.main.bundleURL, to: dest)
        } catch {
            NSLog("Ianus: non riesco a copiarmi in Applicazioni: %@", String(describing: error))
            return false
        }
        let conf = NSWorkspace.OpenConfiguration()
        conf.createsNewApplicationInstance = true
        conf.activates = true
        NSWorkspace.shared.openApplication(at: dest, configuration: conf) { _, errore in
            if let e = errore { NSLog("Ianus: avvio della copia non riuscito: %@", String(describing: e)) }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
        return true
    }

    /// Se manca il permesso: cancella le vecchie voci di Ianus (firme di versioni precedenti, che il Mac
    /// mostra accese ma non valgono piu') e fa comparire la richiesta del Mac.
    static func chiedi() {
        if AX.autorizzato() { return }
        if !giaPulito, let id = Bundle.main.bundleIdentifier {
            giaPulito = true
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "Accessibility", id]
            try? p.run()
            p.waitUntilExit()
        }
        _ = AX.autorizzato(chiedi: true)
    }
}
