import AppKit

/// Il controllo di Ianus sul desktop: una piccola barra sempre in primo piano.
/// - scudo: acceso / in pausa (il numero indica i dati trovati nel campo in cui scrivi)
/// - 1 2 3: il livello, si cambia con un clic
/// - trascina per spostarla, clic destro per il menu completo
final class Mascotte {
    static let larghezza: CGFloat = 150
    static let altezza: CGFloat = 42

    private static let verde = NSColor(calibratedRed: 0.16, green: 0.70, blue: 0.48, alpha: 1)
    private static let fondoColore = NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.09, alpha: 0.94)

    /// Il fondo: si trascina e risponde al clic destro (i pulsanti sopra gestiscono i loro clic).
    private final class Fondo: NSView {
        weak var proprietario: Mascotte?
        private var partenza = NSPoint.zero
        private var origine = NSPoint.zero
        private var trascinata = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            partenza = NSEvent.mouseLocation
            origine = window?.frame.origin ?? .zero
            trascinata = false
        }
        override func mouseDragged(with event: NSEvent) {
            let p = NSEvent.mouseLocation
            let dx = p.x - partenza.x, dy = p.y - partenza.y
            if abs(dx) + abs(dy) > 3 {
                trascinata = true
                window?.setFrameOrigin(NSPoint(x: origine.x + dx, y: origine.y + dy))
            }
        }
        override func mouseUp(with event: NSEvent) {
            if trascinata, let o = window?.frame.origin { proprietario?.spostata?(o) }
        }
        override func rightMouseDown(with event: NSEvent) {
            if let m = proprietario?.menu { NSMenu.popUpContextMenu(m, with: event, for: self) }
        }
    }

    /// Pulsante rotondo che accetta il primo clic anche se Ianus non e' in primo piano.
    private final class Tasto: NSButton {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func rightMouseDown(with event: NSEvent) { superview?.rightMouseDown(with: event) }
    }

    var cliccata: (() -> Void)?             // scudo: acceso / in pausa
    var sceltoLivello: ((Int) -> Void)?     // 1 · 2 · 3
    var spostata: ((NSPoint) -> Void)?
    var menu: NSMenu?

    private let finestra: NSPanel
    private let fondo: Fondo
    private let scudo = Tasto()
    private var tastiLivello: [Tasto] = []
    private let bollino = NSTextField(labelWithString: "")
    private var attivo = true
    private var livello = 2

    init(posizione: CGPoint?) {
        let L = Mascotte.larghezza, H = Mascotte.altezza
        let area = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        var p = posizione ?? CGPoint(x: area.maxX - L - 24, y: area.minY + 24)
        // se lo schermo e' cambiato e la posizione salvata e' fuori, torna in un angolo visibile
        if !(NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -20, dy: -20).contains(NSRect(x: p.x, y: p.y, width: L, height: H)) }) {
            p = CGPoint(x: area.maxX - L - 24, y: area.minY + 24)
        }
        let f = NSPanel(contentRect: NSRect(x: p.x, y: p.y, width: L, height: H),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        f.isOpaque = false
        f.backgroundColor = .clear
        f.hasShadow = true
        f.level = .floating
        f.hidesOnDeactivate = false
        f.sharingType = Riservatezza.condivisione
        f.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

        let v = Fondo(frame: NSRect(x: 0, y: 0, width: L, height: H))
        v.wantsLayer = true
        v.layer?.backgroundColor = Mascotte.fondoColore.cgColor
        v.layer?.cornerRadius = H / 2
        v.layer?.borderWidth = 1
        v.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        f.contentView = v
        finestra = f
        fondo = v
        fondo.proprietario = self

        // scudo
        scudo.frame = NSRect(x: 5, y: 5, width: H - 10, height: H - 10)
        scudo.isBordered = false
        scudo.wantsLayer = true
        scudo.layer?.cornerRadius = (H - 10) / 2
        scudo.imageScaling = .scaleProportionallyDown
        scudo.target = self
        scudo.action = #selector(premiScudo)
        v.addSubview(scudo)

        // separatore
        let sep = NSView(frame: NSRect(x: H + 1, y: 10, width: 1, height: H - 20))
        sep.wantsLayer = true
        sep.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.15).cgColor
        v.addSubview(sep)

        // livelli 1 2 3
        let consigli = TestiIanus.livelli.map { "Level \($0.0) · \($0.1): \($0.2)" }
        let lato: CGFloat = 28
        for i in 0..<3 {
            let t = Tasto()
            t.frame = NSRect(x: H + 10 + CGFloat(i) * (lato + 6), y: (H - lato) / 2, width: lato, height: lato)
            t.isBordered = false
            t.wantsLayer = true
            t.layer?.cornerRadius = lato / 2
            t.tag = i + 1
            t.toolTip = consigli[i]
            t.target = self
            t.action = #selector(premiLivello(_:))
            v.addSubview(t)
            tastiLivello.append(t)
        }

        // numero di dati trovati, sopra lo scudo
        bollino.frame = NSRect(x: H - 18, y: H - 17, width: 18, height: 15)
        bollino.alignment = .center
        bollino.font = .boldSystemFont(ofSize: 10)
        bollino.textColor = .white
        bollino.drawsBackground = true
        bollino.wantsLayer = true
        bollino.layer?.cornerRadius = 7.5
        bollino.layer?.masksToBounds = true
        bollino.isHidden = true
        v.addSubview(bollino)

        ridisegna()
    }

    @objc private func premiScudo() { cliccata?() }

    @objc private func premiLivello(_ b: NSButton) {
        mostraLivello(b.tag)
        sceltoLivello?(b.tag)
    }

    func mostra(attivo: Bool, nota: String) {
        self.attivo = attivo
        scudo.toolTip = (attivo ? "IANUS is on" : "IANUS is paused: nothing is checked")
            + (nota.isEmpty ? "" : " · " + nota)
            + "\nClick the shield: " + (attivo ? "pause" : "turn on") + " · 1 2 3: level · Drag: move · Right-click: menu"
        ridisegna()
        finestra.orderFrontRegardless()
        if !attivo { segnala("") }
    }

    func mostraLivello(_ l: Int) {
        livello = l
        ridisegna()
    }

    func nascondi() { finestra.orderOut(nil) }

    /// Numero di dati trovati ("!" se manca il permesso, "?" per nomi da verificare).
    func segnala(_ testo: String, colore: NSColor = NSColor(calibratedRed: 0.86, green: 0.20, blue: 0.18, alpha: 1)) {
        bollino.stringValue = testo
        bollino.backgroundColor = colore
        bollino.isHidden = testo.isEmpty
    }

    private func ridisegna() {
        let conf = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        let nome = attivo ? "shield.lefthalf.filled" : "shield.slash"
        let img = NSImage(systemSymbolName: nome, accessibilityDescription: attivo ? "IANUS on" : "IANUS paused")?
            .withSymbolConfiguration(conf)
        scudo.image = img
        scudo.contentTintColor = attivo ? .white : NSColor(white: 0.6, alpha: 1)
        scudo.layer?.backgroundColor = (attivo ? Mascotte.verde : NSColor(white: 0.25, alpha: 1)).cgColor
        for t in tastiLivello {
            let scelto = t.tag == livello
            t.layer?.backgroundColor = scelto
                ? (attivo ? Mascotte.verde : NSColor(white: 0.45, alpha: 1)).cgColor
                : NSColor.white.withAlphaComponent(0.08).cgColor
            t.attributedTitle = NSAttributedString(string: "\(t.tag)", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: scelto ? .bold : .medium),
                .foregroundColor: scelto ? NSColor.white : NSColor(white: 0.75, alpha: 1),
            ])
        }
    }
}
