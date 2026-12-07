import AppKit
import SwiftUI

private enum SezioneIanus: String, CaseIterable, Identifiable {
    case proteggi = "Protect"
    case file = "Files"
    case dizionari = "Dictionaries"
    case impostazioni = "Settings"
    var id: String { rawValue }
    var icona: String {
        switch self {
        case .proteggi: return "shield.lefthalf.filled"
        case .file: return "doc.text.magnifyingglass"
        case .dizionari: return "books.vertical"
        case .impostazioni: return "gearshape"
        }
    }
}

private struct MarchioIanus: View {
    var compatto = false
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: compatto ? 28 : 34, height: compatto ? 28 : 34)
            VStack(alignment: .leading, spacing: 0) {
                Text("IANUS").font(.system(size: compatto ? 15 : 18, weight: .semibold, design: .serif)).tracking(2.5)
                if !compatto { Text("Privacy guard").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct FinestraPrincipale: View {
    @EnvironmentObject var servizio: Servizio
    @EnvironmentObject var coordinatore: Coordinatore
    @State private var sezione: SezioneIanus = .proteggi

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                MarchioIanus().padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 24)
                ForEach(SezioneIanus.allCases) { voce in
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { sezione = voce }
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: voce.icona).frame(width: 19)
                            Text(voce.rawValue).fontWeight(sezione == voce ? .semibold : .regular)
                            Spacer()
                        }
                        .padding(.horizontal, 12).frame(height: 39)
                        .contentShape(Rectangle())   // si clicca tutta la riga, non solo la scritta
                        .foregroundStyle(sezione == voce ? Color(red: 0.02, green: 0.28, blue: 0.20) : .primary)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(sezione == voce ? Color(red: 0.08, green: 0.45, blue: 0.29).opacity(0.13) : .clear))
                    }
                    .buttonStyle(.plain).padding(.horizontal, 10)
                }
                Spacer()
                HStack(spacing: 7) {
                    Circle().fill(coordinatore.attivo && coordinatore.permesso ? Color.green : Color.orange).frame(width: 7, height: 7)
                    Text(coordinatore.attivo && coordinatore.permesso ? "Guarding on this Mac" : "Protection paused")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(18)
            }
            .frame(width: 210)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.72))

            Divider()

            VStack(spacing: 0) {
                if !coordinatore.permesso { AvvisoPermesso() }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(sezione.rawValue).font(.system(size: 22, weight: .semibold))
                        Text(sottotitolo).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 28).padding(.top, 22).padding(.bottom, 16)

                // Protect e Files restano vivi quando cambi pagina: il testo e il file controllato non si perdono
                // (si cancellano solo chiudendo la finestra)
                ZStack {
                    VistaControlla()
                        .opacity(sezione == .proteggi ? 1 : 0).allowsHitTesting(sezione == .proteggi)
                        .accessibilityHidden(sezione != .proteggi)
                    VistaFile()
                        .opacity(sezione == .file ? 1 : 0).allowsHitTesting(sezione == .file)
                        .accessibilityHidden(sezione != .file)
                    if sezione == .dizionari { VistaDizionari() }
                    if sezione == .impostazioni { VistaImpostazioni() }
                }
                .padding(.horizontal, 28).padding(.bottom, 24)
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.38))
        }
        .tint(Color(red: 0.03, green: 0.38, blue: 0.25))
        .frame(minWidth: 780, minHeight: 560)
        .onReceive(coordinatore.$apriFile.dropFirst()) { _ in sezione = .file }
    }

    private var sottotitolo: String {
        switch sezione {
        case .proteggi: return "Check a text and copy a safe version for the AI."
        case .file: return "Check a document and attach a masked copy instead of the original."
        case .dizionari: return "Your companies, raw materials, codes, and the words you can mention."
        case .impostazioni: return "Level, apps and websites, security."
        }
    }
}

struct AvvisoPermesso: View {
    @EnvironmentObject var coordinatore: Coordinatore
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Last step: allow IANUS to see what you type.").bold()
                Text("System Settings → Privacy & Security → Accessibility: "
                     + "turn on “IANUS”. IANUS starts by itself as soon as you do.")
                    .font(.caption)
            }
            Spacer()
            Button("Open Settings") { coordinatore.apriImpostazioniPermesso() }
            Button("Show IANUS in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                .help("If IANUS is not in the list, drag this icon into the list in System Settings.")
        }
        .padding(12)
        .background(Color.orange.opacity(0.10))
    }
}

// MARK: - Carta: il riquadro usato in tutte le pagine

struct Carta<Contenuto: View>: View {
    var titolo: String? = nil
    let contenuto: Contenuto
    init(_ titolo: String? = nil, @ViewBuilder contenuto: () -> Contenuto) {
        self.titolo = titolo
        self.contenuto = contenuto()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let t = titolo {
                Text(t.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(.secondary)
            }
            contenuto
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.06)))
    }
}

