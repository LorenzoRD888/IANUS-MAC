import AppKit
import Compression
import PDFKit

/// Legge i file sul Mac (mai in rete) per trovare i dati sensibili e preparare una copia mascherata.
/// Il file originale non viene mai modificato; il testo letto resta solo in memoria.
enum LettoreFile {
    enum Tipo {
        case testo
        case attribuito(NSAttributedString.DocumentType)   // Word, RTF, OpenDocument, HTML: si riscrive nello stesso formato
        case pdf
        case foglio
        case presentazione
        case iwork          // Pages: si legge il testo, la copia diventa un documento Word
    }

    struct Documento {
        let url: URL
        let tipo: Tipo
        let testo: String
        let attribuito: NSAttributedString?
        let fogli: Int

        /// Che file diventa la copia mascherata.
        var formatoCopia: String {
            switch tipo {
            case .attribuito: return url.pathExtension.lowercased() == "htm" ? "html" : url.pathExtension.lowercased()
            case .testo: return LettoreFile.testuali.contains(url.pathExtension.lowercased()) ? url.pathExtension.lowercased() : "txt"
            case .foglio: return fogli == 1 ? "csv" : "txt"
            case .pdf, .presentazione: return "txt"
            case .iwork: return "docx"
            }
        }
    }

    enum Errore: LocalizedError {
        case nonSupportato(String), illeggibile(String), troppoGrande(String), motore
        var errorDescription: String? {
            switch self {
            case .nonSupportato(let e): return "IANUS cannot read .\(e) files yet."
            case .illeggibile(let n): return "IANUS could not read “\(n)”."
            case .troppoGrande(let n): return "“\(n)” is too large to check (max 30 MB)."
            case .motore: return "IANUS is still loading its dictionaries. Try again in a moment."
            }
        }
    }

    static let testuali: Set<String> = ["txt", "text", "md", "markdown", "csv", "tsv", "json", "xml", "yaml", "yml",
                                        "log", "ini", "sql", "tex"]
    static let supportate: Set<String> = testuali.union(["docx", "doc", "rtf", "odt", "html", "htm", "pdf", "xlsx", "pptx", "pages"])

    static func supportato(_ url: URL) -> Bool { return supportate.contains(url.pathExtension.lowercased()) }

    /// Da chiamare sul filo principale (Word e HTML lo richiedono).
    static func leggi(_ url: URL) throws -> Documento {
        let ext = url.pathExtension.lowercased()
        let nome = url.lastPathComponent
        guard supportate.contains(ext) else { throw Errore.nonSupportato(ext) }
        let dim = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if dim > 30_000_000 { throw Errore.troppoGrande(nome) }
        switch ext {
        case "pages":
            guard let t = IWork.testo(url) else { throw Errore.illeggibile(nome) }
            return Documento(url: url, tipo: .iwork, testo: t, attribuito: nil, fogli: 0)
        case "pdf":
            guard let d = PDFDocument(url: url) else { throw Errore.illeggibile(nome) }
            return Documento(url: url, tipo: .pdf, testo: d.string ?? "", attribuito: nil, fogli: 0)
        case "xlsx":
            guard let z = ArchivioZip(url) else { throw Errore.illeggibile(nome) }
            let (t, n) = Office.foglio(z)
            return Documento(url: url, tipo: .foglio, testo: t, attribuito: nil, fogli: n)
        case "pptx":
            guard let z = ArchivioZip(url) else { throw Errore.illeggibile(nome) }
            return Documento(url: url, tipo: .presentazione, testo: Office.presentazione(z), attribuito: nil, fogli: 0)
        case "docx", "doc", "rtf", "odt", "html", "htm":
            let tipo: NSAttributedString.DocumentType
            switch ext {
            case "docx": tipo = .officeOpenXML
            case "doc": tipo = .docFormat
            case "rtf": tipo = .rtf
            case "odt": tipo = .openDocument
            default: tipo = .html
            }
            if let a = try? NSAttributedString(url: url, options: [.documentType: tipo], documentAttributes: nil) {
                return Documento(url: url, tipo: .attribuito(tipo), testo: a.string, attribuito: a, fogli: 0)
            }
            if ext == "docx", let z = ArchivioZip(url), let x = z.dati("word/document.xml") {
                return Documento(url: url, tipo: .testo, testo: TestoXML.estrai(x), attribuito: nil, fogli: 0)
            }
            throw Errore.illeggibile(nome)
        default:
            let d = try Data(contentsOf: url)
            let t = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
            return Documento(url: url, tipo: .testo, testo: t, attribuito: nil, fogli: 0)
        }
    }

