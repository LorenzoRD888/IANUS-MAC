import Compression
import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(PDFKit)
import PDFKit
#endif

/// Lettori di documenti condivisi da Mac e iPhone: tutto in memoria, sul dispositivo, senza rete.
/// Word, Excel, PowerPoint e Pages sono archivi zip; il testo si estrae senza programmi esterni.
enum Documenti {
    static let testuali: Set<String> = ["txt", "text", "md", "markdown", "csv", "tsv", "json", "xml", "yaml", "yml",
                                        "log", "ini", "sql", "tex"]
    static let supportate: Set<String> = testuali.union(["docx", "rtf", "html", "htm", "pdf", "xlsx", "pptx", "pages"])

    enum Errore: LocalizedError {
        case nonSupportato(String), illeggibile(String), troppoGrande(String)
        var errorDescription: String? {
            switch self {
            case .nonSupportato(let e): return "Ianus cannot read .\(e) files yet."
            case .illeggibile(let n): return "Ianus could not read “\(n)”."
            case .troppoGrande(let n): return "“\(n)” is too large to check (max 30 MB)."
            }
        }
    }

    /// Solo il testo (iPhone). Il Mac usa LettoreFile, che tiene anche la formattazione per la copia.
    static func testo(_ url: URL) throws -> String {
        let ext = url.pathExtension.lowercased()
        let nome = url.lastPathComponent
        guard supportate.contains(ext) else { throw Errore.nonSupportato(ext) }
        let dim = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if dim > 30_000_000 { throw Errore.troppoGrande(nome) }
        switch ext {
        case "pages":
            guard let t = IWork.testo(url) else { throw Errore.illeggibile(nome) }
            return t
        case "pdf":
            #if canImport(PDFKit)
            guard let d = PDFDocument(url: url) else { throw Errore.illeggibile(nome) }
            return d.string ?? ""
            #else
            throw Errore.nonSupportato(ext)
            #endif
        case "docx":
            guard let z = ArchivioZip(url), let x = z.dati("word/document.xml") else { throw Errore.illeggibile(nome) }
            return TestoXML.estrai(x)
        case "xlsx":
            guard let z = ArchivioZip(url) else { throw Errore.illeggibile(nome) }
            return Office.foglio(z).0
        case "pptx":
            guard let z = ArchivioZip(url) else { throw Errore.illeggibile(nome) }
            return Office.presentazione(z)
        case "rtf", "html", "htm":
            let tipo: NSAttributedString.DocumentType = ext == "rtf" ? .rtf : .html
            guard let a = try? NSAttributedString(url: url, options: [.documentType: tipo], documentAttributes: nil) else {
                throw Errore.illeggibile(nome)
            }
            return a.string
        default:
            let d = try Data(contentsOf: url)
            return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
        }
    }
}

// MARK: - Pages (iWork): il testo sta in Index/Document.iwa, compresso con Snappy, in formato protobuf

