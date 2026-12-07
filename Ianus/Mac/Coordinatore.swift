import AppKit
import Combine
import SwiftUI

/// Il cuore dell'app Mac: controlla il campo in cui scrivi, evidenzia, guida la sentinella, la barra dei menu e la guardia.
final class Coordinatore: NSObject, ObservableObject {
    static let condiviso = Coordinatore()

    @Published var attivo = true
    @Published private(set) var permesso = AX.autorizzato()
    @Published private(set) var riepilogo = "No active text field"

    let servizio = Servizio.condiviso
    private var statusItem: NSStatusItem?
    private var mascotte: Mascotte?
    private var evidenziatore: Evidenziatore?
    private var etichettaScudo: EtichettaScudo?
    private let guardia = Guardia()
    private var timer: Timer?
    private var ultimoTesto: String?
    private var trovati: [Trovato] = []
    private var sospetti: [Trovato] = []
    private var nomiAI: [String] = []
    private var testoAI = ""
    private var cambiatoIl = Date()
    private var aiInCorso = false
    private var sitoProtetto = false
    private var lampeggiaFino = Date.distantPast
    private var monitorTasti: Any?
    private var ultimiRiquadri = 0
    private var osservaImpostazioni: AnyCancellable?
    private var ultimaRipresa = Date.distantPast
    private var nonSostituibile = ""   // testo in cui la sostituzione non e' riuscita: non riprovare all'infinito
    var apriFinestra: () -> Void = {}
    /// Cresce ogni volta che dal menu chiedi "Check a file…": la finestra passa alla pagina Files.
    @Published var apriFile = 0

    private let appIanus: Set<String> = [Bundle.main.bundleIdentifier ?? "it.ianus.controllore"]

    // MARK: - Avvio