    /// I byte della copia mascherata: stesso formato per Word, RTF, ODT, HTML e testo;
    /// testo semplice per PDF e presentazioni, CSV per i fogli di calcolo.
    static func copiaMascherata(_ d: Documento, sostituzioni: [(Trovato, String)]) throws -> Data {
        if case .attribuito(let tipo) = d.tipo, let a = d.attribuito {
            let m = NSMutableAttributedString(attributedString: a)
            for (t, s) in sostituzioni.sorted(by: { $0.0.inizio > $1.0.inizio }) {
                let r = NSRange(location: t.inizio, length: t.fine - t.inizio)
                if r.location >= 0 && NSMaxRange(r) <= m.length { m.replaceCharacters(in: r, with: s) }
            }
            var attributi: [NSAttributedString.DocumentAttributeKey: Any] = [.documentType: tipo]
            if tipo == .html { attributi[.characterEncoding] = String.Encoding.utf8.rawValue }
            return try m.data(from: NSRange(location: 0, length: m.length), documentAttributes: attributi)
        }
        let testo = applica(d.testo, sostituzioni)
        if case .iwork = d.tipo {
            let a = NSAttributedString(string: testo, attributes: [.font: NSFont(name: "Helvetica Neue", size: 12) ?? NSFont.systemFont(ofSize: 12)])
            return try a.data(from: NSRange(location: 0, length: a.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
        }
        return Data(testo.utf8)
    }

    static func applica(_ testo: String, _ sost: [(Trovato, String)]) -> String {
        let ns = testo as NSString
        var out = ""
        var pos = 0
        for (t, s) in sost.sorted(by: { $0.0.inizio < $1.0.inizio }) where t.inizio >= pos && t.fine <= ns.length {
            out += ns.substring(with: NSRange(location: pos, length: t.inizio - pos)) + s
            pos = t.fine
        }
        return out + ns.substring(from: pos)
    }
}

// MARK: - Controllo e copie (usati dalla finestra e dall'incolla protetto)

enum ControllaFile {
    struct Esito {
        let url: URL
        let documento: LettoreFile.Documento?
        let trovati: [Trovato]
        let errore: String?
        var unici: [String] { return Array(Set(trovati.map { $0.testo })).sorted() }
    }

    /// Cartella delle copie mascherate da allegare: si svuota da sola.
    static let cartellaCopie = FileManager.default.temporaryDirectory.appendingPathComponent("IANUS masked copies", isDirectory: true)

    static func pulisci() { try? FileManager.default.removeItem(at: cartellaCopie) }

    /// Legge i file e cerca i dati sensibili (la ricerca gira in sottofondo).
    static func analizza(_ urls: [URL], _ fatto: @escaping ([Esito]) -> Void) {
        let s = Servizio.condiviso
        guard let m = s.motore else {
            fatto(urls.map { Esito(url: $0, documento: nil, trovati: [], errore: LettoreFile.Errore.motore.localizedDescription) })
            return
        }
        let attive = s.imp.attive
        let letti: [(URL, LettoreFile.Documento?, String?)] = urls.map { u in
            do { return (u, try LettoreFile.leggi(u), nil) } catch { return (u, nil, error.localizedDescription) }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let esiti = letti.map { (u, d, e) in
                Esito(url: u, documento: d, trovati: d.map { m.daMascherare($0.testo, attive: attive) } ?? [], errore: e)
            }
            DispatchQueue.main.async { fatto(esiti) }
        }
    }

    /// Prepara la copia mascherata (stessi segnaposto del resto di Ianus, cosi' la risposta si puo' ripristinare).
    static func prepara(_ d: LettoreFile.Documento, _ fatto: @escaping (Result<Data, Error>) -> Void) {
        let s = Servizio.condiviso
        guard let m = s.motore else { fatto(.failure(LettoreFile.Errore.motore)); return }
        let attive = s.imp.attive
        let livello = max(2, s.imp.livello)
        var stato = ArchivioSegnaposto.carica()
        DispatchQueue.global(qos: .userInitiated).async {
            let sost = m.sostituzioni(d.testo, attive: attive, stato: &stato, livello: livello)
            let pronto = stato
            DispatchQueue.main.async {
                ArchivioSegnaposto.salva(pronto)
                fatto(Result<Data, Error> { try LettoreFile.copiaMascherata(d, sostituzioni: sost) })
            }
        }
    }

    /// Nome della copia: anche il nome del file puo' contenere un cliente, quindi si maschera pure quello.
    static func nomeCopia(_ d: LettoreFile.Documento) -> String {
        let base = d.url.deletingPathExtension().lastPathComponent
        let sicuro = Servizio.condiviso.maschera(base)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return sicuro + " (masked)." + d.formatoCopia
    }

    /// Scrive la copia in una cartella temporanea (cancellata dopo 15 minuti) e ne restituisce l'indirizzo.
    static func copiaTemporanea(_ d: LettoreFile.Documento, _ fatto: @escaping (Result<URL, Error>) -> Void) {
        prepara(d) { r in
            fatto(Result<URL, Error> {
                let dati = try r.get()
                let cartella = cartellaCopie.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
                let u = cartella.appendingPathComponent(nomeCopia(d))
                try dati.write(to: u, options: .atomic)
                DispatchQueue.main.asyncAfter(deadline: .now() + 15 * 60) { try? FileManager.default.removeItem(at: cartella) }
                return u
            })
        }
    }
}

// MARK: - File negli appunti

extension Appunti {
    /// I file copiati nel Finder (⌘C su un file).
    static var file: [URL] {
        let pb = NSPasteboard.general
        guard pb.types?.contains(.fileURL) == true else { return [] }
        return (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    /// Mette negli appunti dei file (per incollarli come allegato), solo su questo Mac.
    static func scriviFile(_ urls: [URL]) {
        let pb = NSPasteboard.general
        _ = pb.prepareForNewContents(with: .currentHostOnly)
        pb.writeObjects(urls.map { $0 as NSURL })
        let vecchio = NSPasteboard.PasteboardType("NSFilenamesPboardType")   // alcune app leggono ancora questo
        pb.addTypes([vecchio], owner: nil)
        pb.setPropertyList(urls.map { $0.path }, forType: vecchio)
    }
}
