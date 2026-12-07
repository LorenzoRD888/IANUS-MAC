import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct VistaImpostazioni: View {
    @EnvironmentObject var servizio: Servizio
    @EnvironmentObject var coordinatore: Coordinatore
    @ObservedObject private var imp = Servizio.condiviso.imp
    @State private var categorie = Set<String>()
    @State private var fasce = true
    @State private var dettaglio = "preciso"
    @State private var stile = "quadre"
    @State private var codici = ""
    @State private var guardia = true
    @State private var evidenzia = true
    @State private var mascotte = true
    @State private var ai = true
    @State private var sostituisci = true
    @State private var rigorosa = true
    @State private var scudoTasti = true
    @State private var scadenza = 30
    @State private var fileVault = "checking…"
    @State private var quanti = 0
    @State private var soloMemoria = false
    @State private var salvaCifrato = false
    @State private var trovatiVecchi = false
    @State private var pubblici = true
    @State private var inVideo = Riservatezza.visibileNeiVideo
    @State private var caricato = false

    private let nomiCategorie: [(String, String)] = TestiIanus.categorie + [("NOME", "Possible names too (yellow)")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Carta("Appearance") {
                    Picker("", selection: Binding(get: { imp.aspetto }, set: { imp.aspetto = $0 })) {
                        Text("Light").tag("chiaro")
                        Text("Dark").tag("scuro")
                        Text("Same as the Mac").tag("sistema")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Carta("Level") {
                    Picker("", selection: Binding(get: { imp.livello }, set: { coordinatore.impostaLivello($0) })) {
                        ForEach(TestiIanus.livelli, id: \.0) { l in Text("\(l.0) · \(l.1)").tag(l.0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(TestiIanus.livelli, id: \.0) { l in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(l.0)").font(.caption.weight(.bold))
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(l.0 == imp.livello ? Color.accentColor : Color.secondary.opacity(0.2)))
                                    .foregroundStyle(l.0 == imp.livello ? Color.white : Color.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.1).fontWeight(.semibold)
                                    Text(l.2).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(.top, 6)
                    if imp.livello >= 2 {
                        Picker("Placeholder style", selection: $stile) {
                            Text("[COMPANY_1]  (recommended)").tag("quadre")
                            Text("«COMPANY_1»").tag("caporali")
                            Text("COMPANY_1  (no brackets)").tag("nudo")
                        }
                        .onChange(of: stile) { _, v in servizio.imp.stileSegnaposto = v; servizio.ricarica() }
                        if stile == "nudo" {
                            Text("Without brackets the AI may rewrite a placeholder (e.g. “Company 1”): restoring the real names is less reliable.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if imp.livello == 3 {
                        Toggle("Quantities as ranges ([10–20 % #1] instead of [QTY_1])", isOn: $fasce)
                            .onChange(of: fasce) { _, v in servizio.imp.fasce = v; servizio.ricarica() }
                        Picker("Family", selection: $dettaglio) {
                            Text("precise (liquid bisphenol A epoxy resin)").tag("preciso")
                            Text("broad (epoxy resin)").tag("largo")
                        }
                        .onChange(of: dettaglio) { _, v in servizio.imp.dettaglio = v; servizio.ricarica() }
                    }
                }

                Carta("What to mask") {
                    VStack(alignment: .leading, spacing: 10) {
                    Text("IANUS masks only what you put in “Dictionaries”: your companies, raw materials, codes and projects. Nothing else is touched unless you turn on automatic detection.")
                        .font(.caption).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Also detect automatically (chemicals, known companies, IBAN, phones…)", isOn: Binding(
                        get: { imp.automatico }, set: { imp.automatico = $0; servizio.ricarica() }))
                    if imp.automatico {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)]) {
                        ForEach(nomiCategorie, id: \.0) { c in
                            Toggle(c.1, isOn: Binding(
                                get: { categorie.contains(c.0) },
                                set: { si in
                                    if si { categorie.insert(c.0) } else { categorie.remove(c.0) }
                                    servizio.imp.categorie = Impostazioni.categorieTutte.filter { categorie.contains($0) }
                                }))
                        }
                    }
                    Toggle("Also use the public lists (72,000 substances, 550 brands, chemical companies)", isOn: $pubblici)
                        .onChange(of: pubblici) { _, v in servizio.imp.dizionariPubblici = v; servizio.ricarica() }
                    }
                    }
                }

                Carta("While you type in other apps") {
                    VStack(alignment: .leading) {
                        Toggle("Highlight sensitive words (colored boxes)", isOn: $evidenzia)
                            .onChange(of: evidenzia) { _, v in coordinatore.impostaEvidenzia(v) }
                        Toggle("Levels 2 and 3: in AI apps, replace sensitive data automatically when you stop typing",
                               isOn: $sostituisci)
                            .onChange(of: sostituisci) { _, v in servizio.imp.sostituisciAuto = v }
                        Toggle("Strict mode in AI apps (recommended): replaces as soon as you finish a word and also covers names to check",
                               isOn: $rigorosa)
                            .onChange(of: rigorosa) { _, v in servizio.imp.rigorosa = v }
                        Toggle("Keystroke shield (levels 2 and 3, recommended): words from your dictionary reach AI chats already masked, never letter by letter – not even if you type and delete them",
                               isOn: $scudoTasti)
                            .onChange(of: scudoTasti) { _, v in servizio.imp.scudoTasti = v }
                        Toggle("Guard: in AI apps and websites, check ⌘V, Return and the send button", isOn: $guardia)
                            .onChange(of: guardia) { _, v in coordinatore.impostaGuardia(v) }
                        Toggle("IANUS Sentinel on the desktop", isOn: $mascotte)
                            .onChange(of: mascotte) { _, v in coordinatore.impostaMascotte(v) }
                        HStack {
                            Image(systemName: coordinatore.permesso ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .foregroundColor(coordinatore.permesso ? .green : .red)
                            Text(coordinatore.permesso ? "Accessibility permission granted" : "Accessibility permission missing")
                            Spacer()
                            if !coordinatore.permesso { Button("Open Settings") { coordinatore.apriImpostazioniPermesso() } }
                        }
                    }
                }

                Carta("Security of your data") {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Save my dictionaries and placeholders on this Mac (encrypted)",
                               isOn: Binding(get: { salvaCifrato }, set: { cambiaSalvataggio($0) }))
                        if salvaCifrato {
                            Label("Saved encrypted (AES-256). The key is in this Mac's Keychain.",
                                  systemImage: "lock.fill")
                        } else {
                            Label("Nothing is saved: your dictionaries and placeholders are kept only while IANUS is open. Turn this on to keep them; macOS will then ask once to let IANUS use the Keychain (choose \u{201C}Always Allow\u{201D}).",
                                  systemImage: "memorychip")
                                .fixedSize(horizontal: false, vertical: true)
                            if trovatiVecchi {
                                Label("Encrypted data from an earlier session is on this Mac. Turn saving on to load it.",
                                      systemImage: "info.circle").foregroundColor(.orange)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Toggle("Show IANUS in screen recordings and screen sharing (for demos)", isOn: Binding(
                            get: { inVideo }, set: { inVideo = $0; Riservatezza.mostraNeiVideo($0) }))
                        Text(inVideo ? "On: anyone watching your recording or shared screen can see the IANUS window, including real values. Turns off by itself when you quit IANUS."
                             : "Off: the IANUS window, alerts and Sentinel do not appear in screen recordings, screenshots or Zoom/Teams sharing.")
                            .font(.caption).foregroundColor(inVideo ? .orange : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Label("Excluded from Time Machine backups. Clipboard stays on this Mac (never sent to iPhone or iPad).",
                              systemImage: "externaldrive.badge.xmark")
                        HStack {
                            Label("FileVault (disk encryption): " + fileVault,
                                  systemImage: fileVault == "on" ? "checkmark.shield.fill" : "exclamationmark.shield")
                                .foregroundColor(fileVault == "OFF" ? .red : .primary)
                            Spacer()
                            if fileVault == "OFF" {
                                Button("Turn on FileVault") {
                                    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?FileVault") {
                                        NSWorkspace.shared.open(u)
                                    }
                                }
                            }
                        }
                        if salvaCifrato {
                        Toggle("Do not save the placeholder table: keep it in memory only and delete it when I quit IANUS",
                               isOn: $soloMemoria)
                            .onChange(of: soloMemoria) { _, v in
                                servizio.imp.tabellaSoloInMemoria = v
                                ArchivioSegnaposto.soloMemoria = v
                                if v { Cassaforte.distruggi(Cartelle.fileSegnaposto) }
                                quanti = ArchivioSegnaposto.quanti
                            }
                        }
                        Text("IANUS never saves your messages or what you type: it reads, checks and forgets. The table only holds the individual replaced items, so they can be put back into the reply.")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        Picker("Delete placeholders not used for", selection: $scadenza) {
                            Text("1 day").tag(1)
                            Text("7 days").tag(7)
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                            Text("never").tag(0)
                        }
                        .onChange(of: scadenza) { _, v in servizio.imp.scadenzaGiorni = v }
                        HStack {
                            Text("Saved placeholders: \(quanti)").font(.caption).foregroundColor(.secondary)
                            Spacer()
                            Button("Delete all placeholders now") {
                                let a = NSAlert()
                                a.window.sharingType = Riservatezza.condivisione
                                a.messageText = "Delete all placeholders?"
                                a.informativeText = "AI replies you already received can no longer be restored to the real values."
                                a.addButton(withTitle: "Delete")
                                a.addButton(withTitle: "Cancel")
                                if a.runModal() == .alertFirstButtonReturn {
                                    ArchivioSegnaposto.azzera()
                                    quanti = 0
                                }
                            }
                        }
                    }
                }

                Carta("Apps where IANUS works") {
                    SezioneApp()
                }

                Carta("Websites where IANUS works in the browser (all others, banks included, are ignored)") {
                    SezioneSiti()
                }

                if imp.automatico {
                Carta("Apple Intelligence (Siri's AI, on your Mac)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("When you stop typing, flag in yellow the names the rules do not know", isOn: $ai)
                            .onChange(of: ai) { _, v in servizio.imp.appleIntelligence = v }
                        Text("Status: " + AppleIntelligence.stato).font(.caption).foregroundColor(.secondary)
                        Text("With Siri: “Mask the clipboard with IANUS”.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }

                }
            }
            .padding(4)
        }
        .onAppear(perform: carica)
    }

    /// Accende o spegne il salvataggio cifrato. Il Portachiavi viene usato solo da qui, quando lo scegli tu.
    private func cambiaSalvataggio(_ v: Bool) {
        if v {
            if Salvataggio.attiva() {
                salvaCifrato = true
                servizio.imp.salvaCifrato = true
                trovatiVecchi = false
                servizio.ricarica()
            } else {
                let a = NSAlert()
                a.window.sharingType = Riservatezza.condivisione
                a.messageText = "Keychain access was not allowed"
                a.informativeText = "IANUS keeps working, but your dictionaries and placeholders are kept only while it is open. You can try again at any time."
                a.addButton(withTitle: "OK")
                a.runModal()
            }
        } else {
            let a = NSAlert()
            a.window.sharingType = Riservatezza.condivisione
            a.messageText = "Stop saving on this Mac?"
            a.informativeText = "The encrypted files will be deleted from this Mac. What you have now stays available until you quit IANUS."
            a.addButton(withTitle: "Stop saving")
            a.addButton(withTitle: "Cancel")
            guard a.runModal() == .alertFirstButtonReturn else { return }
            Salvataggio.disattiva()
            salvaCifrato = false
            servizio.imp.salvaCifrato = false
        }
        quanti = ArchivioSegnaposto.quanti
    }

    private func carica() {
        if caricato { return }
        let imp = servizio.imp
        categorie = Set(imp.categorie)
        fasce = imp.fasce
        dettaglio = imp.dettaglio
        stile = imp.stileSegnaposto
        codici = imp.codiciInterni.joined(separator: "\n")
        guardia = imp.guardia
        evidenzia = imp.evidenzia
        mascotte = imp.mascotte
        ai = imp.appleIntelligence
        sostituisci = imp.sostituisciAuto
        rigorosa = imp.rigorosa
        scudoTasti = imp.scudoTasti
        soloMemoria = imp.tabellaSoloInMemoria
        salvaCifrato = imp.salvaCifrato
        trovatiVecchi = !imp.salvaCifrato && Salvataggio.datiSalvatiPresenti
        scadenza = imp.scadenzaGiorni
        quanti = ArchivioSegnaposto.quanti
        DispatchQueue.global().async {
            let p = Process()
            let uscita = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/fdesetup")
            p.arguments = ["status"]
            p.standardOutput = uscita
            p.standardError = Pipe()
            var stato = "unknown"
            if (try? p.run()) != nil {
                p.waitUntilExit()
                let t = String(data: uscita.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                if t.contains("is On") { stato = "on" } else if t.contains("is Off") { stato = "OFF" }
                else if t.lowercased().contains("progress") { stato = "in progress" }
            }
            DispatchQueue.main.async { fileVault = stato }
        }
        pubblici = imp.dizionariPubblici
        caricato = true
    }
}


// MARK: - App e siti

struct AppElenco: Identifiable {
    var id: String { bundle }
    let bundle: String
    let nome: String
    let icona: NSImage
}

struct SezioneApp: View {
    @EnvironmentObject var servizio: Servizio
    @State private var elenco: [AppElenco] = []
    @State private var modi: [String: String] = [:]
    @State private var predefinito = "ignora"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("On: IANUS works in this app as set by the level (1 highlights, 2 and 3 replace). Off: IANUS does not look at it.")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Also on in apps not in this list", isOn: Binding(
                get: { predefinito != "ignora" },
                set: { on in predefinito = on ? "protetta" : "ignora"; servizio.imp.modoPredefinito = predefinito }))
            Label("Never, under any circumstances: banking and payments, password managers, Keychain, Wallet, System Settings and any password field.",
                  systemImage: "lock.shield.fill")
                .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(elenco) { a in
                HStack {
                    Image(nsImage: a.icona).resizable().frame(width: 20, height: 20)
                    Text(a.nome)
                    Spacer()
                    if Impostazioni.vietata(a.bundle) {
                        Label("Always blocked", systemImage: "lock.fill").foregroundColor(.secondary).frame(width: 300)
                    } else {
                    Toggle(isOn: Binding(
                        get: { (modi[a.bundle] ?? servizio.imp.modo(per: a.bundle)) != "ignora" },
                        set: { on in
                            let m = on ? "protetta" : "ignora"
                            modi[a.bundle] = m
                            servizio.imp.impostaModo(m, per: a.bundle)
                        })) { Text(((modi[a.bundle] ?? servizio.imp.modo(per: a.bundle)) != "ignora") ? "On" : "Off") }
                    .toggleStyle(.switch)
                    .frame(width: 120, alignment: .trailing)
                    }
                }
            }
            HStack {
                Button("Add an app…") { aggiungi() }
                Button("Refresh list") { carica() }
                Spacer()
            }
        }
        .onAppear(perform: carica)
    }

    /// App di AI conosciute (se installate) + app aperte adesso + app gia' scelte.
    private func carica() {
        predefinito = servizio.imp.modoPredefinito
        var ids: [String] = Impostazioni.appAI + servizio.imp.appProtette + Array(servizio.imp.modiApp.keys)
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let b = app.bundleIdentifier { ids.append(b) }
        }
        let mio = Bundle.main.bundleIdentifier ?? ""
        var visti = Set<String>()
        var out: [AppElenco] = []
        for b in ids where !visti.contains(b) && b != mio {
            visti.insert(b)
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) else { continue }
            let nome = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            out.append(AppElenco(bundle: b, nome: nome, icona: NSWorkspace.shared.icon(forFile: url.path)))
        }
        // prima le protette, poi in ordine alfabetico
        elenco = out.sorted { x, y in
            let px = servizio.imp.modo(per: x.bundle) == "protetta", py = servizio.imp.modo(per: y.bundle) == "protetta"
            return px != py ? px : x.nome.localizedCaseInsensitiveCompare(y.nome) == .orderedAscending
        }
    }

    private func aggiungi() {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        for u in p.urls {
            if let b = Bundle(url: u)?.bundleIdentifier, !Impostazioni.vietata(b) { servizio.imp.impostaModo("protetta", per: b) }
        }
        carica()
    }
}