// MARK: - Colori e testo evidenziato

enum Colori {
    static func per(_ cat: String) -> Color {
        return Color(nsColor: Evidenziatore.colore(cat))
    }

    static func nome(_ lab: String) -> String {
        let nomi = ["MATERIA_PRIMA": "raw material", "CAS": "CAS", "QTA": "quantity", "FORNITORE": "company",
                    "CLIENTE": "company", "PREZZO": "price", "AZIENDA": "company", "PROCESSO": "process",
                    "CODICE": "internal code", "PROPRIETA": "property", "CONTATTO": "contact", "PERSONA": "person",
                    "NOME": "possible name", "SOSPETTO": "possible name",
                    "FINANZA": "financial data", "IDENTITA": "identity data", "SALUTE": "health information",
                    "IBAN": "IBAN", "CARTA": "card number", "CONTO": "bank account", "BIC": "BIC/SWIFT",
                    "CODICE_FISCALE": "tax code", "PARTITA_IVA": "VAT number", "DOCUMENTO": "ID document",
                    "TELEFONO": "phone number", "AI": "name (Apple Intelligence)"]
        return nomi[lab] ?? lab.lowercased()
    }

    /// Il testo con i pezzi sensibili colorati.
    static func evidenziato(_ testo: String, _ pezzi: [(Int, Int, String)]) -> AttributedString {
        let ns = testo as NSString
        var out = AttributedString()
        var pos = 0
        for (a, b, cat) in pezzi.sorted(by: { $0.0 < $1.0 }) where a >= pos && b <= ns.length {
            out += AttributedString(ns.substring(with: NSRange(location: pos, length: a - pos)))
            var s = AttributedString(ns.substring(with: NSRange(location: a, length: b - a)))
            s[AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute.self] = per(cat).opacity(0.3)
            out += s
            pos = b
        }
        out += AttributedString(ns.substring(from: pos))
        return out
    }
}

struct Legenda: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach([("AZIENDA", "companies, people"), ("MATERIA_PRIMA", "raw materials"),
                     ("QTA", "quantities, process"), ("CODICE", "codes"), ("SOSPETTO", "to check")], id: \.0) { c in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3).fill(Colori.per(c.0).opacity(0.6)).frame(width: 14, height: 10)
                    Text(c.1).font(.caption).foregroundColor(.secondary)
                }
            }
        }
    }
}

// MARK: - Controlla e maschera

struct VistaControlla: View {
    @EnvironmentObject var servizio: Servizio
    @ObservedObject private var imp = Servizio.condiviso.imp
    @State private var testo = ""
    @State private var trovati: [Trovato] = []
    @State private var sospetti: [Trovato] = []
    @State private var nomiAI: [String] = []
    @State private var mascherato = ""
    @State private var aiInCorso = false
    @State private var messaggio = ""

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            Carta("Your text") {
                TextEditor(text: $testo)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
                    .onChange(of: testo) { _, _ in aggiorna() }
                HStack(spacing: 8) {
                    if !servizio.pronto {
                        ProgressView().controlSize(.small)
                        Text("Loading dictionaries…").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Image(systemName: trovati.isEmpty ? "checkmark.circle" : "exclamationmark.shield.fill")
                            .foregroundStyle(trovati.isEmpty ? Color.secondary : Color.red)
                        Text(riassunto).font(.callout).foregroundStyle(trovati.isEmpty ? Color.secondary : Color.primary)
                    }
                    Spacer()
                    Button {
                        chiediAI()
                    } label: {
                        if aiInCorso { ProgressView().controlSize(.small) } else { Label("Check names with Apple Intelligence", systemImage: "sparkles") }
                    }
                    .buttonStyle(.borderless)
                    .disabled(aiInCorso || testo.spazi.isEmpty)
                    .help("Apple's AI re-reads the text on your Mac and flags names the rules don't know. The text never leaves your Mac.")
                }
                if !messaggio.isEmpty { Text(messaggio).font(.caption).foregroundStyle(.secondary) }
            }

            if !testo.spazi.isEmpty {
                Carta("What IANUS found") {
                    Text(Colori.evidenziato(testo, pezzi))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Legenda()
                }
            }