enum IWork {
    static func testo(_ url: URL) -> String? {
        var iwa: Data?
        var cartella: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &cartella), cartella.boolValue {
            // vecchio formato "pacchetto": una cartella
            let dentro = url.appendingPathComponent("Index/Document.iwa")
            if let d = try? Data(contentsOf: dentro) {
                iwa = d
            } else if let z = ArchivioZip(url.appendingPathComponent("Index.zip")) {
                iwa = z.dati("Index/Document.iwa")
            }
        } else if let z = ArchivioZip(url) {
            iwa = z.dati("Index/Document.iwa")
        }
        guard let d = iwa, let chiaro = decomprimi([UInt8](d)) else { return nil }
        let t = stringhe(chiaro)
        return t.isEmpty ? nil : t
    }

    /// Blocchi IWA: 1 byte (0) + 3 byte di lunghezza, poi Snappy senza controllo.
    private static func decomprimi(_ b: [UInt8]) -> [UInt8]? {
        var out: [UInt8] = []
        var i = 0
        while i + 4 <= b.count {
            let l = Int(b[i + 1]) | Int(b[i + 2]) << 8 | Int(b[i + 3]) << 16
            guard i + 4 + l <= b.count, let pezzo = snappy(Array(b[(i + 4)..<(i + 4 + l)])) else { return out.isEmpty ? nil : out }
            out += pezzo
            i += 4 + l
        }
        return out
    }

    private static func snappy(_ b: [UInt8]) -> [UInt8]? {
        var i = 0
        var totale = 0, sh = 0
        while i < b.count {
            let c = Int(b[i]); i += 1
            totale |= (c & 0x7f) << sh; sh += 7
            if c < 0x80 { break }
            if sh > 35 { return nil }
        }
        guard totale < 200_000_000 else { return nil }
        var out = [UInt8]()
        out.reserveCapacity(totale)
        while i < b.count {
            let t = Int(b[i]); i += 1
            switch t & 3 {
            case 0:
                var l = t >> 2
                if l >= 60 {
                    let nb = l - 59
                    guard i + nb <= b.count else { return nil }
                    l = 0
                    for k in 0..<nb { l |= Int(b[i + k]) << (8 * k) }
                    i += nb
                }
                l += 1
                guard i + l <= b.count else { return nil }
                out += b[i..<(i + l)]
                i += l
            default:
                var l = 0, off = 0
                if t & 3 == 1 {
                    guard i < b.count else { return nil }
                    l = ((t >> 2) & 7) + 4; off = ((t >> 5) << 8) | Int(b[i]); i += 1
                } else if t & 3 == 2 {
                    guard i + 2 <= b.count else { return nil }
                    l = (t >> 2) + 1; off = Int(b[i]) | Int(b[i + 1]) << 8; i += 2
                } else {
                    guard i + 4 <= b.count else { return nil }
                    l = (t >> 2) + 1
                    off = Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24; i += 4
                }
                guard off > 0, off <= out.count else { return nil }
                for _ in 0..<l { out.append(out[out.count - off]) }
            }
        }
        return out
    }

    /// I testi del documento: le stringhe protobuf lunghe, leggibili, nell'ordine in cui compaiono.
    private static func stringhe(_ d: [UInt8]) -> String {
        var trovate: [String] = []
        var i = 0
        while i + 2 < d.count {
            if d[i] & 7 == 2 && d[i] >> 3 > 0 {
                var l = 0, sh = 0, j = i + 1
                while j < d.count && sh < 35 {
                    let c = Int(d[j]); j += 1
                    l |= (c & 0x7f) << sh; sh += 7
                    if c < 0x80 { break }
                }
                if l >= 20 && j + l <= d.count && d[j] >= 0x20,
                   let t = String(bytes: d[j..<(j + l)], encoding: .utf8), leggibile(t) {
                    trovate.append(t.replacingOccurrences(of: "\u{FFFC}", with: "")
                                    .replacingOccurrences(of: "\u{2028}", with: "\n")
                                    .replacingOccurrences(of: "\u{2029}", with: "\n"))
                    i = j + l
                    continue
                }
            }
            i += 1
        }
        return trovate.joined(separator: "\n\n")
    }

    private static func leggibile(_ t: String) -> Bool {
        let u = t.unicodeScalars
        let buoni = u.filter { !CharacterSet.controlCharacters.contains($0) || $0 == "\n" || $0 == "\t" }.count
        let lettere = u.filter { CharacterSet.letters.contains($0) }.count
        // una frase vera ha degli spazi (cosi' si scartano identificativi e nomi di modelli)
        return t.contains(" ") && Double(buoni) / Double(max(1, u.count)) > 0.97 && lettere * 3 >= u.count
    }
}

// MARK: - Office: Excel e PowerPoint (sono archivi zip con dentro XML)

enum Office {
    /// Excel: ogni foglio diventa CSV; se ci sono piu' fogli, uno dopo l'altro con il titolo.
    static func foglio(_ z: ArchivioZip) -> (String, Int) {
        let condivise = z.dati("xl/sharedStrings.xml").map { StringheCondivise.estrai($0) } ?? []
        let nomiFogli = z.dati("xl/workbook.xml").map { NomiFogli.estrai($0) } ?? []
        let fogli = ordinati(z.nomi, prefisso: "xl/worksheets/sheet")
        var parti: [String] = []
        for (i, f) in fogli.enumerated() {
            guard let x = z.dati(f) else { continue }
            let csv = CelleFoglio.csv(x, condivise: condivise)
            if fogli.count == 1 {
                parti.append(csv)
            } else {
                let titolo = i < nomiFogli.count && nomiFogli.count == fogli.count ? nomiFogli[i] : "Sheet \(i + 1)"
                parti.append("## " + titolo + "\n" + csv)
            }
        }
        return (parti.joined(separator: "\n\n"), fogli.count)
    }

