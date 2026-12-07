import AppKit

/// Riquadri colorati sopra le parole sensibili, in qualsiasi app (stile Grammarly).
/// Una finestra trasparente grande come tutti gli schermi, sopra le altre, che lascia passare i clic.
final class Evidenziatore {
    struct Riquadro: Equatable {
        var rett: CGRect      // coordinate dello schermo, origine in alto a sinistra
        var categoria: String
        var bordo = false     // true: cornice attorno a tutto il campo (l'app non dice dove sono le parole)
        var etichetta = ""
    }

    static func colore(_ cat: String) -> NSColor {
        switch cat {
        case "CLIENTE", "FORNITORE", "AZIENDA", "PERSONA", "CONTATTO", "FINANZA", "IDENTITA", "SALUTE",
             "IBAN", "CARTA", "CONTO", "BIC", "CODICE_FISCALE", "PARTITA_IVA", "DOCUMENTO", "TELEFONO": return NSColor(calibratedRed: 0.90, green: 0.20, blue: 0.20, alpha: 1)
        case "MATERIA_PRIMA", "SIGLA", "CAS", "FORMULA": return NSColor(calibratedRed: 0.95, green: 0.50, blue: 0.05, alpha: 1)
        case "QTA", "PROPRIETA", "PROCESSO", "PREZZO": return NSColor(calibratedRed: 0.15, green: 0.45, blue: 0.90, alpha: 1)
        case "SOSPETTO", "AI": return NSColor(calibratedRed: 0.95, green: 0.78, blue: 0.0, alpha: 1)
        default: return NSColor(calibratedRed: 0.55, green: 0.25, blue: 0.85, alpha: 1)
        }
    }