            if !daVerificare.isEmpty {
                Carta("Names to check – add the confidential ones to your dictionary") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(daVerificare, id: \.self) { n in
                            HStack {
                                Text(n).fontWeight(.semibold)
                                Spacer()
                                Menu("Add as…") {
                                    Button("Company") { servizio.impara(n, categoria: "AZIENDA") }
                                    Button("Raw material") { servizio.impara(n, categoria: "MATERIA_PRIMA") }
                                    Button("Code or project") { servizio.impara(n, categoria: "CODICE") }
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                            }
                        }
                    }
                }
            }

            if !testo.spazi.isEmpty {
                Carta("Safe text for the AI · level \(imp.livello == 1 ? 2 : imp.livello)") {
                    Text(mascherato.isEmpty ? "—" : mascherato)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Text("Paste it into the AI.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Copy safe text") {
                            Appunti.scrivi(servizio.maschera(testo))
                            messaggio = "Copied. Paste it into the AI."
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: [.command])
                    }
                }
            }
        }
        }
        .onReceive(servizio.$motore) { _ in aggiorna() }
        .onReceive(imp.objectWillChange) { _ in DispatchQueue.main.async { aggiorna() } }
    }

    private var riassunto: String {
        if testo.spazi.isEmpty { return "No text" }
        let n = Set(trovati.map { $0.testo }).count
        return n == 0 ? "No sensitive data" : "\(n) sensitive items"
    }

    private var daVerificare: [String] {
        return Array(Set(sospetti.map { $0.testo }).union(nomiAI)).sorted()
    }

    private var pezzi: [(Int, Int, String)] {
        var p = trovati.map { ($0.inizio, $0.fine, $0.categoria) } + sospetti.map { ($0.inizio, $0.fine, "SOSPETTO") }
        let ns = testo as NSString
        for n in nomiAI {
            let r = ns.range(of: n)
            if r.location != NSNotFound && !p.contains(where: { $0.0 < r.location + r.length && r.location < $0.1 }) {
                p.append((r.location, r.location + r.length, "AI"))
            }
        }
        return p
    }

    private func aggiorna() {
        trovati = servizio.trovati(testo)
        sospetti = servizio.sospetti(testo)
        nomiAI = nomiAI.filter { testo.contains($0) }
        // anteprima senza salvare: i segnaposto si fissano solo quando copi
        if let m = servizio.motore {
            var stato = ArchivioSegnaposto.carica()
            mascherato = m.maschera(testo, attive: servizio.imp.attive, stato: &stato, livello: max(2, servizio.imp.livello))
        }
    }

    private func chiediAI() {
        guard AppleIntelligence.disponibile else {
            messaggio = "Apple Intelligence: " + AppleIntelligence.stato
            return
        }
        aiInCorso = true
        messaggio = ""
        let t = testo
        let noti = trovati.map { $0.testo } + sospetti.map { $0.testo }
        Task {
            let nomi = await AppleIntelligence.trovaNomi(t, giaNoti: noti)
            await MainActor.run {
                aiInCorso = false
                nomiAI = nomi
                messaggio = nomi.isEmpty ? "Apple Intelligence found no other names." : "Apple Intelligence flagged \(nomi.count) names (in yellow)."
            }
        }
    }
}

// MARK: - Risposta dell'AI

struct VistaRisposta: View {
    @EnvironmentObject var servizio: Servizio
    @State private var risposta = ""
    @State private var vera = ""
    @State private var rimasti: [String] = []

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            Carta("The AI's answer") {
                TextEditor(text: $risposta)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .onChange(of: risposta) { _, _ in
                        let r = servizio.rimetti(risposta)
                        vera = r.0
                        rimasti = r.1
                    }
                Text("Paste the answer that contains placeholders like [COMPANY_1]. The real values exist only on this Mac: nobody else, not even another person with IANUS, can recover them.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !risposta.spazi.isEmpty {
                Carta("With your real values") {
                    Text(vera.isEmpty ? "—" : vera)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        if !rimasti.isEmpty {
                            Label("Not found on this Mac: " + rimasti.joined(separator: ", "), systemImage: "exclamationmark.triangle")
                                .font(.caption).foregroundStyle(.orange)
                        }
                        Spacer()
                        Button("Copy") { Appunti.scrivi(vera, .riservato) }.disabled(vera.isEmpty)
                    }
                }
            }
        }
        }
    }
}

// MARK: - Benvenuto: autorizzazione con un pulsante

struct VistaAutorizza: View {
    @EnvironmentObject var coordinatore: Coordinatore
    var chiudi: () -> Void
    var piuTardi: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
            if coordinatore.permesso {
                Text("IANUS is ready").font(.title).bold()
                Label("Permission granted", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green).font(.headline)
            } else {
                Text("Allow IANUS").font(.title).bold()
                Text("To protect you in ChatGPT, Claude and other apps, IANUS needs to read the box you type in. The text stays on your Mac.")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("In System Settings, turn on the switch next to “IANUS”.")
                    .font(.callout).foregroundColor(.secondary)
                Button("Allow") {
                    Permesso.chiedi()
                    coordinatore.apriImpostazioniPermesso()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                Button("Later") { piuTardi() }.buttonStyle(.link)
            }
        }
        .padding(26)
        .frame(width: 420)
        .onChange(of: coordinatore.permesso) { _, si in
            if si { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { chiudi() } }
        }
    }
}