    static func presentazione(_ z: ArchivioZip) -> String {
        let slide = ordinati(z.nomi, prefisso: "ppt/slides/slide")
        var parti: [String] = []
        for (i, s) in slide.enumerated() {
            guard let x = z.dati(s) else { continue }
            parti.append("--- Slide \(i + 1) ---\n" + TestoXML.estrai(x).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return parti.joined(separator: "\n\n")
    }

    /// "…/sheet2.xml" prima di "…/sheet10.xml".
    private static func ordinati(_ nomi: [String], prefisso: String) -> [String] {
        func numero(_ n: String) -> Int {
            return Int(n.dropFirst(prefisso.count).prefix { $0.isNumber }) ?? 0
        }
        return nomi.filter { $0.hasPrefix(prefisso) && $0.hasSuffix(".xml") && !$0.dropFirst(prefisso.count).contains("/") }
            .sorted { numero($0) < numero($1) }
    }
}

private func nomeLocale(_ e: String) -> String {
    return e.split(separator: ":").last.map(String.init) ?? e
}

/// Testo di Word e PowerPoint: gli elementi <t>, a capo alla fine di ogni paragrafo <p>.
final class TestoXML: NSObject, XMLParserDelegate {
    private var out = ""
    private var dentro = false

    static func estrai(_ d: Data) -> String {
        let p = XMLParser(data: d)
        let t = TestoXML()
        p.delegate = t
        p.parse()
        return t.out
    }

    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        switch nomeLocale(e) {
        case "t": dentro = true
        case "tab": out += "\t"
        case "br": out += "\n"
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        switch nomeLocale(e) {
        case "t": dentro = false
        case "p": out += "\n"
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { if dentro { out += s } }
}

/// Excel: le stringhe condivise (xl/sharedStrings.xml).
final class StringheCondivise: NSObject, XMLParserDelegate {
    private var out: [String] = []
    private var corrente = ""
    private var dentro = false
    private var fonetica = false

    static func estrai(_ d: Data) -> [String] {
        let p = XMLParser(data: d)
        let s = StringheCondivise()
        p.delegate = s
        p.parse()
        return s.out
    }

    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        switch nomeLocale(e) {
        case "si": corrente = ""
        case "t": dentro = !fonetica
        case "rPh": fonetica = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        switch nomeLocale(e) {
        case "si": out.append(corrente)
        case "t": dentro = false
        case "rPh": fonetica = false
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { if dentro { corrente += s } }
}

/// Excel: i nomi dei fogli (xl/workbook.xml), nell'ordine.
final class NomiFogli: NSObject, XMLParserDelegate {
    private var out: [String] = []

    static func estrai(_ d: Data) -> [String] {
        let p = XMLParser(data: d)
        let n = NomiFogli()
        p.delegate = n
        p.parse()
        return n.out
    }

    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        if nomeLocale(e) == "sheet", let n = attributes["name"] { out.append(n) }
    }
}

/// Excel: le celle di un foglio, trasformate in CSV.
final class CelleFoglio: NSObject, XMLParserDelegate {
    private let condivise: [String]
    private var righe: [Int: [Int: String]] = [:]
    private var rif = ""
    private var tipo = ""
    private var valore = ""
    private var dentro = false
    private var rigaCorrente = 0
    private var colonnaCorrente = 0

    init(condivise: [String]) { self.condivise = condivise }

    static func csv(_ d: Data, condivise: [String]) -> String {
        let p = XMLParser(data: d)
        let c = CelleFoglio(condivise: condivise)
        p.delegate = c
        p.parse()
        return c.testo()
    }

    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        switch nomeLocale(e) {
        case "row":
            if let r = attributes["r"], let n = Int(r) { rigaCorrente = n } else { rigaCorrente += 1 }
            colonnaCorrente = 0
        case "c":
            rif = attributes["r"] ?? ""
            tipo = attributes["t"] ?? ""
            valore = ""
        case "v", "t": dentro = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        switch nomeLocale(e) {
        case "v", "t": dentro = false
        case "c":
            let (riga, colonna) = posizione(rif)
            var v = valore
            if tipo == "s", let i = Int(v.trimmingCharacters(in: .whitespaces)), i >= 0, i < condivise.count { v = condivise[i] }
            if !v.isEmpty { righe[riga, default: [:]][colonna] = v }
            colonnaCorrente = colonna + 1
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { if dentro { valore += s } }

    /// "C12" -> (12, 2)
    private func posizione(_ r: String) -> (Int, Int) {
        var col = 0
        var cifre = ""
        for ch in r.uppercased() {
            if let a = ch.asciiValue, a >= 65, a <= 90 { col = col * 26 + Int(a - 64) } else if ch.isNumber { cifre.append(ch) }
        }
        let riga = Int(cifre) ?? rigaCorrente
        return (riga, col > 0 ? col - 1 : colonnaCorrente)
    }

    private func testo() -> String {
        guard let ultima = righe.keys.max() else { return "" }
        let prima = righe.keys.min() ?? 1
        var out: [String] = []
        for r in prima...ultima {
            let celle = righe[r] ?? [:]
            let n = (celle.keys.max() ?? -1) + 1
            out.append((0..<n).map { CelleFoglio.campo(celle[$0] ?? "") }.joined(separator: ","))
        }
        return out.joined(separator: "\n")
    }

    private static func campo(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}

// MARK: - Lettore zip minimo (solo lettura, solo in memoria)

struct ArchivioZip {
    private let b: [UInt8]
    private var indice: [String: (metodo: UInt16, compresso: Int, dimensione: Int, offset: Int)] = [:]

    init?(_ url: URL) {
        guard let d = try? Data(contentsOf: url), d.count > 22 else { return nil }
        b = [UInt8](d)
        // fine della directory centrale: dal fondo del file
        var fine = -1
        var i = b.count - 22
        let limite = max(0, b.count - 22 - 65_535)
        while i >= limite {
            if u32(i) == 0x0605_4b50 { fine = i; break }
            i -= 1
        }
        guard fine >= 0 else { return nil }
        let n = Int(u16(fine + 10))
        var p = Int(u32(fine + 16))
        for _ in 0..<n {
            guard p >= 0, p + 46 <= b.count, u32(p) == 0x0201_4b50 else { break }
            let ln = Int(u16(p + 28)), le = Int(u16(p + 30)), lc = Int(u16(p + 32))
            guard p + 46 + ln <= b.count else { break }
            let nome = String(decoding: b[(p + 46)..<(p + 46 + ln)], as: UTF8.self)
            indice[nome] = (u16(p + 10), Int(u32(p + 20)), Int(u32(p + 24)), Int(u32(p + 42)))
            p += 46 + ln + le + lc
        }
        if indice.isEmpty { return nil }
    }

    var nomi: [String] { return Array(indice.keys) }

    func dati(_ nome: String) -> Data? {
        guard let v = indice[nome], v.offset >= 0, v.offset + 30 <= b.count, u32(v.offset) == 0x0403_4b50 else { return nil }
        let inizio = v.offset + 30 + Int(u16(v.offset + 26)) + Int(u16(v.offset + 28))
        guard inizio + v.compresso <= b.count, v.dimensione < 300_000_000 else { return nil }
        let sorgente = Array(b[inizio..<(inizio + v.compresso)])
        if v.metodo == 0 { return Data(sorgente) }
        guard v.metodo == 8 else { return nil }
        if v.dimensione == 0 { return Data() }
        var out = [UInt8](repeating: 0, count: v.dimensione)
        let scritti = compression_decode_buffer(&out, v.dimensione, sorgente, v.compresso, nil, COMPRESSION_ZLIB)
        return scritti == v.dimensione ? Data(out) : nil
    }

    private func u16(_ i: Int) -> UInt16 { return UInt16(b[i]) | UInt16(b[i + 1]) << 8 }
    private func u32(_ i: Int) -> UInt32 {
        return UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }
}


// MARK: - Elenchi di parole da importare nel dizionario (Mac e iPhone)

enum ElencoParole {
    /// Intestazioni da saltare nella prima riga.
    private static let intestazioni: Set<String> = ["nome", "name", "names", "company", "companies", "azienda", "aziende",
        "ragione sociale", "cliente", "clienti", "fornitore", "fornitori", "customer", "supplier", "word", "words", "parola", "parole"]

    /// Da un file: Excel e CSV -> la prima colonna; testo, Word, PDF, Pages -> una parola o un nome per riga.
    static func da(_ url: URL) throws -> [String] {
        let ext = url.pathExtension.lowercased()
        if ext == "xlsx" {
            guard let z = ArchivioZip(url) else { throw Documenti.Errore.illeggibile(url.lastPathComponent) }
            return primaColonna(Office.foglio(z).0)
        }
        if ext == "csv" || ext == "tsv" {
            let d = try Data(contentsOf: url)
            return primaColonna(String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? "")
        }
        return daTesto(try Documenti.testo(url))
    }

    /// Da un testo incollato: una voce per riga (o separate da punto e virgola).
    static func daTesto(_ t: String) -> [String] {
        let pezzi = t.components(separatedBy: CharacterSet(charactersIn: "\n\r;"))
        return pulisci(pezzi)
    }

    private static func primaColonna(_ csv: String) -> [String] {
        var out: [String] = []
        for riga in csv.components(separatedBy: CharacterSet.newlines) where !riga.hasPrefix("## ") {
            var campo = ""
            var virgolette = false
            for c in riga {
                if c == "\"" { virgolette.toggle(); continue }
                if !virgolette && (c == "," || c == ";" || c == "\t") { break }
                campo.append(c)
            }
            out.append(campo)
        }
        return pulisci(out)
    }

    private static func pulisci(_ pezzi: [String]) -> [String] {
        var visti = Set<String>()
        var out: [String] = []
        for (i, p) in pezzi.enumerated() {
            let v = p.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "•-–*·")))
            guard v.count >= 2, v.count <= 80 else { continue }
            if i < 2 && intestazioni.contains(v.lowercased()) { continue }
            if visti.insert(v.lowercased()).inserted { out.append(v) }
        }
        return out
    }
}