    private final class Vista: NSView {
        var elenco: [Riquadro] = []
        override var isFlipped: Bool { return true }
        override func draw(_ dirtyRect: NSRect) {
            for r in elenco where r.bordo {
                let c = Evidenziatore.colore(r.categoria)
                c.withAlphaComponent(0.9).setStroke()
                let p = NSBezierPath(roundedRect: r.rett.insetBy(dx: -3, dy: -3), xRadius: 8, yRadius: 8)
                p.lineWidth = 3
                p.stroke()
                if !r.etichetta.isEmpty {
                    let att: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 12), .foregroundColor: NSColor.white]
                    let t = NSAttributedString(string: " " + r.etichetta + " ", attributes: att)
                    let dim = t.size()
                    let box = NSRect(x: r.rett.maxX - dim.width - 6, y: r.rett.minY - dim.height - 8, width: dim.width + 4, height: dim.height + 4)
                    c.setFill()
                    NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
                    t.draw(at: NSPoint(x: box.minX + 2, y: box.minY + 2))
                }
            }
            for r in elenco where !r.bordo {
                let c = Evidenziatore.colore(r.categoria)
                c.withAlphaComponent(0.22).setFill()
                NSBezierPath(roundedRect: r.rett.insetBy(dx: -1, dy: 0), xRadius: 3, yRadius: 3).fill()
                c.withAlphaComponent(0.95).setFill()
                NSRect(x: r.rett.minX, y: r.rett.maxY - 2, width: r.rett.width, height: 2).fill()
            }
        }
    }

    private let finestra: NSPanel
    private let vista = Vista()
    private var origine = CGRect.zero
    private var altezzaPrincipale: CGFloat = 0
    private var ultimo: [Riquadro] = []

    init() {
        finestra = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        finestra.isOpaque = false
        finestra.backgroundColor = .clear
        finestra.hasShadow = false
        finestra.ignoresMouseEvents = true
        finestra.level = .statusBar
        finestra.hidesOnDeactivate = false
        finestra.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        finestra.contentView = vista
        adatta()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.adatta() }
    }

    /// La finestra copre tutti gli schermi.
    private func adatta() {
        let schermi = NSScreen.screens
        guard let primo = schermi.first else { return }
        altezzaPrincipale = primo.frame.height
        origine = schermi.dropFirst().reduce(primo.frame) { $0.union($1.frame) }
        finestra.setFrame(origine, display: false)
        vista.frame = NSRect(origin: .zero, size: origine.size)
    }

    func mostra(_ elenco: [Riquadro]) {
        // da "alto a sinistra dello schermo principale" a coordinate della vista (capovolta)
        let dy = origine.minY + origine.height - altezzaPrincipale
        let locale = elenco.map { r -> Riquadro in
            var x = r
            x.rett = r.rett.offsetBy(dx: -origine.minX, dy: dy)
            return x
        }
        if locale.isEmpty { nascondi(); return }
        if locale != ultimo {
            vista.elenco = locale
            vista.needsDisplay = true
            ultimo = locale
        }
        if !finestra.isVisible { finestra.orderFrontRegardless() }
    }

    func nascondi() {
        if finestra.isVisible { finestra.orderOut(nil) }
        ultimo = []
    }

    /// L'ultima chiamata a riquadri ha saputo dove stanno le parole (anche se nessuna si vedeva)?
    static private(set) var posizioniNote = false
    // Nei siti la casella scorre dentro la pagina e la sua cornice non dice cosa si vede:
    // per ogni riquadro si chiede all'app che cosa c'e' davvero in quel punto (risposta tenuta per poco).
    private static var visti: [String: Bool] = [:]
    private static var vistiDel: AXUIElement?
    private static var vistiDa = Date()

    private static func siVede(_ el: AXUIElement, _ r: CGRect, app: AXUIElement?) -> Bool {
        guard let app = app else { return true }
        if vistiDel.map({ !CFEqual($0, el) }) ?? true || visti.count > 400 || Date().timeIntervalSince(vistiDa) > 1.5 {
            visti = [:]
            vistiDel = el
            vistiDa = Date()
        }
        let k = "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width))"
        if let v = visti[k] { return v }
        let v = AX.sivedeCampo(el, in: CGPoint(x: r.midX, y: r.midY), app: app) ?? true
        visti[k] = v
        if v { rispondeGiusto = el }
        return v
    }
    /// L'app ha gia' riconosciuto questo campo almeno una volta: allora le sue risposte sono affidabili.
    private static var rispondeGiusto: AXUIElement?

    /// Riquadri dei pezzi [(inizio, fine, categoria)] del campo, parola per parola (segue gli a capo).
    /// Solo le parole che si vedono nella casella: quelle scorse sopra o sotto non vengono disegnate.
    static func riquadri(_ el: AXUIElement, _ testo: String, _ pezzi: [(Int, Int, String)]) -> [Riquadro] {
        let u = Array(testo.utf16)
        let visibile = AX.parteVisibile(el)
        let app = AX.inPaginaWeb(el) ? AX.elementoApp() : nil
        posizioniNote = false
        let mappa = posizioni(el, testo)
        var out: [Riquadro] = []
        var nellaCornice: [Riquadro] = []
        for (inizio, fine, cat) in pezzi.prefix(80) {
            var i = inizio
            while i < fine && i < u.count {
                while i < fine && i < u.count && eSpazio(u[i]) { i += 1 }
                var j = i
                while j < fine && j < u.count && !eSpazio(u[j]) { j += 1 }
                if j > i {
                    // posizione della parola come la conta l'app (Chrome conta gli a capo a modo suo)
                    let a = mappa.map { $0[i] } ?? i
                    let b = mappa.map { $0[j - 1] + 1 } ?? j
                    if a >= 0, b > a, let r = AX.riquadro(el, a, b - a), r.height < 80 {
                        posizioniNote = true
                        // solo cio' che si vede davvero nella casella (non il testo scorso via sotto o sopra)
                        if let c = visibile {
                            let dentro = c.insetBy(dx: -3, dy: -3)
                            if dentro.contains(CGPoint(x: r.midX, y: r.midY)) && r.width <= c.width + 4 {
                                let q = Riquadro(rett: r.intersection(dentro), categoria: cat)
                                nellaCornice.append(q)
                                if siVede(el, r, app: app) { out.append(q) }
                            }
                        } else {
                            out.append(Riquadro(rett: r, categoria: cat))
                        }
                    }
                }
                i = j
            }
        }
        // se l'app non ha mai riconosciuto il campo, non ci si fida del controllo: vale la cornice
        if out.isEmpty && !nellaCornice.isEmpty && !(rispondeGiusto.map { CFEqual($0, el) } ?? false) { return nellaCornice }
        return out
    }

    // Allineamento tra il testo letto (AXValue) e le posizioni dell'app (AXStringForRange):
    // nei campi web gli a capo e i paragrafi vuoti contano diversamente e i riquadri finirebbero spostati.
    private static var ultimoTesto = ""
    private static var ultimaMappa: [Int]?

    /// mappa[posizione nel testo] = posizione per l'app (solo per i caratteri che non sono spazi); nil se coincidono.
    private static func posizioni(_ el: AXUIElement, _ testo: String) -> [Int]? {
        if testo == ultimoTesto { return ultimaMappa }
        ultimoTesto = testo
        ultimaMappa = nil
        guard let app = AX.testoPerIntervallo(el), app != testo else { return nil }
        let t = Array(testo.utf16), w = Array(app.utf16)
        var m = [Int](repeating: -1, count: t.count)
        var k = 0
        for i in 0..<t.count where !eSpazio(t[i]) {
            var p = k
            while p < w.count && w[p] != t[i] && p - k < 40 { p += 1 }   // salta cio' che l'app aggiunge (a capo, oggetti)
            if p < w.count && w[p] == t[i] { m[i] = p; k = p + 1 } else { m[i] = k < w.count ? k : -1 }
        }
        ultimaMappa = m
        return m
    }
}