struct SezioneSiti: View {
    @EnvironmentObject var servizio: Servizio
    @State private var accesi: [String] = []
    @State private var tutti: [String] = []
    @State private var nuovo = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(tutti, id: \.self) { s in
                HStack {
                    Image(systemName: "globe").foregroundColor(.secondary)
                    Text(s)
                    Spacer()
                    Toggle(isOn: Binding(
                        get: { accesi.contains(s) },
                        set: { on in
                            if on { if !accesi.contains(s) { accesi.append(s) } } else { accesi.removeAll { $0 == s } }
                            servizio.imp.sitiProtetti = accesi
                        })) { Text(accesi.contains(s) ? "On" : "Off") }
                    .toggleStyle(.switch)
                    .frame(width: 120, alignment: .trailing)
                }
            }
            HStack {
                TextField("add a website, e.g. chat.mistral.ai", text: $nuovo)
                    .onSubmit(aggiungi)
                Button("Add", action: aggiungi).disabled(nuovo.spazi.isEmpty)
            }
        }
        .onAppear {
            accesi = servizio.imp.sitiProtetti
            tutti = Impostazioni.sitiAI + accesi.filter { !Impostazioni.sitiAI.contains($0) }
        }
    }

    private func aggiungi() {
        var s = nuovo.spazi.lowercased()
        for pre in ["https://", "http://", "www."] where s.hasPrefix(pre) { s.removeFirst(pre.count) }
        if let i = s.firstIndex(of: "/") { s = String(s[..<i]) }
        if !s.isEmpty {
            if !tutti.contains(s) { tutti.append(s) }
            if !accesi.contains(s) { accesi.append(s) }
            servizio.imp.sitiProtetti = accesi
        }
        nuovo = ""
    }
}