    func avvia() {
        attivo = servizio.imp.attivoAllAvvio
        creaBarraMenu()
        if servizio.imp.mascotte { creaMascotte() }
        if servizio.imp.evidenzia { evidenziatore = Evidenziatore() }
        guardia.attiva = servizio.imp.guardia
        guardia.protetto = { [weak self] in self?.inGuardia() ?? false }
        guardia.protettoIncolla = { [weak self] in self?.inAppAI() ?? false }
        ControllaFile.pulisci()   // copie mascherate rimaste da una volta precedente
        // tasto destro → Servizi → "Protect with IANUS", in qualsiasi app
        servizioMac.coordinatore = self
        NSApp.servicesProvider = servizioMac
        NSUpdateDynamicServices()
        guardia.incolla = { [weak self] in self?.incollaProtetto() }
        guardia.invio = { [weak self] cmd in self?.controllaInvio(conCmd: cmd) }
        guardia.pulsanteInvio = { p in AX.pulsanteInvio(in: p) }
        guardia.clic = { [weak self] p in self?.controllaPrimaDiInviare(invia: { Tastiera.clicca(p) }) }
        // scudo tasti: i termini del tuo dizionario non entrano nella chat nemmeno mentre li scrivi
        guardia.scudo = { [weak self] in
            guard let s = self, s.servizio.imp.scudoTasti else { return nil }
            return s.servizio.scudo
        }
        guardia.trattenutoCambiato = { [weak self] t in self?.mostraTrattenuto(t) }
        // permesso Accessibilita' tolto con IANUS aperto: si spegne e basta, senza bloccare il Mac
        guardia.permessoTolto = { [weak self] in
            self?.timer?.invalidate()
            self?.evidenziatore?.nascondi()
            NSLog("IANUS: Accessibility permission removed, quitting")
            NSApp.terminate(nil)
        }
        if !AX.autorizzato() {
            Permesso.chiedi()   // il popup del Mac: porta alle Impostazioni e aggiunge Ianus all'elenco
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.mostraAutorizza() }
        }
        monitorTasti = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            let f = ev.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard f == [.control, .option] else { return }
            if ev.keyCode == 46 { self?.mascheraCampo() }        // ⌃⌥M
            else if ev.keyCode == 15 { self?.rimettiAppunti() }  // ⌃⌥R
            else if ev.keyCode == 2 { self?.azioneDiagnostica() } // ⌃⌥D: informazioni di supporto (anche se il menu 🛡 e' nascosto)
            else if ev.keyCode == 0 { self?.proteggiSelezione() } // ⌃⌥A: la parola selezionata entra nel dizionario
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.passo() }
        // il menu 🛡 mostra sempre le impostazioni vere (livello, interruttori), ovunque le cambi
        osservaImpostazioni = servizio.imp.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.costruisciMenu() }
        }
        aggiornaAspetto()
    }

    private var finestraAutorizza: NSWindow?

    /// Finestra «Autorizza Ianus»: sempre sopra (anche sopra le Impostazioni), si chiude da sola col permesso.
    func mostraAutorizza() {
        if AX.autorizzato() { return }
        if finestraAutorizza == nil {
            let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 380),
                            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.level = .statusBar
            w.sharingType = Riservatezza.condivisione
            w.hidesOnDeactivate = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.contentView = NSHostingView(rootView: VistaAutorizza(
                chiudi: { [weak self] in
                    self?.finestraAutorizza?.close()
                    self?.apriFinestra()
                },
                piuTardi: { [weak self] in
                    self?.finestraAutorizza?.close()
                    self?.avvisoSenzaPermesso()
                }).environmentObject(self))
            // in alto a destra: non copre l'interruttore delle Impostazioni
            if let s = NSScreen.main?.visibleFrame {
                w.setFrameOrigin(NSPoint(x: s.maxX - 440, y: s.maxY - 400))
            } else {
                w.center()
            }
            finestraAutorizza = w
        }
        finestraAutorizza?.orderFrontRegardless()
    }

    private func avvisoSenzaPermesso() {
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "IANUS needs your permission to use all its features"
        a.informativeText = "Without permission IANUS only works in its own window: it cannot highlight words or "
            + "protect you in ChatGPT, Claude and other apps.\n\nYou can allow it any time from the 🛡 menu → “Allow IANUS…”."
        a.addButton(withTitle: "Allow now")
        a.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn {
            Permesso.chiedi()
            apriImpostazioniPermesso()
            mostraAutorizza()
        } else {
            apriFinestra()
        }
    }

    private func avvisoPermesso() {
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "IANUS · permission needed"
        a.informativeText = "To see what you type in other apps, IANUS needs the Accessibility permission.\n\n"
            + "System Settings → Privacy & Security → Accessibility → turn on “IANUS”.\n"
            + "Then quit IANUS (⌘Q) and open it again."
        a.addButton(withTitle: "Open Settings")
        a.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { apriImpostazioniPermesso() }
    }

    func apriImpostazioniPermesso() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(u)
        }
    }

    // MARK: - Controllo continuo

    private func passo() {
        let ok = AX.autorizzato()
        if ok != permesso {
            permesso = ok
            if ok { lampeggia("🛡 permission granted") }   // acceso l'interruttore: si parte, senza riavviare
            costruisciMenu()
        }
        if ok && !guardia.avviata { guardia.avvia() }
        guardia.manutenzioneScudo()
        servizio.ricaricaSeCambiato()
        guard attivo, ok, servizio.motore != nil else {
            evidenziatore?.nascondi()
            mostraConteggio(nil)
            return
        }
        let bundle = AX.bundleAttivo
        if appIanus.contains(bundle) || bundle.isEmpty {
            evidenziatore?.nascondi()
            return
        }
        // Prima di leggere qualsiasi cosa: e' un'app (o un sito) in cui Ianus puo' entrare?
        let modo = servizio.imp.modo(per: bundle)
        let browser = AX.browser.contains(bundle)
        if modo == "vietata" || (modo == "ignora" && !browser) || AX.inserimentoProtetto {
            dimentica()
            return
        }
        sitoProtetto = false
        if browser {
            // nel browser solo i siti di AI e quelli che hai consentito: banche e tutto il resto, mai
            let dominio = AX.dominioPagina()
            if dominio.isEmpty { forseRiprendi() }   // la pagina non si legge: forse il browser ha spento l'accessibilita'
            sitoProtetto = protettoDominio(dominio)
            if !(sitoProtetto || consentitoDominio(dominio)) {
                dimentica()
                return
            }
        }
        AX.abilitaTestoWeb()
        guard let campo = AX.campoAttivo() else {
            if inAppAI() { forseRiprendi() }
            evidenziatore?.nascondi()
            ultimoTesto = nil
            mostraConteggio(nil)
            return
        }
        let (el, testo) = campo
        if testo != ultimoTesto {
            ultimoTesto = testo
            cambiatoIl = Date()
            if testo.count > 50_000 {
                trovati = []; sospetti = []
            } else {
                // la parola che stai ancora scrivendo non si segnala ("Tinuvin 29" potrebbe diventare "Tinuvin 292");
                // all'Invio IANUS controlla comunque tutto il testo
                trovati = servizio.trovati(testo).filter { !Controllore.inScrittura($0, testo) }
                sospetti = servizio.sospetti(testo).filter { !Controllore.inScrittura($0, testo) }
            }
            if testo != testoAI { nomiAI = [] }
            mostraConteggio(testo)
        } else if servizio.imp.livello >= 2 && servizio.imp.sostituisciAuto && testo != nonSostituibile && inGuardia()
                    && (!trovati.isEmpty || (servizio.imp.rigorosa && !sospetti.isEmpty))
                    && Date().timeIntervalSince(cambiatoIl) > attesaSostituzione(testo) {
            sostituisciNelCampo(el, testo)
            return
        } else if servizio.imp.appleIntelligence && servizio.imp.automatico && !aiInCorso && testo != testoAI
                    && Date().timeIntervalSince(cambiatoIl) > 1.2 && testo.count >= 12 && testo.count < 6000 {
            chiediAI(testo)
        }
        disegna(el, testo)
    }

    /// Al massimo ogni 3 secondi: IANUS richiede all'app di mostrare il testo, come appena avviato.
    private func forseRiprendi() {
        if Date().timeIntervalSince(ultimaRipresa) < 3 { return }
        ultimaRipresa = Date()
        AX.riprendi()
        AX.abilitaTestoWeb()
    }

    /// Quando smetti di scrivere, l'AI di Apple rilegge il testo e segnala i nomi che le regole non conoscono.
    private func chiediAI(_ testo: String) {
        guard AppleIntelligence.disponibile else { testoAI = testo; return }
        aiInCorso = true
        testoAI = testo
        let noti = trovati.map { $0.testo } + sospetti.map { $0.testo }
        Task {
            let nomi = await AppleIntelligence.trovaNomi(testo, giaNoti: noti)
            await MainActor.run {
                self.aiInCorso = false
                if self.ultimoTesto == testo {
                    self.nomiAI = nomi
                    self.mostraConteggio(testo)
                }
            }
        }
    }

    private func pezziDaEvidenziare(_ testo: String) -> [(Int, Int, String)] {
        var pezzi = trovati.map { ($0.inizio, $0.fine, $0.categoria) } + sospetti.map { ($0.inizio, $0.fine, "SOSPETTO") }
        let ns = testo as NSString
        for n in nomiAI {
            var da = 0
            while da < ns.length {
                let r = ns.range(of: n, options: [], range: NSRange(location: da, length: ns.length - da))
                if r.location == NSNotFound { break }
                if !pezzi.contains(where: { $0.0 < r.location + r.length && r.location < $0.1 }) {
                    pezzi.append((r.location, r.location + r.length, "AI"))
                }
                da = r.location + r.length
            }
        }
        return pezzi
    }

    private func disegna(_ el: AXUIElement, _ testo: String) {
        guard let ev = evidenziatore else { return }
        let pezzi = pezziDaEvidenziare(testo)
        if pezzi.isEmpty { ev.nascondi(); ultimiRiquadri = 0; return }
        var r = Evidenziatore.riquadri(el, testo, pezzi)
        ultimiRiquadri = r.count
        // le parole ci sono ma sono scorse fuori dalla casella: niente da disegnare (il numero resta nel menu)
        if r.isEmpty && Evidenziatore.posizioniNote { ev.nascondi(); return }
        if r.isEmpty, let c = AX.parteVisibile(el) ?? AX.cornice(el), c.width > 10, c.height > 10 {
            // l'app non dice dove sono le singole parole: cornice colorata attorno a tutta la casella
            let n = Set(trovati.map { $0.testo }).count
            let cat = trovati.first?.categoria ?? "SOSPETTO"
            let scritta = n > 0 ? "⚠️ \(n) sensitive items" : "? names to check"
            r = [Evidenziatore.Riquadro(rett: c, categoria: cat, bordo: true, etichetta: scritta)]
        }
        ev.mostra(r)
    }

    private func mostraConteggio(_ testo: String?) {
        if Date() < lampeggiaFino { return }
        guard let testo = testo else {
            statusItem?.button?.title = attivo ? (permesso ? "🛡" : "🛡 ⛔") : "💤"
            mascotte?.segnala(permesso || !attivo ? "" : "!", colore: .orange)
            riepilogo = permesso ? "No active text field" : "Accessibility permission missing"
            return
        }
        let unici = Set(trovati.map { (Controllore.etichette[$0.categoria] ?? "") + "|" + $0.testo })
        let dubbi = Set(sospetti.map { $0.testo }).union(nomiAI)
        statusItem?.button?.title = (unici.isEmpty ? "🛡 ✓" : "⚠️ \(unici.count)") + (dubbi.isEmpty ? "" : " ?")
        if !unici.isEmpty {
            mascotte?.segnala(String(unici.count))
        } else {
            mascotte?.segnala(dubbi.isEmpty ? "" : "?", colore: NSColor(calibratedRed: 0.9, green: 0.7, blue: 0, alpha: 1))
        }
        riepilogo = unici.isEmpty ? "Active field: no sensitive data" : "\(unici.count) sensitive items in the active field"
        if !dubbi.isEmpty { riepilogo += " · \(dubbi.count) names to check" }
        aggiornaMenuTrovati(testo)
    }

    private func lampeggia(_ s: String, secondi: Double = 1.8) {
        statusItem?.button?.title = s
        lampeggiaFino = Date().addingTimeInterval(secondi)
        ultimoTesto = nil
    }

    // MARK: - Scudo tasti

    /// Mostra (o nasconde) la parola che lo scudo sta trattenendo, come se fosse gia' scritta nella casella,
    /// proprio dove sta il cursore.
    private func mostraTrattenuto(_ t: String) {
        if t.isEmpty { etichettaScudo?.nascondi(); return }
        if etichettaScudo == nil { etichettaScudo = EtichettaScudo() }
        var dove: CGRect?
        var corpo: CGFloat?
        if let el = AX.elementoAttivo(), let c = AX.cursore(el) {
            dove = c.rett
            corpo = c.corpo
        } else if let el = AX.elementoAttivo(), let c = AX.cornice(el) {
            dove = CGRect(x: c.minX + 12, y: c.midY - 11, width: 0, height: 22)
        }
        etichettaScudo?.mostra(t, cursore: dove, corpo: corpo)
    }

    // MARK: - Guardia

    /// Dimentica subito il testo letto (resta solo in memoria, mai su disco, e solo finche' serve).
    private func dimentica() {
        evidenziatore?.nascondi()
        ultimoTesto = nil
        trovati = []
        sospetti = []
        nomiAI = []
        testoAI = ""
        nonSostituibile = ""
        mostraConteggio(nil)
    }

    private func consentitoDominio(_ host: String) -> Bool {
        if host.isEmpty { return false }
        return servizio.imp.sitiConsentiti.contains { s in host == s.lowercased() || host.hasSuffix("." + s.lowercased()) }
    }

    private func protettoDominio(_ host: String) -> Bool {
        if host.isEmpty { return false }
        return servizio.imp.sitiProtetti.contains { s in host == s.lowercased() || host.hasSuffix("." + s.lowercased()) }
    }

    /// Veloce: chiamata dentro l'intercettazione dei tasti.
    func inGuardia() -> Bool {
        // livello 1 = solo evidenziare: nessun controllo all'invio, nessuna sostituzione
        return servizio.imp.livello >= 2 && inAppAI()
    }

    /// Siamo in un'app o in un sito di AI acceso? (a qualsiasi livello: serve per controllare cio' che incolli)
    func inAppAI() -> Bool {
        guard attivo, servizio.motore != nil, !AX.inserimentoProtetto else { return false }
        let b = AX.bundleAttivo
        if Impostazioni.vietata(b) { return false }
        return servizio.imp.modo(per: b) == "protetta" || (AX.browser.contains(b) && sitoProtetto)
    }

    /// ⌘V in un'app di AI: controlla file e testo prima che arrivino alla chat.
    func incollaProtetto() {
        let file = Appunti.file
        if !file.isEmpty { incollaFile(file); return }
        guard let testo = Appunti.testo, !testo.isEmpty else { incollaCosi(); return }
        let dati = servizio.trovati(testo)
        if dati.isEmpty { incollaCosi(); return }
        if servizio.imp.livello >= 2 {
            incollaTesto(servizio.maschera(testo))
            lampeggia("🛡 \(Set(dati.map { $0.testo }).count) masked")
            return
        }
        // livello 1: il testo resta com'e'. Ma un testo lungo la chat lo trasforma in allegato
        // e li' Ianus non puo' piu' evidenziarlo: meglio chiedere prima.
        if testo.count < 1500 { incollaCosi(); return }
        let destinazione = AX.appInPrimoPiano
        let unici = Array(Set(dati.map { $0.testo })).sorted()
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "IANUS · long text with sensitive data"
        a.informativeText = "You are pasting a long text with \(unici.count) sensitive items: "
            + unici.prefix(8).joined(separator: ", ") + (unici.count > 8 ? "…" : "")
            + "\n\nLong texts often become an attachment in the chat, where IANUS cannot highlight them. What should I do?"
        a.addButton(withTitle: "Mask and paste")
        a.addButton(withTitle: "Paste as is")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let scelta = a.runModal()
        destinazione?.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if scelta == .alertFirstButtonReturn { self.incollaTesto(self.servizio.maschera(testo)) }
            else if scelta == .alertSecondButtonReturn { self.incollaCosi() }
        }
    }

    /// Incolla quello che c'e' negli appunti, senza toccarlo.
    private func incollaCosi() {
        guardia.lasciaPassare(Tastiera.tastoV)
        Tastiera.premi(Tastiera.tastoV, .maskCommand)
    }

    /// Incolla un testo al posto degli appunti, poi rimette gli appunti com'erano.
    private func incollaTesto(_ s: String) {
        let salvati = Appunti.salva()
        Appunti.scrivi(s, .temporaneo)
        incollaCosi()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { Appunti.ripristina(salvati) }
    }

    /// ⌘V con dei file copiati nel Finder: prima di allegarli, Ianus li legge (sul Mac) e,
    /// se contengono dati sensibili, propone di allegare una copia mascherata. L'originale non si tocca.
    private func incollaFile(_ urls: [URL]) {
        let leggibili = urls.filter { LettoreFile.supportato($0) }
        if leggibili.isEmpty { incollaCosi(); return }
        let destinazione = AX.appInPrimoPiano
        lampeggia("🛡 checking file…", secondi: 4)
        ControllaFile.analizza(leggibili) { [weak self] esiti in
            guard let self = self else { return }
            let sensibili = esiti.filter { !$0.trovati.isEmpty && $0.documento != nil }
            let illeggibili = esiti.filter { $0.documento == nil }
            if sensibili.isEmpty && illeggibili.isEmpty {
                self.incollaCosi()
                self.lampeggia("🛡 file checked: nothing sensitive", secondi: 1.6)
                return
            }
            let a = NSAlert()
            a.window.sharingType = Riservatezza.condivisione
            a.messageText = "IANUS · attachment check"
            var info = ""
            for e in sensibili {
                info += "“\(e.url.lastPathComponent)” contains \(e.unici.count) sensitive items: "
                    + e.unici.prefix(6).joined(separator: ", ") + (e.unici.count > 6 ? "…" : "") + "\n\n"
            }
            for e in illeggibili { info += (e.errore ?? "IANUS could not read “\(e.url.lastPathComponent)”.") + "\n\n" }
            if !sensibili.isEmpty {
                info += "The masked copy replaces them with placeholders. Your original file is not changed."
                a.addButton(withTitle: "Attach masked copy")
            }
            a.addButton(withTitle: "Attach original")
            a.addButton(withTitle: "Cancel")
            a.informativeText = info
            NSApp.activate(ignoringOtherApps: true)
            let scelta = a.runModal()
            destinazione?.activate(options: [])
            let maschera = !sensibili.isEmpty && scelta == .alertFirstButtonReturn
            let originale = sensibili.isEmpty ? scelta == .alertFirstButtonReturn : scelta == .alertSecondButtonReturn
            if originale {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.incollaCosi() }
                return
            }
            guard maschera else { return }
            self.copieMascherate(sensibili) { copie in
                let nuovi = urls.map { copie[$0] ?? $0 }
                destinazione?.activate(options: [])
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    let salvati = Appunti.salva()
                    Appunti.scriviFile(nuovi)
                    self.incollaCosi()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Appunti.ripristina(salvati) }
                    self.lampeggia("🛡 masked copy attached", secondi: 1.6)
                }
            }
        }
    }

    /// Prepara le copie mascherate una dopo l'altra (originale -> copia).
    private func copieMascherate(_ esiti: [ControllaFile.Esito], _ fatto: @escaping ([URL: URL]) -> Void) {
        var copie: [URL: URL] = [:]
        func prossimo(_ i: Int) {
            guard i < esiti.count else { fatto(copie); return }
            guard let d = esiti[i].documento else { prossimo(i + 1); return }
            ControllaFile.copiaTemporanea(d) { r in
                if case .success(let u) = r { copie[esiti[i].url] = u }
                prossimo(i + 1)
            }
        }
        prossimo(0)
    }

    /// Invio in un'app di AI: se il messaggio contiene dati sensibili, chiede prima di mandarlo.
    func controllaInvio(conCmd: Bool) {
        // lo scudo ha appena scritto nel campo: si lascia all'app il tempo di riceverlo prima di rileggerlo
        if Date().timeIntervalSince(guardia.ultimaScrittura) < 0.4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.controllaInvio(conCmd: conCmd) }
            return
        }
        let flags: CGEventFlags = conCmd ? .maskCommand : []
        controllaPrimaDiInviare(invia: { [weak self] in
            self?.guardia.lasciaPassare(Tastiera.invio)
            Tastiera.premi(Tastiera.invio, flags)
        })
    }

    /// Invio, ⌘Invio o clic sulla freccia: se il messaggio contiene dati sensibili, chiede prima di mandarlo.
    func controllaPrimaDiInviare(invia: @escaping () -> Void) {
        let destinazione = AX.appInPrimoPiano
        let rigorosa = servizio.imp.rigorosa
        guard let campo = AX.campoAttivo() else { invia(); return }
        let (el, testo) = campo
        let dati = servizio.trovati(testo)
        let dubbi = Array(Set(servizio.sospetti(testo).map { $0.testo }).union(testo == testoAI ? nomiAI : []))
        if dati.isEmpty && dubbi.isEmpty { invia(); return }

        let a = NSAlert()

        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "IANUS · guard"
        var info = ""
        if !dati.isEmpty {
            let elenco = Array(Set(dati.map { $0.testo })).sorted().prefix(8).joined(separator: ", ")
            info += "The message contains \(Set(dati.map { $0.testo }).count) sensitive items: \(elenco)\n\n"
        }
        if !dubbi.isEmpty {
            info += "Names to check" + (rigorosa ? " (“Mask and send” covers these too): " : " (they will be sent as they are): ")
                + dubbi.sorted().prefix(8).joined(separator: ", ") + "\n\n"
        }
        a.informativeText = info + "What should I do?"
        // in modalita' rigorosa si mascherano anche i nomi da verificare
        let puoMascherare = !dati.isEmpty || (rigorosa && !dubbi.isEmpty)
        if puoMascherare { a.addButton(withTitle: "Mask and send") }
        a.addButton(withTitle: "Send as is")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let scelta = a.runModal()
        let maschera = puoMascherare && scelta == .alertFirstButtonReturn
        let cosi = puoMascherare ? scelta == .alertSecondButtonReturn : scelta == .alertFirstButtonReturn
        destinazione?.activate(options: [])
        guard maschera || cosi else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if maschera {
                let nuovo = self.servizio.maschera(testo, conNomi: rigorosa)
                if !AX.scriviValore(el, nuovo) {
                    // l'app non accetta la scrittura diretta: seleziona tutto e incolla
                    let salvati = Appunti.salva()
                    Appunti.scrivi(nuovo, .temporaneo)
                    Tastiera.premi(Tastiera.tastoA, .maskCommand)
                    self.guardia.lasciaPassare(Tastiera.tastoV)
                    Tastiera.premi(Tastiera.tastoV, .maskCommand)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { Appunti.ripristina(salvati) }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { invia() }
            } else {
                invia()
            }
        }
    }

    // MARK: - Azioni

    /// Livelli 2 e 3: sostituisce i dati sensibili direttamente nella casella, pezzo per pezzo
    /// (cosi' la formattazione resta); se l'app non lo permette, riscrive tutta la casella.
    /// Quanto aspettare prima di sostituire: in modalita' rigorosa subito dopo una parola finita
    /// (spazio o punteggiatura), altrimenti quando smetti di scrivere.
    private func attesaSostituzione(_ testo: String) -> TimeInterval {
        guard let ultimo = testo.unicodeScalars.last else { return 0.6 }
        // a meta' parola (anche un codice: "Tinuvin 29") si aspetta di piu': non si sostituisce un nome non finito
        if !servizio.imp.rigorosa { return CharacterSet.alphanumerics.contains(ultimo) ? 2.5 : 1.0 }
        let fineParola = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters).contains(ultimo)
        return fineParola ? 0.2 : 1.5   // a meta' parola aspetta: non taglia un nome mentre lo scrivi
    }

    private func sostituisciNelCampo(_ el: AXUIElement, _ testo: String) {
        guard let m = servizio.motore else { return }
        var stato = ArchivioSegnaposto.carica()
        let attive = servizio.imp.rigorosa ? servizio.imp.attive.union(["NOME"]) : servizio.imp.attive
        let sost = m.sostituzioni(testo, attive: attive, stato: &stato, livello: servizio.imp.livello)
        if sost.isEmpty { return }
        ArchivioSegnaposto.salva(stato)
        let ns = testo as NSString
        var nuovo = ""
        var pos = 0
        for (t, seg) in sost {
            nuovo += ns.substring(with: NSRange(location: pos, length: t.inizio - pos)) + seg
            pos = t.fine
        }
        nuovo += ns.substring(from: pos)

        var riuscito = true
        for (t, seg) in sost.sorted(by: { $0.0.inizio > $1.0.inizio }) {
            var r = CFRange(location: t.inizio, length: t.fine - t.inizio)
            guard let rv = AXValueCreate(.cfRange, &r),
                  AXUIElementSetAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, rv) == .success,
                  AXUIElementSetAttributeValue(el, kAXSelectedTextAttribute as CFString, seg as CFString) == .success else {
                riuscito = false
                break
            }
        }
        let dopo = AX.campoAttivo()?.1
        if riuscito && dopo == nuovo {
            var fine = CFRange(location: nuovo.lunghezza16, length: 0)   // cursore in fondo, per continuare a scrivere
            if let rv = AXValueCreate(.cfRange, &fine) {
                AXUIElementSetAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, rv)
            }
        } else if dopo == testo {
            // l'app non accetta la sostituzione a pezzi: riscrive tutta la casella
            if !AX.scriviValore(el, nuovo) {
                let salvati = Appunti.salva()
                Appunti.scrivi(nuovo, .temporaneo)
                Tastiera.premi(Tastiera.tastoA, .maskCommand)
                guardia.lasciaPassare(Tastiera.tastoV)
                Tastiera.premi(Tastiera.tastoV, .maskCommand)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    Appunti.ripristina(salvati)
                    if AX.campoAttivo()?.1 == testo { self.nonSostituibile = testo }
                }
            }
        }
        // se e' cambiato solo in parte, al prossimo controllo sostituisce il resto
        lampeggia("🛡 \(sost.count) replaced", secondi: 1.2)
    }

    /// ⌃⌥M: maschera il testo del campo attivo, lì dove sta.
    // MARK: aggiungere al dizionario la parola selezionata (⌃⌥A o tasto destro → Servizi)

    private let servizioMac = ServizioMac()

    /// ⌃⌥A: legge il testo selezionato nell'app in primo piano (solo quello) e chiede come proteggerlo.
    func proteggiSelezione() {
        guard let el = AX.elementoAttivo(), !AX.campoPassword(el),
              let t = AX.stringa(el, kAXSelectedTextAttribute as String), !t.spazi.isEmpty else {
            lampeggia("🛡 Select a word first, then press ⌃⌥A", secondi: 2.2)
            return
        }
        proteggiTesto(t)
    }

    /// Chiede come proteggere il testo e lo aggiunge al dizionario (cifrato, su questo Mac).
    func proteggiTesto(_ testo: String) {
        let voci = ElencoParole.daTesto(testo)
        guard !voci.isEmpty, voci.count <= 50 else {
            lampeggia(voci.isEmpty ? "🛡 Nothing to add" : "🛡 Select at most 50 names", secondi: 2)
            return
        }
        let destinazione = AX.appInPrimoPiano
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = voci.count == 1 ? "Protect “\(voci[0])” with IANUS?" : "Protect \(voci.count) names with IANUS?"
        a.informativeText = (voci.count == 1 ? "" : voci.prefix(8).joined(separator: ", ") + (voci.count > 8 ? "…" : "") + "\n\n")
            + "It will be masked everywhere from now on. You can remove it in Dictionaries."
        a.addButton(withTitle: "Company or name")
        a.addButton(withTitle: "Raw material")
        a.addButton(withTitle: "Code or project")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let scelta = a.runModal()
        destinazione?.activate(options: [])
        let categoria: String
        switch scelta {
        case .alertFirstButtonReturn: categoria = "AZIENDA"
        case .alertSecondButtonReturn: categoria = "MATERIA_PRIMA"
        case .alertThirdButtonReturn: categoria = "CODICE"
        default: return
        }
        for v in voci { servizio.impara(v, categoria: categoria) }
        ultimoTesto = nil
        lampeggia(voci.count == 1 ? "🛡 “\(voci[0])” added" : "🛡 \(voci.count) names added", secondi: 1.8)
    }

    func mascheraCampo() {
        let b = AX.bundleAttivo
        guard !Impostazioni.vietata(b), servizio.imp.modo(per: b) != "ignora" || AX.browser.contains(b),
              let campo = AX.campoAttivo() else { NSSound.beep(); return }
        let (el, testo) = campo
        let nuovo = servizio.maschera(testo)
        if nuovo == testo { lampeggia("🛡 nothing to mask"); return }
        if !AX.scriviValore(el, nuovo) {
            let salvati = Appunti.salva()
            Appunti.scrivi(nuovo, .temporaneo)
            Tastiera.premi(Tastiera.tastoA, .maskCommand)
            guardia.lasciaPassare(Tastiera.tastoV)
            Tastiera.premi(Tastiera.tastoV, .maskCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { Appunti.ripristina(salvati) }
        }
        lampeggia("🛡 masked")
    }

    /// ⌃⌥R: nella risposta copiata dall'AI rimette i valori veri.
    func rimettiAppunti() {
        guard let t = Appunti.testo else { NSSound.beep(); return }
        let (vero, rimasti) = servizio.rimetti(t)
        Appunti.scrivi(vero, .riservato)
        lampeggia(rimasti.isEmpty ? "🛡 real values on the clipboard" : "⚠️ \(rimasti.count) unknown placeholders")
    }

    func cambiaAttivo() {
        attivo.toggle()
        if !attivo { dimentica() }
        aggiornaAspetto()
        lampeggia(attivo ? "🛡 on" : "💤 IANUS is asleep", secondi: 1.2)
    }

    private func aggiornaAspetto() {
        mascotte?.mostra(attivo: attivo, nota: servizio.imp.guardia && attivo ? "guard in AI apps" : "")
        if !attivo { evidenziatore?.nascondi() }
        ultimoTesto = nil
        mostraConteggio(nil)
        costruisciMenu()
    }

    private func creaMascotte() {
        let m = Mascotte(posizione: servizio.imp.posizioneMascotte)
        m.cliccata = { [weak self] in self?.cambiaAttivo() }
        m.sceltoLivello = { [weak self] l in self?.impostaLivello(l) }
        m.spostata = { [weak self] p in self?.servizio.imp.posizioneMascotte = p }
        m.mostraLivello(servizio.imp.livello)
        mascotte = m
    }

    func impostaMascotte(_ si: Bool) {
        servizio.imp.mascotte = si
        if si && mascotte == nil { creaMascotte() }
        if !si { mascotte?.nascondi(); mascotte = nil }
        aggiornaAspetto()
    }

    func impostaEvidenzia(_ si: Bool) {
        servizio.imp.evidenzia = si
        if si && evidenziatore == nil { evidenziatore = Evidenziatore() }
        if !si { evidenziatore?.nascondi(); evidenziatore = nil }
        costruisciMenu()
    }

    func impostaGuardia(_ si: Bool) {
        servizio.imp.guardia = si
        guardia.attiva = si
        aggiornaAspetto()
    }

    func impostaLivello(_ l: Int) {
        let prima = servizio.imp.livello
        servizio.imp.livello = l
        mascotte?.mostraLivello(l)
        ultimoTesto = nil          // ricontrolla subito il campo con il nuovo livello
        costruisciMenu()
        if prima != l {
            lampeggia("Level " + TestiIanus.nomeLivello(l),
                      secondi: 1.4)
        }
    }

    // MARK: - Barra dei menu

    private var menuTrovati = NSMenu()
    private var voceTrovati: NSMenuItem?

    private func creaBarraMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem?.button?.title = "🛡"
        costruisciMenu()
    }

    private func voce(_ titolo: String, _ azione: Selector?, stato: Bool? = nil, tasto: String = "") -> NSMenuItem {
        let v = NSMenuItem(title: titolo, action: azione, keyEquivalent: tasto)
        v.target = self
        if let s = stato { v.state = s ? .on : .off }
        if azione == nil { v.isEnabled = false }
        return v
    }

    private func costruisciMenu() {
        let m = NSMenu()
        m.autoenablesItems = false
        m.addItem(voce(riepilogo, nil))
        if !permesso { m.addItem(voce("Allow IANUS…", #selector(azioneAutorizza))) }
        // un sottomenu puo' stare sotto una sola voce: lo stacco da quella del menu precedente
        voceTrovati?.submenu = nil
        let vt = NSMenuItem(title: "Items found", action: nil, keyEquivalent: "")
        vt.submenu = menuTrovati
        voceTrovati = vt
        m.addItem(vt)
        m.addItem(.separator())
        m.addItem(voce("Open the IANUS window", #selector(azioneApri)))
        m.addItem(voce("Mask the active field   ⌃⌥M", #selector(azioneMaschera)))
        m.addItem(voce("Check a file…", #selector(azioneFile)))
        m.addItem(voce("Protect selected word   ⌃⌥A", #selector(azioneProteggi)))
        m.addItem(voce("Run benchmark (test cases)…", #selector(azioneBenchmark)))
        m.addItem(.separator())
        let livelli = NSMenu()
        for (l, t) in TestiIanus.livelli.map({ ($0.0, "\($0.0) · \($0.1)") }) {
            let v = voce(t, #selector(azioneLivello(_:)), stato: servizio.imp.livello == l)
            v.tag = l
            livelli.addItem(v)
        }
        let vl = NSMenuItem(title: "Level", action: nil, keyEquivalent: "")
        vl.submenu = livelli
        m.addItem(vl)
        m.addItem(voce("IANUS on (click the shield)", #selector(azioneAttivo), stato: attivo))
        m.addItem(voce("Highlight words as you type", #selector(azioneEvidenzia), stato: evidenziatore != nil))
        m.addItem(voce("Guard in AI apps", #selector(azioneGuardia), stato: servizio.imp.guardia))
        m.addItem(voce("Show the IANUS control on the desktop", #selector(azioneMascotte), stato: mascotte != nil))
        m.addItem(voce("Apple Intelligence: flag unknown names", #selector(azioneAI), stato: servizio.imp.appleIntelligence))
        m.addItem(.separator())
        m.addItem(voce("Delete placeholders", #selector(azioneAzzera)))
        m.addItem(voce("Copy support information   ⌃⌥D", #selector(azioneDiagnostica)))
        m.addItem(voce("Quit IANUS", #selector(azioneEsci), tasto: "q"))
        statusItem?.menu = m
        mascotte?.menu = m
    }

    private func aggiornaMenuTrovati(_ testo: String) {
        menuTrovati.removeAllItems()
        let anteprima = servizio.anteprima(testo)
        var visti = Set<String>()
        for t in trovati where !visti.contains(t.testo) {
            visti.insert(t.testo)
            let dopo = anteprima[t.testo].map { "  →  " + $0 } ?? ""
            // ogni dato ha un sottomenu per lasciarlo sempre visibile
            let v = NSMenuItem(title: (Controllore.etichette[t.categoria] ?? "") + " · " + String(t.testo.prefix(40)) + dopo,
                               action: nil, keyEquivalent: "")
            let sotto = NSMenu()
            let consenti = NSMenuItem(title: "Never mask “\(String(t.testo.prefix(40)))”", action: #selector(azioneConsenti(_:)), keyEquivalent: "")
            consenti.target = self
            consenti.representedObject = t.testo
            sotto.addItem(consenti)
            v.submenu = sotto
            menuTrovati.addItem(v)
            if visti.count >= 25 { break }
        }
        for n in Set(sospetti.map { $0.testo }).union(nomiAI).sorted().prefix(10) {
            menuTrovati.addItem(voce("? to check · " + String(n.prefix(40)), nil))
        }
        if let prima = statusItem?.menu?.items.first { prima.title = riepilogo }
    }

    @objc private func azioneApri() { apriFinestra() }
    @objc private func azioneProteggi() {
        // dal menu la selezione si legge dall'app che era in primo piano
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.proteggiSelezione() }
    }
    @objc private func azioneFile() { apriFile += 1; apriFinestra() }
    @objc private func azioneMaschera() { mascheraCampo() }
    @objc private func azioneRimetti() { rimettiAppunti() }
    @objc private func azioneLivello(_ v: NSMenuItem) { impostaLivello(v.tag) }
    @objc private func azioneAttivo() { cambiaAttivo() }
    @objc private func azioneEvidenzia() { impostaEvidenzia(evidenziatore == nil) }
    @objc private func azioneGuardia() { impostaGuardia(!servizio.imp.guardia) }
    @objc private func azioneMascotte() { impostaMascotte(mascotte == nil) }
    @objc private func azioneBenchmark() { eseguiBenchmark() }

    /// Runs the built-in test cases on the real Mac engine, with a test dictionary (not yours) and the default categories.
    private func eseguiBenchmark() {
        let imp = servizio.imp
        let soglia = imp.sogliaFuzzy, fasce = imp.fasce, dettaglio = imp.dettaglio, segnala = imp.segnalaNomi
        lampeggia("Running the benchmark…", secondi: 1.2)
        DispatchQueue.global(qos: .userInitiated).async {
            let mie = Benchmark.voci(["aziende"]).map { Voce(nome: $0.nome, categoria: "AZIENDA", varianti: $0.varianti) }
                + Benchmark.voci(["materiePrime"]).map { Voce(nome: $0.nome, categoria: "MATERIA_PRIMA", varianti: $0.varianti) }
            let m = Controllore(voci: mie + Dizionari.voci(pubblici: true), soglia: soglia,
                                marchi: Dizionari.marchi(),
                                prodotti: Dizionari.tabella("prodotti", chiave: "nome"),
                                sigle: Dizionari.tabella("sigle", chiave: "sigla"),
                                codici: Benchmark.dati?.dizionario["codici"] ?? [],
                                paroleComuni: segnala ? Dizionari.paroleComuni() : [])
            m.fasce = fasce
            m.dettaglio = dettaglio
            let attive = Set(Impostazioni.categorieTutte.filter { $0 != "NOME" })
            let primaQuotidiano = DatiPersonali.quotidiano
            DatiPersonali.quotidiano = true   // riconoscimento automatico acceso, come chiede il benchmark
            let esiti = Benchmark.esegui(["mac"]) { c in
                var stato = StatoSegnaposto()
                return m.maschera(c.testo, attive: attive, stato: &stato, livello: 2)
            }
            DatiPersonali.quotidiano = primaQuotidiano
            let scudo = ProvaScudo.esegui()
            let rapporto = Benchmark.rapporto("Mac", esiti)
                + "\n\nKeystroke shield: \(scudo.0)/\(scudo.1)\n" + scudo.2.joined(separator: "\n")
            DispatchQueue.main.async {
                let a = NSAlert()
                a.window.sharingType = Riservatezza.condivisione
                a.messageText = "Benchmark · Mac: " + Benchmark.titolo(esiti) + " · Shield: \(scudo.0)/\(scudo.1)"
                let errati = esiti.filter { !$0.ok }
                let tuttoBene = errati.isEmpty && scudo.2.isEmpty
                a.informativeText = tuttoBene ? "Every test case was masked as expected, and no protected word reached the field while typing."
                    : "Failed: " + (errati.map { "#\($0.caso.id)" } + (scudo.2.isEmpty ? [] : ["shield"])).joined(separator: ", ")
                    + "\n\nCopy the report and paste it to Claude to see the details. It contains only the built-in test sentences."
                a.addButton(withTitle: "Copy report")
                a.addButton(withTitle: "OK")
                NSApp.activate(ignoringOtherApps: true)
                if a.runModal() == .alertFirstButtonReturn {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(rapporto, forType: .string)
                }
            }
        }
    }

    /// "Never mask": la parola resta visibile da ora in poi (si annulla nella scheda dizionari, "Never mask").
    @objc private func azioneConsenti(_ v: NSMenuItem) {
        guard let t = v.representedObject as? String else { return }
        var c = servizio.imp.paroleConsentite
        if !c.contains(where: { Testo.normalizza($0) == Testo.normalizza(t) }) { c.append(t) }
        servizio.imp.paroleConsentite = c
        servizio.ricarica()
        ultimoTesto = nil
        lampeggia("“\(t.prefix(20))” stays visible", secondi: 1.6)
    }
    @objc private func azioneAI() { servizio.imp.appleIntelligence.toggle(); nomiAI = []; costruisciMenu() }
    @objc private func azioneAzzera() {
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "Delete all placeholders?"
        a.informativeText = "Replies you already received can no longer be restored to the real values."
        a.addButton(withTitle: "Delete")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { ArchivioSegnaposto.azzera() }
    }
    @objc private func azioneEsci() { NSApp.terminate(nil) }
    @objc private func azioneAutorizza() { Permesso.chiedi(); apriImpostazioniPermesso(); mostraAutorizza() }

    /// Cosa vede Ianus adesso (niente testo dell'utente: solo tipi e numeri).
    func diagnostica() -> String {
        var r: [String] = []
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        r.append("Ianus Swift \(v) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        r.append("path: \(Bundle.main.bundlePath)")
        r.append("permission: \(AX.autorizzato() ? "yes" : "NO") · on: \(attivo ? "yes" : "no") · engine: \(servizio.motore == nil ? "not ready" : "ready")")
        r.append("highlighting: \(evidenziatore == nil ? "off" : "on") · guard: \(guardia.avviata ? "running" : "NOT running")")
        r.append("frontmost app: \(AX.bundleAttivo)")
        let b = AX.bundleAttivo
        r.append("app setting: \(servizio.imp.modo(per: b)) · blocked: \(Impostazioni.vietata(b) ? "yes" : "no") · level \(servizio.imp.livello) · secure input: \(AX.inserimentoProtetto ? "ON" : "off")")
        if let el = AX.elementoAttivo() {
            let ruolo = AX.stringa(el, kAXRoleAttribute as String) ?? "?"
            let sotto = AX.stringa(el, kAXSubroleAttribute as String) ?? "-"
            r.append("focused element: \(ruolo) / \(sotto)")
            let valore = AX.attributo(el, kAXValueAttribute as String)
            r.append("AXValue: \(valore == nil ? "none" : String(describing: type(of: valore!))) · length \((valore as? String)?.count ?? -1)")
            r.append("AXNumberOfCharacters: \(String(describing: AX.attributo(el, "AXNumberOfCharacters")))")
            r.append("field frame: \(AX.cornice(el).map { "\($0)" } ?? "none")")
            r.append("bounds of first 3 characters: \(AX.riquadro(el, 0, 3).map { "\($0)" } ?? "none")")
            r.append("selected range: \(AX.attributo(el, kAXSelectedTextRangeAttribute as String) == nil ? "none" : "yes")")
            var catena: [String] = []
            var cur = el
            for _ in 0..<6 {
                guard let p = AX.elemento(AX.attributo(cur, kAXParentAttribute as String)) else { break }
                cur = p
                catena.append(AX.stringa(cur, kAXRoleAttribute as String) ?? "?")
            }
            r.append("parents: " + catena.joined(separator: " > "))
            var figli: [String] = []
            if let f = AX.attributo(el, kAXChildrenAttribute as String) as? [AXUIElement] {
                figli = f.prefix(6).map { AX.stringa($0, kAXRoleAttribute as String) ?? "?" }
            }
            r.append("children: " + (figli.isEmpty ? "none" : figli.joined(separator: ", ")))
        } else {
            r.append("focused element: none")
        }
        if let c = AX.campoAttivo() {
            r.append("field read: \(c.1.count) characters · items found \(servizio.trovati(c.1).count) · boxes drawn \(ultimiRiquadri)")
        } else {
            r.append("field read: NO (IANUS does not recognize this element as a text box)")
        }
        return r.joined(separator: "\n")
    }

    @objc func azioneDiagnostica() {
        let t = diagnostica()
        Appunti.scrivi(t)
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "Information copied to the clipboard"
        a.informativeText = "Paste it into the chat with the assistant.\n\n" + t
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}


/// "Protect with IANUS" nel menu Servizi del Mac (tasto destro su un testo selezionato, in qualsiasi app).
final class ServizioMac: NSObject {
    weak var coordinatore: Coordinatore?

    @objc func proteggiConIanus(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let t = pboard.string(forType: .string), !t.spazi.isEmpty else { return }
        DispatchQueue.main.async { self.coordinatore?.proteggiTesto(t) }
    }
}

// MARK: - Benchmark (100 test cases; generated by bench/fai_swift.py - do not edit by hand)

/// The same 100 fixed test sentences on Mac and iPhone. Nothing is saved: the texts are built in,
/// the masking state lives only for the run, and the report contains only these test sentences.
enum Benchmark {
    struct Caso: Codable { let id: Int; let motore: String; let gruppo: String; let testo: String; let si: [String]; let no: [String] }
    struct Dati: Codable { let versione: Int; let dizionario: [String: [String]]; let casi: [Caso] }
    struct Esito {
        let caso: Caso
        let mascherato: String
        let mancati: [String]
        let toccati: [String]
        var ok: Bool { return mancati.isEmpty && toccati.isEmpty }
    }

    static let dati: Dati? = try? JSONDecoder().decode(Dati.self, from: Data(json.utf8))

    /// Words of the test dictionary ("Termoplast Srl|Termoplast" = name + variants).
    static func voci(_ chiavi: [String]) -> [VocePersonale] {
        return chiavi.flatMap { dati?.dizionario[$0] ?? [] }.map { s in
            let p = s.components(separatedBy: "|")
            return VocePersonale(nome: p[0], varianti: Array(p.dropFirst()))
        }
    }

    static func presente(_ s: String, in t: String) -> Bool {
        let p = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: s) + "(?![\\p{L}\\p{N}])"
        return t.range(of: p, options: .regularExpression) != nil
    }

    /// Runs the cases of the given engines; `maschera` returns the masked text of one case.
    static func esegui(_ motori: Set<String>, maschera: (Caso) -> String) -> [Esito] {
        return (dati?.casi ?? []).filter { motori.contains($0.motore) }.map { c in
            let m = maschera(c)
            return Esito(caso: c, mascherato: m, mancati: c.si.filter { presente($0, in: m) },
                         toccati: c.no.filter { !presente($0, in: m) })
        }
    }

    static func titolo(_ e: [Esito]) -> String {
        return "\(e.filter { $0.ok }.count)/\(e.count) cases passed"
    }

    /// Text report: score per group, then every failed case.
    static func rapporto(_ nome: String, _ e: [Esito]) -> String {
        var r = "Ianus benchmark v\(dati?.versione ?? 0) · \(nome)\n\(titolo(e))\n\n"
        var gruppi: [String] = []
        for x in e where !gruppi.contains(x.caso.gruppo) { gruppi.append(x.caso.gruppo) }
        for g in gruppi {
            let d = e.filter { $0.caso.gruppo == g }
            r += "\(g): \(d.filter { $0.ok }.count)/\(d.count)\n"
        }
        let errati = e.filter { !$0.ok }
        if !errati.isEmpty { r += "\nFailed cases:\n" }
        for x in errati {
            r += "#\(x.caso.id) \(x.caso.testo)\n   -> \(x.mascherato)\n"
            if !x.mancati.isEmpty { r += "   not masked: \(x.mancati.joined(separator: " | "))\n" }
            if !x.toccati.isEmpty { r += "   masked by mistake: \(x.toccati.joined(separator: " | "))\n" }
        }
        return r
    }

    static let json = #"""
{"versione":2,"dizionario":{"aziende":["Veltra","Termoplast Srl|Termoplast","Chimica Adriatica"],"materiePrime":["Resina XR-77"],"persone":["Giulia Rossi"],"luoghi":["Via dei Tigli 4"],"altre":["Progetto Aurora","Zeta-9","347 555 0199"],"codici":["PRJ-####"]},"casi":[{"id":1,"motore":"mac","gruppo":"Chemistry","testo":"Formula: Epikote 828 100 parti, Aradur 3486 32 parti.","si":["Epikote 828","Aradur 3486","100 parti","32 parti"],"no":[]},{"id":2,"motore":"mac","gruppo":"Chemistry","testo":"Aggiungere Byk-310 allo 0,3% e Aerosil R972 al 2%.","si":["Byk-310","Aerosil R972","0,3%","2%"],"no":[]},{"id":3,"motore":"mac","gruppo":"Chemistry","testo":"Solvente: Dowanol PM 15 phr.","si":["Dowanol PM","15 phr"],"no":[]},{"id":4,"motore":"mac","gruppo":"Chemistry","testo":"DGEBA (CAS 1675-54-3) con IPDA (CAS 2855-13-2).","si":["1675-54-3","2855-13-2"],"no":["DGEBA","IPDA"]},{"id":5,"motore":"mac","gruppo":"Chemistry","testo":"Setalux 1767\t55,0\nDesmodur N75\t20,5\nByk-333\t0,5","si":["Setalux 1767","Desmodur N75","Byk-333","55,0","20,5","0,5"],"no":[]},{"id":6,"motore":"mac","gruppo":"Chemistry","testo":"Epikote 828;100\nAradur 42;32\nDynasylan GLYMO;1,5","si":["Epikote 828","Aradur 42","Dynasylan GLYMO","100","32","1,5"],"no":[]},{"id":7,"motore":"mac","gruppo":"Chemistry","testo":"For the new primer use Bayhydur 3100 at 12 wt% and Tinuvin 1130 at 2 wt%.","si":["Bayhydur 3100","12 wt%","Tinuvin 1130","2 wt%"],"no":[]},{"id":8,"motore":"mac","gruppo":"Chemistry","testo":"Carica: TiO2 20 %, Al(OH)3 30 %, catalizzatore DBTL 0,05 %.","si":["20 %","30 %","0,05 %"],"no":["TiO2","Al(OH)3","DBTL"]},{"id":9,"motore":"mac","gruppo":"Chemistry","testo":"- Setalux 1767: 60 %\n- Desmodur N3390: 25 %\n- Tinuvin 292: 1 %","si":["Setalux 1767","Desmodur N3390","Tinuvin 292","60 %","25 %","1 %"],"no":[]},{"id":10,"motore":"mac","gruppo":"Chemistry","testo":"Offerta Evonik: Dynasylan GLYMO a 14,50 €/kg.","si":["Evonik","Dynasylan GLYMO","14,50 €/kg"],"no":[]},{"id":11,"motore":"mac","gruppo":"Chemistry","testo":"Il fornitore BASF propone Joncryl 587 in alternativa a Hexion.","si":["BASF","Joncryl 587","Hexion"],"no":[]},{"id":12,"motore":"mac","gruppo":"Chemistry","testo":"Catalizzatore: dibutilstagno dilaurato 0,1 parti.","si":["0,1 parti"],"no":["dibutilstagno dilaurato"]},{"id":13,"motore":"mac","gruppo":"Chemistry","testo":"Usiamo Kronos 2310 15 % e Tinuvin 292 1 %.","si":["Kronos 2310","15 %","Tinuvin 292","1 %"],"no":[]},{"id":14,"motore":"mac","gruppo":"Chemistry","testo":"Indurire a 150 °C per 30 minuti, poi post-cura a 180 °C.","si":["150 °C","180 °C"],"no":[]},{"id":15,"motore":"mac","gruppo":"Chemistry","testo":"Viscosità 1200 mPa·s, Tg 135 °C.","si":["1200 mPa·s","135 °C"],"no":[]},{"id":16,"motore":"mac","gruppo":"Chemistry","testo":"Isocianato HDI trimero con NCO 21,8%.","si":["21,8%"],"no":["HDI"]},{"id":17,"motore":"mac","gruppo":"Chemistry","testo":"Il CAS 25068-38-6 è la resina base.","si":["25068-38-6"],"no":[]},{"id":18,"motore":"mac","gruppo":"Chemistry","testo":"Additivo antischiuma Byk-A530 0,2 parti, disperdente Disperbyk 2010 1,2 parti.","si":["Byk-A530","Disperbyk 2010","0,2 parti","1,2 parti"],"no":[]},{"id":19,"motore":"mac","gruppo":"Chemistry","testo":"Acetato di butile 24 kg, xilene 10 kg.","si":["24 kg","10 kg"],"no":["Acetato di butile","xilene"]},{"id":20,"motore":"mac","gruppo":"Chemistry","testo":"Prezzo concordato 9,20 EUR/kg per 5 t.","si":["9,20 EUR/kg"],"no":[]},{"id":21,"motore":"mac","gruppo":"Chemistry","testo":"Silano Silquest A-174 0,8 phr per l'adesione.","si":["Silquest A-174","0,8 phr"],"no":[]},{"id":22,"motore":"mac","gruppo":"Chemistry","testo":"Elvax 150 100, Luperox TBEC 1,5.","si":["Elvax 150","Luperox TBEC","1,5"],"no":[]},{"id":23,"motore":"mac","gruppo":"Chemistry","testo":"Resina XR-77 al 40 % con Veltra come cliente.","si":["Resina XR-77","40 %","Veltra"],"no":[]},{"id":24,"motore":"mac","gruppo":"Chemistry","testo":"Il cliente Termoplast ha chiesto un campione.","si":["Termoplast"],"no":[]},{"id":25,"motore":"mac","gruppo":"Chemistry","testo":"Chimica Adriatica consegna il Dowanol PM venerdì.","si":["Chimica Adriatica","Dowanol PM"],"no":["venerdì"]},{"id":26,"motore":"mac","gruppo":"Chemistry","testo":"Progetto PRJ-2041: nuova vernice classe H.","si":["PRJ-2041"],"no":["classe H"]},{"id":27,"motore":"mac","gruppo":"Chemistry","testo":"Veltra e Termoplast Srl usano lo stesso indurente.","si":["Veltra","Termoplast Srl"],"no":[]},{"id":28,"motore":"mac","gruppo":"Chemistry","testo":"Usare Aerosil 200 al posto di Aerosil R972.","si":["Aerosil 200","Aerosil R972"],"no":[]},{"id":29,"motore":"mac","gruppo":"Chemistry","testo":"Epossidica bisfenolo A 70 parti, anidride metiltetraidroftalica 85 parti.","si":["70 parti","85 parti"],"no":[]},{"id":30,"motore":"mac","gruppo":"Chemistry","testo":"Scheda: Omyacarb 2 35 phr, Vinnapas EP 400 100 phr.","si":["Omyacarb 2","Vinnapas EP 400","35 phr","100 phr"],"no":[]},{"id":31,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Riunione spostata a martedì alle 10, il 30% del budget va alla formazione.","si":[],"no":["martedì","10","30%"]},{"id":32,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Lotto 2024-11-07, rev. 3.2, norma IEC 60034-18-41.","si":[],"no":["2024-11-07","3.2","IEC 60034-18-41"]},{"id":33,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Il BA del progetto è pronto, PP. 12-14 del manuale.","si":[],"no":["BA","PP","12-14"]},{"id":34,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Presenze corso sicurezza: Produzione 34, Qualità 8.","si":[],"no":["Produzione","34","Qualità","8"]},{"id":35,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Ho bevuto 2 caffè e camminato 5 km.","si":[],"no":["2 caffè","5 km"]},{"id":36,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Le prove saranno ripetute la prossima settimana in laboratorio.","si":[],"no":["prove","settimana","laboratorio"]},{"id":37,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Allego il verbale della riunione di ieri con le azioni.","si":[],"no":["verbale","riunione","azioni"]},{"id":38,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Veltramente parlando, il veltro è pronto.","si":[],"no":["Veltramente","veltro"]},{"id":39,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Windows 11 e Office 365 vanno aggiornati.","si":[],"no":["Windows 11","Office 365"]},{"id":40,"motore":"mac","gruppo":"Chemistry - must not touch","testo":"Il treno delle 8:15 arriva al binario 3.","si":[],"no":["8:15","binario 3"]},{"id":41,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Scrivimi a marco.bianchi@example.com","si":["marco.bianchi@example.com"],"no":[]},{"id":42,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Il mio cellulare è 333 123 4567","si":["333 123 4567"],"no":[]},{"id":43,"motore":"mac","gruppo":"Personal data (Mac)","testo":"IBAN IT60 X054 2811 1010 0000 0123 456","si":["IT60 X054 2811 1010 0000 0123 456"],"no":[]},{"id":44,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Codice fiscale RSSMRA85T10A562S","si":["RSSMRA85T10A562S"],"no":[]},{"id":45,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Partita IVA 01234567897 per la fattura.","si":["01234567897"],"no":[]},{"id":46,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Contatta Marco Bianchi per il campione.","si":["Marco Bianchi"],"no":[]},{"id":47,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Password: Gatto77!","si":["Gatto77!"],"no":[]},{"id":48,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Carta 4111 1111 1111 1111 scadenza 12/27","si":["4111 1111 1111 1111"],"no":[]},{"id":49,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Ho visto Marco ieri in reparto.","si":[],"no":["Marco","reparto"]},{"id":50,"motore":"mac","gruppo":"Personal data (Mac)","testo":"Fai login con Google e poi apri il file.","si":[],"no":["login","Google","file"]},{"id":51,"motore":"diz","gruppo":"Dictionary only","testo":"Domani chiamo Veltra per l'ordine.","si":["Veltra"],"no":["Domani","ordine"]},{"id":52,"motore":"diz","gruppo":"Dictionary only","testo":"VELTRA ha confermato.","si":["VELTRA"],"no":[]},{"id":53,"motore":"diz","gruppo":"Dictionary only","testo":"veltra ha confermato.","si":["veltra"],"no":[]},{"id":54,"motore":"diz","gruppo":"Dictionary only","testo":"Mail da Veltra: ok.","si":["Veltra"],"no":[]},{"id":55,"motore":"diz","gruppo":"Dictionary only","testo":"(Veltra) e \"Veltra\".","si":["Veltra"],"no":[]},{"id":56,"motore":"diz","gruppo":"Dictionary only","testo":"Veltramente non c'entra.","si":[],"no":["Veltramente"]},{"id":57,"motore":"diz","gruppo":"Dictionary only","testo":"Il cliente Termoplast Srl paga a 60 giorni.","si":["Termoplast Srl"],"no":["60 giorni"]},{"id":58,"motore":"diz","gruppo":"Dictionary only","testo":"Sentito Termoplast stamattina.","si":["Termoplast"],"no":[]},{"id":59,"motore":"diz","gruppo":"Dictionary only","testo":"Chimica  Adriatica manda il listino.","si":["Chimica  Adriatica"],"no":[]},{"id":60,"motore":"diz","gruppo":"Dictionary only","testo":"Chimica Adriatica\nmanda il listino.","si":["Chimica Adriatica"],"no":[]},{"id":61,"motore":"diz","gruppo":"Dictionary only","testo":"La Resina XR-77 arriva lunedì.","si":["Resina XR-77"],"no":["lunedì"]},{"id":62,"motore":"diz","gruppo":"Dictionary only","testo":"Cena con Giulia Rossi stasera.","si":["Giulia Rossi"],"no":["stasera"]},{"id":63,"motore":"diz","gruppo":"Dictionary only","testo":"Abito in Via dei Tigli 4 da un anno.","si":["Via dei Tigli 4"],"no":[]},{"id":64,"motore":"diz","gruppo":"Dictionary only","testo":"Il Progetto Aurora parte a marzo.","si":["Progetto Aurora"],"no":["marzo"]},{"id":65,"motore":"diz","gruppo":"Dictionary only","testo":"Codice interno Zeta-9 approvato.","si":["Zeta-9"],"no":["approvato"]},{"id":66,"motore":"diz","gruppo":"Dictionary only","testo":"Chiamami al 347 555 0199.","si":["347 555 0199"],"no":[]},{"id":67,"motore":"diz","gruppo":"Dictionary only","testo":"Veltra, Termoplast e Chimica Adriatica alla fiera.","si":["Veltra","Termoplast","Chimica Adriatica"],"no":["fiera"]},{"id":68,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Ho visto Marco Bianchi in via Roma 12.","si":[],"no":["Marco Bianchi","via Roma 12"]},{"id":69,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Scrivimi a marco.bianchi@example.com","si":[],"no":["marco.bianchi@example.com"]},{"id":70,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Il mio numero è 333 123 4567","si":[],"no":["333 123 4567"]},{"id":71,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Usiamo Epikote 828 al 40 %.","si":[],"no":["Epikote 828","40 %"]},{"id":72,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Ciao Giulia, come va?","si":[],"no":["Giulia"]},{"id":73,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Rossi ha vinto la gara.","si":[],"no":["Rossi"]},{"id":74,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Aurora boreale stupenda.","si":[],"no":["Aurora"]},{"id":75,"motore":"diz","gruppo":"Dictionary only - must not touch","testo":"Zeta e 9 sono due parole.","si":[],"no":["Zeta","9"]},{"id":76,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Scrivimi a anna.verdi@example.org","si":["anna.verdi@example.org"],"no":[]},{"id":77,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Chiamami al 333 123 4567","si":["333 123 4567"],"no":[]},{"id":78,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Il fisso è +39 0481 123456","si":["+39 0481 123456"],"no":[]},{"id":79,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"IBAN IT60 X054 2811 1010 0000 0123 456","si":["IT60 X054 2811 1010 0000 0123 456"],"no":[]},{"id":80,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Il mio codice fiscale è RSSMRA85T10A562S","si":["RSSMRA85T10A562S"],"no":[]},{"id":81,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"La password è Gatto77!","si":["Gatto77!"],"no":[]},{"id":82,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"pin: 4821","si":["4821"],"no":[]},{"id":83,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Abito in via Roma 12, 20121 Milano","si":["via Roma 12"],"no":[]},{"id":84,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Il mio collega Marco Bianchi arriva alle 9.","si":["Marco Bianchi"],"no":["9"]},{"id":85,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"My email is john.smith@example.com","si":["john.smith@example.com"],"no":[]},{"id":86,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Call me on +44 7911 123456","si":["+44 7911 123456"],"no":[]},{"id":87,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Carta 4111 1111 1111 1111","si":["4111 1111 1111 1111"],"no":[]},{"id":88,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Cena con Giulia Rossi stasera.","si":["Giulia Rossi"],"no":["stasera"]},{"id":89,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Veltra ha mandato l'ordine.","si":["Veltra"],"no":[]},{"id":90,"motore":"auto","gruppo":"Automatic detection (iPhone)","testo":"Passaporto YA1234567 in scadenza.","si":["YA1234567"],"no":[]},{"id":91,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Ciao, ho visto Marco ieri in via Roma.","si":[],"no":["Marco","via Roma"]},{"id":92,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Ci vediamo con Giulia alle 8.","si":[],"no":["Giulia","8"]},{"id":93,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Fai login con Google e poi pass the salt.","si":[],"no":["login","Google","pass"]},{"id":94,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Ho comprato 3 pizze e 2 birre per 25 euro.","si":[],"no":["3 pizze","2 birre","25 euro"]},{"id":95,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"La riunione è alle 10:30 in sala 2.","si":[],"no":["10:30","sala 2"]},{"id":96,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Il 25 dicembre è Natale.","si":[],"no":["25 dicembre","Natale"]},{"id":97,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Ho corso 10 km in 52 minuti.","si":[],"no":["10 km","52 minuti"]},{"id":98,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Rosa è il mio colore preferito.","si":[],"no":["Rosa"]},{"id":99,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Vado a Milano con il treno delle 7.","si":[],"no":["Milano","7"]},{"id":100,"motore":"auto","gruppo":"Automatic detection (iPhone) - must not touch","testo":"Il codice sconto è ESTATE20.","si":[],"no":["ESTATE20"]}]}
"""#
}