/// Testo fantasma: la parola che lo scudo tasti sta trattenendo appare nella casella, sulla stessa riga e proprio
/// dove stai scrivendo, con la grandezza del testo della chat. E' disegnata da IANUS sopra la pagina: la pagina
/// non l'ha ancora ricevuta. Leggero fondo verde acqua, sottolineatura a puntini e un cursore che lampeggia.
/// Non si vede nelle registrazioni dello schermo se hai scelto cosi' (contiene la parola vera).
final class EtichettaScudo {
    private final class Vista: NSView {
        var testo = ""
        var corpo: CGFloat = 15
        var cursoreAcceso = true
        override var isFlipped: Bool { return true }
        /// Modalita' scura del Mac (quella del sistema, non quella scelta per la finestra di IANUS:
        /// e' quella che seguono le chat).
        var scuro: Bool { return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }
        static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
            return NSColor(calibratedRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
        }
        // fondo pieno (non trasparente): si legge bene su qualsiasi pagina, chiara o scura
        var fondo: NSColor { return scuro ? Vista.rgb(4, 52, 44) : Vista.rgb(225, 245, 238) }
        var colore: NSColor { return scuro ? Vista.rgb(225, 245, 238) : Vista.rgb(8, 80, 65) }
        var accento: NSColor { return scuro ? Vista.rgb(93, 202, 165) : Vista.rgb(15, 110, 86) }
        var attributi: [NSAttributedString.Key: Any] {
            return [.font: NSFont.systemFont(ofSize: corpo),
                    .foregroundColor: colore,
                    .underlineStyle: NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue,
                    .underlineColor: accento]
        }
        override func draw(_ dirtyRect: NSRect) {
            let t = NSAttributedString(string: testo, attributes: attributi)
            let dim = t.size()
            let y = (bounds.height - dim.height) / 2
            let riquadro = NSRect(x: 0, y: max(0, y - 1), width: dim.width + 8, height: min(bounds.height, dim.height + 2))
            fondo.setFill()
            NSBezierPath(roundedRect: riquadro, xRadius: 4, yRadius: 4).fill()
            t.draw(at: NSPoint(x: 3, y: y))
            if cursoreAcceso {
                accento.setFill()
                NSRect(x: dim.width + 5, y: y + 1, width: 1.5, height: max(4, dim.height - 2)).fill()
            }
        }
    }

    private let finestra: NSPanel
    private let vista = Vista()
    private var lampeggio: Timer?

    init() {
        finestra = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 120, height: 24),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        finestra.isOpaque = false
        finestra.backgroundColor = .clear
        finestra.hasShadow = false
        finestra.ignoresMouseEvents = true
        finestra.level = .statusBar
        finestra.hidesOnDeactivate = false
        finestra.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        finestra.sharingType = Riservatezza.condivisione
        finestra.contentView = vista
    }

    /// cursore: dove sta il cursore nella casella (coordinate dello schermo, origine in alto a sinistra);
    /// corpo: grandezza del carattere della chat, se l'app la comunica.
    func mostra(_ t: String, cursore: CGRect?, corpo: CGFloat?) {
        vista.testo = t
        vista.cursoreAcceso = true
        let alto = NSScreen.screens.first?.frame.height ?? 0
        let r = cursore ?? {
            let m = NSEvent.mouseLocation
            return CGRect(x: m.x + 12, y: alto - m.y + 14, width: 0, height: 22)
        }()
        vista.corpo = max(11, min(30, corpo ?? r.height * 0.72))
        let dim = NSAttributedString(string: t, attributes: vista.attributi).size()
        let altezza = max(r.height, dim.height + 2)
        let cornice = NSRect(x: r.minX - 2, y: alto - r.minY - altezza + (altezza - r.height) / 2,
                             width: dim.width + 10, height: altezza)
        finestra.setFrame(cornice, display: false)
        vista.needsDisplay = true
        finestra.orderFrontRegardless()
        if lampeggio == nil {
            lampeggio = Timer.scheduledTimer(withTimeInterval: 0.53, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.vista.cursoreAcceso.toggle()
                self.vista.needsDisplay = true
            }
        }
    }

    func nascondi() {
        lampeggio?.invalidate()
        lampeggio = nil
        finestra.orderOut(nil)
    }
}
