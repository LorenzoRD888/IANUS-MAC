import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// "Check a file": trascini un file, Ianus lo legge sul Mac e prepara una copia mascherata da allegare all'AI.
/// Il file originale non viene mai modificato; il testo letto resta solo in questa pagina finche' non la svuoti.
struct VistaFile: View {
    @EnvironmentObject var servizio: Servizio
    @State private var esito: ControllaFile.Esito?
    @State private var inCorso = false
    @State private var sopra = false
    @State private var errore = ""
    @State private var messaggio = ""
    @State private var salvata: URL?

    private let limiteAnteprima = 20_000

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Carta("Check a file before attaching it") {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.badge.arrow.up")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(sopra ? Color.accentColor : Color.secondary)
                        Text("Drop a file here").font(.headline)
                        Text("Word, Pages, PDF, Excel, PowerPoint, RTF, OpenDocument, text and CSV. The file is read on this Mac and never changed.")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Choose a file…") { scegli() }.padding(.top, 2)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, minHeight: 150)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(sopra ? Color.accentColor.opacity(0.06) : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                        .foregroundStyle(sopra ? Color.accentColor : Color.secondary.opacity(0.35)))
                    .onDrop(of: [.fileURL], isTargeted: $sopra) { p in trascinato(p) }
                    Text("Tip: in ChatGPT, Claude and the other AI apps you can also copy a file in Finder (⌘C) and paste it (⌘V): IANUS checks it before it is attached.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }

                if inCorso {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Reading the file…").foregroundStyle(.secondary)
                    }
                }
                if !errore.isEmpty {
                    Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }

                if let e = esito, let d = e.documento, !inCorso {
                    Carta(e.url.lastPathComponent) {
                        HStack(spacing: 8) {
                            Image(systemName: e.trovati.isEmpty ? "checkmark.circle.fill" : "exclamationmark.shield.fill")
                                .foregroundStyle(e.trovati.isEmpty ? Color.green : Color.red)
                            Text(e.trovati.isEmpty ? "No sensitive data found" : "\(e.unici.count) sensitive items found")
                                .font(.headline)
                            Spacer()
                            Text("\(d.testo.count) characters").font(.caption).foregroundStyle(.secondary)
                        }
                        if !e.trovati.isEmpty { elenco(e) }
                    }

                    if !d.testo.isEmpty {
                        Carta("What IANUS found") {
                            Text(Colori.evidenziato(anteprima(d.testo), pezzi(e)))
                                .font(.system(size: 12))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if (d.testo as NSString).length > limiteAnteprima {
                                Text("Preview of the beginning only. The masked copy covers the whole file.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Legenda()
                        }
                    }

                    Carta("Masked copy · level \(max(2, servizio.imp.livello))") {
                        Text(descrizioneCopia(d))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button("Save masked copy…") { salva(d) }
                                .buttonStyle(.borderedProminent)
                                .disabled(e.trovati.isEmpty)
                            Button("Copy for the AI") { copiaPerAI(d) }
                                .help("Puts the masked file on the clipboard: paste it (⌘V) into the AI chat to attach it.")
                                .disabled(e.trovati.isEmpty)
                            if let u = salvata {
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                            }
                            Spacer()
                            Button("Clear") { svuota() }
                        }
                        if !messaggio.isEmpty { Text(messaggio).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        .onDisappear { svuota() }   // il testo del file non resta in memoria quando lasci la pagina
    }

    // MARK: - Parti

    private func elenco(_ e: ControllaFile.Esito) -> some View {
        var visti = Set<String>()
        var righe: [RigaFile] = []
        for t in e.trovati where !visti.contains(t.testo) {
            visti.insert(t.testo)
            righe.append(RigaFile(testo: t.testo, categoria: t.categoria))
            if righe.count >= 40 { break }
        }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(righe) { r in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(Colori.per(r.categoria).opacity(0.6)).frame(width: 12, height: 10)
                    Text(String(r.testo.prefix(60))).lineLimit(1)
                    Spacer()
                    Text(Colori.nome(r.categoria)).font(.caption).foregroundStyle(.secondary)
                }
            }
            if visti.count < e.unici.count {
                Text("… and \(e.unici.count - visti.count) more").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func anteprima(_ t: String) -> String {
        let ns = t as NSString
        return ns.length > limiteAnteprima ? ns.substring(to: limiteAnteprima) : t
    }

    private func pezzi(_ e: ControllaFile.Esito) -> [(Int, Int, String)] {
        return e.trovati.filter { $0.fine <= limiteAnteprima }.map { ($0.inizio, $0.fine, $0.categoria) }
    }

    private func descrizioneCopia(_ d: LettoreFile.Documento) -> String {
        switch d.tipo {
        case .attribuito: return "Same format as the original (.\(d.formatoCopia)), with the sensitive items replaced by placeholders."
        case .testo: return "A .\(d.formatoCopia) file with the sensitive items replaced by placeholders."
        case .pdf: return "PDF files cannot be edited safely: the copy is a text file (.txt) with the masked content."
        case .presentazione: return "The copy is a text file (.txt) with the masked text of every slide."
        case .iwork: return "Pages files cannot be rewritten safely: the copy is a Word document (.docx) with the masked text."
        case .foglio: return d.fogli == 1 ? "The copy is a CSV file (.csv) with the masked cells."
                                         : "The copy is a text file with every sheet as CSV, masked."
        }
    }

    // MARK: - Azioni

    private func trascinato(_ p: [NSItemProvider]) -> Bool {
        guard let item = p.first else { return false }
        _ = item.loadObject(ofClass: URL.self) { url, _ in
            if let url = url { DispatchQueue.main.async { analizza(url) } }
        }
        return true
    }

    private func scegli() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.allowedContentTypes = LettoreFile.supportate.compactMap { UTType(filenameExtension: $0) }
        if p.runModal() == .OK, let u = p.url { analizza(u) }
    }

    private func analizza(_ u: URL) {
        svuota()
        guard LettoreFile.supportato(u) else {
            errore = LettoreFile.Errore.nonSupportato(u.pathExtension.lowercased()).localizedDescription
            return
        }
        inCorso = true
        ControllaFile.analizza([u]) { esiti in
            inCorso = false
            guard let e = esiti.first else { return }
            if e.documento == nil { errore = e.errore ?? "IANUS could not read the file." } else { esito = e }
        }
    }

    private func salva(_ d: LettoreFile.Documento) {
        let p = NSSavePanel()
        p.nameFieldStringValue = ControllaFile.nomeCopia(d)
        p.directoryURL = d.url.deletingLastPathComponent()
        p.canCreateDirectories = true
        guard p.runModal() == .OK, let dest = p.url else { return }
        messaggio = "Saving…"
        ControllaFile.prepara(d) { r in
            do {
                try r.get().write(to: dest, options: .atomic)
                salvata = dest
                messaggio = "Saved. Attach this copy to the AI instead of the original."
            } catch {
                messaggio = "Could not save: " + error.localizedDescription
            }
        }
    }

    private func copiaPerAI(_ d: LettoreFile.Documento) {
        messaggio = "Preparing…"
        ControllaFile.copiaTemporanea(d) { r in
            switch r {
            case .success(let u):
                Appunti.scriviFile([u])
                messaggio = "Copied. Paste it (⌘V) into the AI chat to attach the masked file. The temporary copy is deleted after 15 minutes."
            case .failure(let e):
                messaggio = "Could not prepare the copy: " + e.localizedDescription
            }
        }
    }

    private func svuota() {
        esito = nil
        errore = ""
        messaggio = ""
        salvata = nil
    }
}

private struct RigaFile: Identifiable {
    let testo: String
    let categoria: String
    var id: String { testo }
}