// MARK: - I miei dizionari (cifrati)

struct VistaDizionari: View {
    @EnvironmentObject var servizio: Servizio
    @State private var diz = ArchivioDizionari.carica()
    @State private var sezione = "CLIENTE"
    @State private var nome = ""
    @State private var varianti = ""
    @State private var cerca = ""
    @State private var codici: [String] = []
    @State private var consentite: [String] = []
    @State private var esitoImport = ""
    /// Codice per l'iPhone: mostrato solo qui, finche' resti su questa pagina (mai salvato).
    @State private var codiceInvio = ""

    private struct Riga: Identifiable {
        let id: String      // chiave per eliminare
        let testo: String
        let dettaglio: String
        var classe = ""
    }

    @State private var tipo = ""

    private struct Sezione: Identifiable {
        let id: String
        let titolo: String
        let icona: String
        let spiegazione: String
    }

    private let sezioni = [
        Sezione(id: "CLIENTE", titolo: "Companies", icona: "building.2",
                spiegazione: "Companies and people you work with, in any role. Other spellings after a semicolon."),
        Sezione(id: "MATERIA_PRIMA", titolo: "Raw materials", icona: "flask",
                spiegazione: "Your own trade names and internal grades not in the built-in database."),
        Sezione(id: "CODICE", titolo: "Codes & projects", icona: "number",
                spiegazione: "Internal codes and project names. # = one digit, * = letters or digits (e.g. FX-####, PRJ-*, Aurora)."),
        Sezione(id: "LIBRERIA", titolo: "Built-in library", icona: "building.columns",
                spiegazione: "Everything IANUS already knows: chemicals, brands, products and companies."),
        Sezione(id: "CONSENTITE", titolo: "Never mask", icona: "eye",
                spiegazione: "Words you can mention: they always stay visible, even if they are in the built-in library or in your lists. Search one above and choose “Never mask”."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ricerca
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(sezioni) { z in
                        Button { sezione = z.id; nome = ""; varianti = "" } label: {
                            HStack(spacing: 9) {
                                Image(systemName: z.icona).frame(width: 18)
                                Text(z.titolo)
                                Spacer()
                                Text("\(quanti(z.id))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .padding(.horizontal, 10).frame(height: 32)
                            .contentShape(Rectangle())
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(sezione == z.id ? Color.accentColor.opacity(0.14) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 200)

                if sezione == "LIBRERIA" {
                    VistaLibreria(consentite: consentite,
                                  mie: Set((diz.clienti + diz.materiePrime).map { Testo.normalizza($0.nome) }),
                                  salva: salvaConsentite,
                                  proteggi: proteggiDallaLibreria,
                                  togli: togliDalleMie)
                } else {
                    contenuto
                }
            }
            HStack(spacing: 6) {
                Image(systemName: Cassaforte.attiva ? "lock.fill" : "memorychip").foregroundStyle(.secondary)
                Text(Cassaforte.attiva ? "Your lists are encrypted on this Mac." : "Your lists are kept only while IANUS is open (saving is off in Settings).")
                Spacer()
                if servizio.pronto {
                    let n = servizio.numeri
                    Text("Built-in: \(n.sostanze.formatted()) chemicals · \(n.marchi.formatted()) brands · \(n.aziende.formatted()) companies")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear {
            diz = ArchivioDizionari.carica()
            codici = servizio.imp.codiciInterni
            consentite = servizio.imp.paroleConsentite
        }
    }

    // MARK: ricerca

    private var ricerca: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search a company or word: is it masked?", text: $cerca)
                    .textFieldStyle(.plain)
                if !cerca.isEmpty {
                    Button { cerca = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.primary.opacity(0.08)))

            if !cerca.spazi.isEmpty {
                let trovati = (servizio.motore?.trova(cerca) ?? []).filter { $0.categoria != "SOSPETTO" }
                let gia = consentite.first { Testo.normalizza($0) == Testo.normalizza(cerca) }
                VStack(alignment: .leading, spacing: 6) {
                    if let g = gia {
                        riga(icona: "eye", colore: .secondary, testo: g, dettaglio: "never masked") {
                            Button("Mask again") { salvaConsentite(consentite.filter { $0 != g }) }
                        }
                    } else if trovati.isEmpty {
                        riga(icona: "circle", colore: .secondary, testo: cerca.spazi, dettaglio: "not masked") {
                            Button("Add to my lists") { nome = cerca.spazi; if sezione == "CONSENTITE" { sezione = "CLIENTE" } }
                        }
                    } else {
                        ForEach(Array(trovati.prefix(6).enumerated()), id: \.offset) { _, t in
                            riga(icona: "checkmark.shield.fill", colore: Colori.per(t.categoria), testo: t.testo,
                                 dettaglio: Colori.nome(t.categoria) + (t.classe.isEmpty ? "" : " · " + t.classe)) {
                                Button("Never mask") { salvaConsentite(consentite + [t.testo]) }
                            }
                        }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            }
        }
    }

    private func riga<B: View>(icona: String, colore: Color, testo: String, dettaglio: String, @ViewBuilder azione: () -> B) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icona).foregroundStyle(colore)
            Text(testo).fontWeight(.semibold)
            Text(dettaglio).foregroundStyle(.secondary)
            Spacer()
            azione()
        }
        .font(.callout)
    }

    // MARK: contenuto della sezione

    private var contenuto: some View {
        let z = sezioni.first { $0.id == sezione } ?? sezioni[0]
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(z.titolo).font(.headline)
                Text(z.spiegazione).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                TextField(segnaposto, text: $nome).textFieldStyle(.roundedBorder).onSubmit(aggiungi)
                if ["CLIENTE", "FORNITORE", "MATERIA_PRIMA"].contains(sezione) {
                    TextField("Other spellings (optional)", text: $varianti).textFieldStyle(.roundedBorder).onSubmit(aggiungi)
                }
                Button("Add", action: aggiungi).buttonStyle(.borderedProminent).disabled(nome.spazi.isEmpty)
            }
            if sezione == "MATERIA_PRIMA" {
                HStack(spacing: 8) {
                    Text("What is it?").foregroundStyle(.secondary)
                    TextField("e.g. epoxy resin, additive (optional)", text: $tipo).textFieldStyle(.roundedBorder).onSubmit(aggiungi)
                    menuTipi { tipo = $0 }
                }
                Text("Used at level 3: the AI reads [epoxy resin #1] instead of the real name.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if righe.isEmpty {
                        Text("Nothing here yet.").foregroundStyle(.secondary).padding(.vertical, 18)
                    }
                    ForEach(righe) { r in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.testo).font(sezione == "CODICE" ? .system(.body, design: .monospaced) : .body)
                                if !r.dettaglio.isEmpty { Text(r.dettaglio).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if sezione == "MATERIA_PRIMA" {
                                Menu(r.classe.isEmpty ? "Set type" : r.classe) {
                                    ForEach(TestiIanus.tipiMateria, id: \.self) { t in Button(t) { cambiaTipo(r.id, t) } }
                                    Divider()
                                    Button("No type") { cambiaTipo(r.id, "") }
                                }
                                .fixedSize()
                                .help("What this raw material is. Used at level 3.")
                            }
                            Button { elimina(r.id) } label: {
                                if sezione == "CONSENTITE" { Text("Mask again") } else { Image(systemName: "trash").frame(width: 22, height: 18) }
                            }
                            .help(sezione == "CONSENTITE" ? "Mask this word again" : "Remove from the list")
                        }
                        .padding(.vertical, 7)
                        Divider().opacity(0.5)
                    }
                }
            }
            .frame(minHeight: 180)
            if ["CLIENTE", "FORNITORE", "MATERIA_PRIMA"].contains(sezione) {
                HStack {
                    Button("Import list…", action: importa)
                        .help("Excel, CSV, text, Word, PDF or Pages: one name per row (Excel: first column).")
                    Button("Paste list", action: incollaElenco)
                        .help("Copy a list (one name per line) from any app, then click here.")
                    Button("Export unencrypted copy…", action: esporta)
                    Spacer()
                }
                if !esitoImport.isEmpty {
                    Label(esitoImport, systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                }
            }
            // Mac <-> iPhone senza cloud: file cifrato + codice
            HStack {
                Button("Send to iPhone…", action: inviaAlliPhone)
                    .help("Encrypted file via AirDrop (no iCloud). The iPhone needs the code shown here.")
                Button("Receive from iPhone…", action: ricevidaliPhone)
                    .help("Open an encrypted .ianusdict file sent from IANUS on the iPhone.")
                Spacer()
            }
            if !codiceInvio.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill").foregroundStyle(.secondary)
                    Text("Code for the iPhone:").foregroundStyle(.secondary)
                    Text(codiceInvio).font(.system(.title3, design: .monospaced).weight(.bold)).textSelection(.enabled)
                    Button("Hide") { codiceInvio = "" }.buttonStyle(.borderless)
                }
                Text("On the iPhone: IANUS → Dictionaries → Import from Mac, choose the file, type this code. The code is not in the file and is shown only now.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.06)))
    }

    private var segnaposto: String {
        switch sezione {
        case "CLIENTE": return "Company, e.g. Acme Motors SpA"
        case "MATERIA_PRIMA": return "Raw material, e.g. DER 666"
        case "CODICE": return "Code or project, e.g. FX-#### or Aurora"
        default: return "Word to leave visible, e.g. toluene"
        }
    }

    private var righe: [Riga] {
        switch sezione {
        case "CODICE": return codici.map { Riga(id: $0, testo: $0, dettaglio: "") }
        case "CONSENTITE": return consentite.map { Riga(id: $0, testo: $0, dettaglio: "") }
        default: return elenco.map { Riga(id: $0.id.uuidString, testo: $0.nome, dettaglio: $0.varianti.joined(separator: " · "), classe: $0.classe) }
        }
    }

    private var elenco: [VocePersonale] {
        switch sezione {
        case "MATERIA_PRIMA": return diz.materiePrime
        default: return diz.clienti
        }
    }

    private func quanti(_ id: String) -> Int {
        switch id {
        case "CLIENTE": return diz.clienti.count
        case "MATERIA_PRIMA": return diz.materiePrime.count
        case "CODICE": return codici.count
        case "LIBRERIA": return servizio.pronto ? servizio.numeri.sostanze + servizio.numeri.marchi + servizio.numeri.aziende + servizio.numeri.prodotti : 0
        default: return consentite.count
        }
    }

    // MARK: azioni

    private func salvaCodici(_ c: [String]) {
        codici = c
        servizio.imp.codiciInterni = c
        servizio.ricarica()
    }

    private func salvaConsentite(_ c: [String]) {
        var visti = Set<String>()
        consentite = c.filter { visti.insert(Testo.normalizza($0)).inserted }
        servizio.imp.paroleConsentite = consentite
        servizio.ricarica()
    }

    /// "Mask" nella libreria: la voce entra nelle tue liste (cosi' e' protetta anche con il solo dizionario).
    private func proteggiDallaLibreria(_ nome: String, _ azienda: Bool, _ classe: String) {
        let k = Testo.normalizza(nome)
        consentite = consentite.filter { Testo.normalizza($0) != k }
        servizio.imp.paroleConsentite = consentite
        if !(diz.clienti + diz.materiePrime).contains(where: { Testo.normalizza($0.nome) == k }) {
            if azienda { diz.clienti.append(VocePersonale(nome: nome, varianti: [])) }
            else { diz.materiePrime.append(VocePersonale(nome: nome, varianti: [], classe: classe)) }
        }
        ArchivioDizionari.salva(diz)
        servizio.ricarica()
    }

    /// "Don't mask" su una voce che era nelle tue liste: esce dalle liste.
    private func togliDalleMie(_ nome: String) {
        let k = Testo.normalizza(nome)
        diz.clienti.removeAll { Testo.normalizza($0.nome) == k }
        diz.materiePrime.removeAll { Testo.normalizza($0.nome) == k }
        ArchivioDizionari.salva(diz)
        servizio.ricarica()
    }

    private func modifica(_ f: (inout [VocePersonale]) -> Void) {
        switch sezione {
        case "MATERIA_PRIMA": f(&diz.materiePrime)
        default: f(&diz.clienti)
        }
        ArchivioDizionari.salva(diz)
        servizio.ricarica()
    }

    private func aggiungi() {
        let n = nome.spazi
        if n.isEmpty { return }
        switch sezione {
        case "CODICE":
            if !codici.contains(n) { salvaCodici(codici + [n]) }
        case "CONSENTITE":
            salvaConsentite(consentite + [n])
        default:
            let v = varianti.split(separator: ";").map { String($0).spazi }.filter { !$0.isEmpty }
            modifica { elenco in
                if !elenco.contains(where: { $0.nome.lowercased() == n.lowercased() }) {
                    elenco.append(VocePersonale(nome: n, varianti: v, classe: sezione == "MATERIA_PRIMA" ? tipo.spazi : ""))
                }
            }
        }
        nome = ""
        varianti = ""
        tipo = ""
    }

    private func menuTipi(_ scegli: @escaping (String) -> Void) -> some View {
        Menu("Choose") {
            ForEach(TestiIanus.tipiMateria, id: \.self) { t in Button(t) { scegli(t) } }
        }
        .fixedSize()
    }

    private func cambiaTipo(_ chiave: String, _ t: String) {
        modifica { elenco in
            if let i = elenco.firstIndex(where: { $0.id.uuidString == chiave }) { elenco[i].classe = t }
        }
    }

    private func elimina(_ chiave: String) {
        switch sezione {
        case "CODICE": salvaCodici(codici.filter { $0 != chiave })
        case "CONSENTITE": salvaConsentite(consentite.filter { $0 != chiave })
        default: modifica { elenco in elenco.removeAll { $0.id.uuidString == chiave } }
        }
    }

    private func importa() {
        let p = NSOpenPanel()
        p.allowedContentTypes = ["csv", "tsv", "txt", "xlsx", "docx", "pdf", "pages", "rtf"].compactMap { UTType(filenameExtension: $0) }
        guard p.runModal() == .OK, let u = p.url else { return }
        guard ["CLIENTE", "FORNITORE", "MATERIA_PRIMA"].contains(sezione) else { return }
        // il vecchio formato di Ianus (CSV con colonne nome/varianti) si importa com'era, con le varianti
        if u.pathExtension.lowercased() == "csv", let testa = try? String(contentsOf: u, encoding: .utf8),
           testa.lowercased().hasPrefix("nome") {
            let prima = elenco.count
            ArchivioDizionari.importaCSV(u, categoria: sezione)
            diz = ArchivioDizionari.carica()
            servizio.ricarica()
            esitoImport = "Added \(elenco.count - prima) from \(u.lastPathComponent)"
            return
        }
        do {
            aggiungiTutte(try ElencoParole.da(u), da: u.lastPathComponent)
        } catch {
            esitoImport = ""
            let a = NSAlert()
            a.messageText = "IANUS could not read this file"
            a.informativeText = error.localizedDescription
            a.runModal()
        }
    }

    private func incollaElenco() {
        let t = NSPasteboard.general.string(forType: .string) ?? ""
        aggiungiTutte(ElencoParole.daTesto(t), da: "the clipboard")
    }

    /// Aggiunge una lista di nomi alla sezione aperta (senza doppioni) e dice quanti sono entrati.
    private func aggiungiTutte(_ parole: [String], da origine: String) {
        guard !parole.isEmpty else { esitoImport = "No names found in \(origine)"; return }
        var nuove = 0
        modifica { elenco in
            for p in parole where !elenco.contains(where: { Testo.normalizza($0.nome) == Testo.normalizza(p) }) {
                elenco.append(VocePersonale(nome: p, varianti: []))
                nuove += 1
            }
        }
        esitoImport = nuove == 1 ? "Added 1 from \(origine)" : "Added \(nuove) from \(origine)"
    }

    /// Il dizionario (aziende, materie prime, codici, parole consentite) cifrato con un codice nuovo, via AirDrop.
    private func inviaAlliPhone() {
        let codice = PacchettoDizionario.nuovoCodice()
        var c = PacchettoDizionario.Contenuto()
        c.aziende = diz.clienti + diz.fornitori
        c.materiePrime = diz.materiePrime
        c.codici = codici
        c.consentite = consentite
        guard c.totale > 0 else { esitoImport = "Your dictionary is empty"; return }
        do {
            let u = try PacchettoDizionario.fileTemporaneo(try PacchettoDizionario.cifra(c, codice: codice))
            codiceInvio = codice
            if let s = NSSharingService(named: .sendViaAirDrop), s.canPerform(withItems: [u]) {
                s.perform(withItems: [u])
            } else {
                let p = NSSavePanel()
                p.nameFieldStringValue = u.lastPathComponent
                if p.runModal() == .OK, let dest = p.url {
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.copyItem(at: u, to: dest)
                }
            }
        } catch {
            codiceInvio = ""
            let a = NSAlert()
            a.messageText = "IANUS could not prepare the file"
            a.informativeText = error.localizedDescription
            a.runModal()
        }
    }

    /// File cifrato dall'iPhone: si chiede il codice e si AGGIUNGONO le voci (niente viene cancellato).
    private func ricevidaliPhone() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: PacchettoDizionario.estensione) ?? .data]
        p.allowsOtherFileTypes = true
        guard p.runModal() == .OK, let u = p.url, let dati = try? Data(contentsOf: u) else { return }
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "Type the code shown on the iPhone"
        a.informativeText = "12 characters, e.g. K7QM-3XPA-W9TD."
        let campo = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        campo.font = .monospacedSystemFont(ofSize: 15, weight: .semibold)
        campo.placeholderString = "XXXX-XXXX-XXXX"
        a.accessoryView = campo
        a.addButton(withTitle: "Import")
        a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = campo
        guard a.runModal() == .alertFirstButtonReturn else { return }
        do {
            let c = try PacchettoDizionario.decifra(dati, codice: campo.stringValue)
            var d = ArchivioDizionari.carica()
            let na = PacchettoDizionario.unisci(&d.clienti, c.aziende)
            let nm = PacchettoDizionario.unisci(&d.materiePrime, c.materiePrime)
            ArchivioDizionari.salva(d)
            diz = d
            var cod = codici
            let nc = PacchettoDizionario.unisci(&cod, c.codici)
            if nc > 0 { salvaCodici(cod) }
            var con = consentite
            let nv = PacchettoDizionario.unisci(&con, c.consentite)
            if nv > 0 { salvaConsentite(con) }
            servizio.ricarica()
            esitoImport = "From iPhone: \(na) companies, \(nm) raw materials, \(nc) codes, \(nv) never-mask words added"
        } catch {
            let e = NSAlert()
            e.messageText = "Import failed"
            e.informativeText = error.localizedDescription
            e.runModal()
        }
    }

    private func esporta() {
        let a = NSAlert()
        a.window.sharingType = Riservatezza.condivisione
        a.messageText = "Export an UNENCRYPTED copy?"
        a.informativeText = "The CSV files will be readable by anyone with access to the folder you choose. "
            + "Use it only for a backup in a safe place (for example an encrypted USB drive)."
        a.addButton(withTitle: "Choose folder…")
        a.addButton(withTitle: "Cancel")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        guard p.runModal() == .OK, let u = p.url else { return }
        ArchivioDizionari.esporta(in: u)
    }
}

// MARK: - Libreria integrata (sola lettura)

/// Tutto cio' che Ianus conosce gia': sostanze, marchi, prodotti, aziende, sigle. Si cerca e si puo' lasciare visibile.
struct VistaLibreria: View {
    @ObservedObject private var imp = Servizio.condiviso.imp
    let consentite: [String]
    /// Nomi (normalizzati) che sono gia' nelle tue liste.
    let mie: Set<String>
    let salva: ([String]) -> Void
    let proteggi: (String, Bool, String) -> Void
    let togli: (String) -> Void

    struct Elemento: Identifiable {
        let id: Int
        let nome: String
        let tipo: String
        let dettaglio: String
        let classe: String
        let chiave: String
    }

    private static var cache: [Elemento]?
    @State private var elementi: [Elemento] = []
    @State private var caricato = false
    @State private var cerca = ""
    @State private var tipo = "Chemical"
    /// Le categorie, ognuna per conto suo.
    private let tipi: [(String, String)] = [("Chemical", "Chemicals"), ("Brand", "Brands"), ("Product", "Products"),
                                           ("Company", "Companies"), ("Abbreviation", "Abbreviations")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Built-in library").font(.headline)
                Text("Press “Mask” to protect a name: it goes into your lists and is masked always. Press “Don't mask” to leave it visible, so you can mention it.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if imp.automatico {
                    Label("Automatic detection is on: everything here is masked unless you choose “Don't mask”.", systemImage: "checkmark.shield.fill")
                        .font(.caption).foregroundStyle(.green).fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack {
                        Label("Automatic detection is off: only what you choose with “Mask” is masked.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Mask the whole library") { imp.automatico = true; Servizio.condiviso.ricarica() }
                            .help("Turns on automatic detection")
                    }
                }
            }
            Picker("", selection: $tipo) {
                ForEach(tipi, id: \.0) { t in Text("\(t.1) (\(quanti(t.0).formatted()))").tag(t.0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            TextField("Search in \(nomeTipo.lowercased()), e.g. Epikote or BASF", text: $cerca)
                .textFieldStyle(.roundedBorder)
            Divider()
            if !caricato {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Loading the library…").foregroundStyle(.secondary) }
                    .padding(.vertical, 18)
            } else {
                let tutti = filtrati
                let liberi = Set(consentite.map { Testo.normalizza($0) })
                Text(tutti.count > 300 ? "\(tutti.count.formatted()) items · showing the first 300, search to narrow down"
                     : "\(tutti.count.formatted()) items")
                    .font(.caption).foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(tutti.prefix(300)) { e in
                            let k = Testo.normalizza(e.nome)
                            let inLista = mie.contains(k)
                            let mascherato = inLista || (imp.automatico && !liberi.contains(k))
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.nome)
                                    Text((e.dettaglio.isEmpty ? "" : e.dettaglio) + (inLista ? (e.dettaglio.isEmpty ? "" : " · ") + "in your lists" : ""))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                // lo stato a sinistra, il pulsante dice cosa fa
                                Label(mascherato ? "Masked" : "Not masked", systemImage: mascherato ? "eye.slash.fill" : "eye")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(mascherato ? Color.red : Color.secondary)
                                    .frame(width: 110, alignment: .trailing)
                                if mascherato {
                                    Button("Don't mask") {
                                        if inLista { togli(e.nome) }
                                        if imp.automatico && !liberi.contains(k) { salva(consentite + [e.nome]) }
                                    }
                                    .frame(width: 110)
                                } else {
                                    Button("Mask") { proteggi(e.nome, e.tipo == "Company", e.classe) }
                                        .buttonStyle(.borderedProminent)
                                        .frame(width: 110)
                                }
                            }
                            .padding(.vertical, 6)
                            Divider().opacity(0.5)
                        }
                    }
                }
                .frame(minHeight: 180)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.06)))
        .onAppear(perform: carica)
    }

    private var nomeTipo: String { return tipi.first(where: { $0.0 == tipo })?.1 ?? "the library" }

    private func quanti(_ t: String) -> Int { return elementi.reduce(0) { $0 + ($1.tipo == t ? 1 : 0) } }

    private var filtrati: [Elemento] {
        let q = cerca.spazi.lowercased()
        return elementi.filter { e in
            e.tipo == tipo && (q.isEmpty || e.chiave.contains(q) || e.dettaglio.lowercased().contains(q))
        }
    }

    private func carica() {
        if let c = VistaLibreria.cache { elementi = c; caricato = true; return }
        DispatchQueue.global(qos: .userInitiated).async {
            var out: [Elemento] = []
            var visti = Set<String>()
            func agg(_ nome: String, _ tipo: String, _ dettaglio: String, _ classe: String = "") {
                let k = nome.lowercased()
                if k.isEmpty || visti.contains(tipo + "|" + k) { return }
                visti.insert(tipo + "|" + k)
                out.append(Elemento(id: out.count, nome: nome, tipo: tipo, dettaglio: dettaglio, classe: classe, chiave: k))
            }
            for m in Dizionari.marchi() { agg(m.nome, "Brand", [m.fornitore, m.classe].filter { !$0.isEmpty }.joined(separator: " · "), m.classe) }
            if let u = Cartelle.risorsa("prodotti", "csv") {
                for r in CSV.leggi(u) { let c = (r["classe"] ?? "").spazi; agg((r["nome"] ?? "").spazi, "Product", c, c) }
            }
            if let u = Cartelle.risorsa("sigle", "csv") {
                for r in CSV.leggi(u) { let c = (r["classe"] ?? "").spazi; agg((r["sigla"] ?? "").spazi, "Abbreviation", c, c) }
            }
            for v in Dizionari.voci(pubblici: true) where v.pubblico {
                if v.categoria == "MATERIA_PRIMA" {
                    agg(v.nome, "Chemical", [v.cas.isEmpty ? "" : "CAS " + v.cas, v.classe].filter { !$0.isEmpty }.joined(separator: " · "), v.classe)
                } else {
                    agg(v.nome, "Company", v.varianti.joined(separator: ", "))
                }
            }
            DispatchQueue.main.async {
                VistaLibreria.cache = out
                elementi = out
                caricato = true
            }
        }
    }
}
