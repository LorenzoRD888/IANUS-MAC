import CommonCrypto
import CryptoKit
import Foundation
import Security

/// Una voce di dizionario: materia prima, fornitore, cliente o azienda.
struct Voce {
    var nome: String
    var categoria: String          // MATERIA_PRIMA | FORNITORE | CLIENTE | AZIENDA
    var varianti: [String] = []
    var pubblico: Bool = false     // true = elenchi pubblici (PubChem, aziende note)
    var cas: String = ""
    var classe: String = ""        // famiglia funzionale per il livello 3 ("resina epossidica")
}

struct Marchio {
    var nome: String
    var fornitore: String
    var soloConCodice: Bool        // "Regal", "Ferro": parole normali, valgono solo con un codice
    var classe: String
}

enum Cartelle {
    /// Dati PERSONALI: fuori dall'app, cifrati, esclusi dai backup.
    static var dati: URL {
        if let p = ProcessInfo.processInfo.environment["IANUS_DATI"], !p.isEmpty {
            return URL(fileURLWithPath: p)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Ianus")
    }
    /// Vecchi file in chiaro (versione Python): si importano una volta e poi si cancellano.
    static var dizionariVecchi: URL { return dati.appendingPathComponent("dizionari") }
    static var segnapostoVecchio: URL { return dati.appendingPathComponent("segnaposto.json") }
    static var fileSegnaposto: URL { return dati.appendingPathComponent("segnaposto.ianus") }
    static var fileDizionari: URL { return dati.appendingPathComponent("dizionari.ianus") }
    static var fileImpostazioni: URL { return dati.appendingPathComponent("impostazioni.json") }

    static let filePersonali = ["materie_prime.csv", "fornitori.csv", "clienti.csv"]

    /// Crea la cartella (solo per te: permessi 700), la esclude dai backup e importa i vecchi file in chiaro.
    static func prepara() {
        let fm = FileManager.default
        try? fm.createDirectory(at: dati, withIntermediateDirectories: true)
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dati.path)
        Cassaforte.escludiDaiBackup(dati)
        _ = ArchivioDizionari.carica()   // al primo avvio: importa i CSV e li cancella
    }

    /// File pubblico incluso nell'app.
    static func risorsa(_ nome: String, _ est: String) -> URL? {
        return Bundle.main.url(forResource: nome, withExtension: est)
    }
}

// MARK: - Cassaforte

/// Cifra i dati personali (tabella dei segnaposto, tuoi dizionari) con AES-256-GCM.
/// La chiave sta nel Portachiavi del Mac, legata a questo Mac: senza il Mac sbloccato i file sono illeggibili.
enum Cassaforte {
    private static let servizio = "it.ianus.cassaforte"
    private static let conto = "chiave-dati-personali"
    private static var chiaveInMemoria: SymmetricKey?
    /// true se il Portachiavi non ha accettato la chiave: i dati restano solo finche' Ianus e' aperto.
    private(set) static var soloInMemoria = false
    /// false (predefinito): Ianus non tocca mai il Portachiavi e non salva nulla su disco.
    /// Diventa true solo se lo attivi tu in Settings.
    static var attiva = false

    /// Prova ad aprire la chiave (qui macOS puo' chiedere il permesso del Portachiavi).
    static func provaChiave() -> Bool {
        soloInMemoria = false
        chiaveInMemoria = nil
        _ = chiave
        return !soloInMemoria
    }

    static var chiave: SymmetricKey {
        if let k = chiaveInMemoria { return k }
        if let d = leggiChiave() {
            let k = SymmetricKey(data: d)
            chiaveInMemoria = k
            return k
        }
        let k = SymmetricKey(size: .bits256)
        if !salvaChiave(k.withUnsafeBytes { Data($0) }) {
            soloInMemoria = true
            NSLog("Ianus: Portachiavi non disponibile, i dati personali non verranno salvati su disco")
        }
        chiaveInMemoria = k
        return k
    }

    private static func query(_ protezioneDati: Bool) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: servizio,
                                kSecAttrAccount as String: conto]
        if protezioneDati { q[kSecUseDataProtectionKeychain as String] = true }
        return q
    }

    private static func leggiChiave() -> Data? {
        for protezione in [true, false] {
            var q = query(protezione)
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var r: CFTypeRef?
            if SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data, d.count == 32 { return d }
        }
        return nil
    }

    private static func salvaChiave(_ d: Data) -> Bool {
        // prima il Portachiavi moderno (solo questo Mac, solo da sbloccato), poi quello classico
        var q = query(true)
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        q[kSecAttrLabel as String] = "Ianus – personal data key"
        if SecItemAdd(q as CFDictionary, nil) == errSecSuccess { return true }
        var c = query(false)
        c[kSecValueData as String] = d
        c[kSecAttrLabel as String] = "Ianus – personal data key"
        return SecItemAdd(c as CFDictionary, nil) == errSecSuccess
    }

    static func scrivi(_ dati: Data, in url: URL) -> Bool {
        if !attiva || soloInMemoria { return false }
        guard let c = try? AES.GCM.seal(dati, using: chiave).combined else { return false }
        do {
            try c.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            escludiDaiBackup(url)
            return true
        } catch {
            return false
        }
    }

    static func leggi(_ url: URL) -> Data? {
        guard attiva, FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let d = try? Data(contentsOf: url), let box = try? AES.GCM.SealedBox(combined: d) else { return nil }
        return try? AES.GCM.open(box, using: chiave)
    }

    /// Cancella un file sovrascrivendolo prima con zeri. Sugli SSD non e' una garanzia assoluta
    /// (il disco puo' tenere copie interne): per questo serve anche FileVault.
    static func distruggi(_ url: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        let n = ((try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        if n > 0, let h = try? FileHandle(forWritingTo: url) {
            h.write(Data(count: n))
            try? h.synchronize()
            try? h.close()
        }
        try? fm.removeItem(at: url)
    }

    static func escludiDaiBackup(_ url: URL) {
        var u = url
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
    }
}

// MARK: - I tuoi dizionari (cifrati)

struct VocePersonale: Codable, Hashable, Identifiable {
    var id = UUID()
    var nome: String
    var varianti: [String] = []
    var classe: String = ""

    enum CodingKeys: String, CodingKey { case nome, varianti, classe }
}

extension VocePersonale {
    /// Lettura tollerante: una voce salvata da una versione precedente (senza "varianti" o "classe")
    /// si legge lo stesso. Prima un campo mancante faceva sparire TUTTO il dizionario dalla lista.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nome = (try? c.decodeIfPresent(String.self, forKey: .nome)) ?? ""
        varianti = (try? c.decodeIfPresent([String].self, forKey: .varianti)) ?? []
        classe = (try? c.decodeIfPresent(String.self, forKey: .classe)) ?? ""
    }
}

struct DizionarioPersonale: Codable {
    var clienti: [VocePersonale] = []
    var fornitori: [VocePersonale] = []
    var materiePrime: [VocePersonale] = []
}

enum ArchivioDizionari {
    private static var cache: DizionarioPersonale?
    /// Cresce a ogni modifica: serve al motore per sapere quando ricaricare.
    private(set) static var versione = 0

    static func carica() -> DizionarioPersonale {
        if let c = cache { return c }
        if let d = Cassaforte.leggi(Cartelle.fileDizionari),
           var v = try? JSONDecoder().decode(DizionarioPersonale.self, from: d) {
            // clienti e fornitori diventano un solo elenco di aziende (niente si perde)
            if !v.fornitori.isEmpty {
                for f in v.fornitori where !v.clienti.contains(where: { Testo.normalizza($0.nome) == Testo.normalizza(f.nome) }) {
                    v.clienti.append(f)
                }
                v.fornitori = []
                cache = v
                salva(v)
            }
            cache = v
            return v
        }
        let v = importa()
        cache = v
        return v
    }

    static func salva(_ v: DizionarioPersonale) {
        cache = v
        versione += 1
        if let d = try? JSONEncoder().encode(v) { _ = Cassaforte.scrivi(d, in: Cartelle.fileDizionari) }
    }

    /// Primo avvio: importa i vecchi CSV in chiaro (o gli esempi), li cifra e distrugge gli originali.
    private static func importa() -> DizionarioPersonale {
        var v = DizionarioPersonale()
        func leggiCSV(_ file: String) -> [VocePersonale] {
            let nome = (file as NSString).deletingPathExtension
            let vecchio = Cartelle.dizionariVecchi.appendingPathComponent(file)
            let url = FileManager.default.fileExists(atPath: vecchio.path) ? vecchio : Cartelle.risorsa(nome, "csv")
            guard let u = url else { return [] }
            return CSV.leggi(u).compactMap { r in
                let n = (r["nome"] ?? "").spazi
                if n.isEmpty { return nil }
                let var_ = (r["varianti"] ?? "").split(separator: ";").map { String($0).spazi }.filter { !$0.isEmpty }
                return VocePersonale(nome: n, varianti: var_, classe: (r["classe"] ?? "").spazi)
            }
        }
        v.clienti = leggiCSV("clienti.csv")
        v.fornitori = leggiCSV("fornitori.csv")
        v.materiePrime = leggiCSV("materie_prime.csv")
        salva(v)
        if Cassaforte.attiva && !Cassaforte.soloInMemoria && FileManager.default.fileExists(atPath: Cartelle.fileDizionari.path) {
            for f in Cartelle.filePersonali { Cassaforte.distruggi(Cartelle.dizionariVecchi.appendingPathComponent(f)) }
        }
        return v
    }

    /// Attivazione del salvataggio: unisce quello che hai in memoria con quanto gia' salvato su disco.
    fileprivate static func passaSuDisco() {
        let attuale = cache ?? DizionarioPersonale()
        cache = nil
        var v = carica()   // ora legge il file cifrato (o importa)
        func unisci(_ a: [VocePersonale], _ b: [VocePersonale]) -> [VocePersonale] {
            var nomi = Set(a.map { $0.nome.lowercased() })
            var r = a
            for e in b where !nomi.contains(e.nome.lowercased()) { r.append(e); nomi.insert(e.nome.lowercased()) }
            return r
        }
        v.clienti = unisci(v.clienti, attuale.clienti)
        v.fornitori = unisci(v.fornitori, attuale.fornitori)
        v.materiePrime = unisci(v.materiePrime, attuale.materiePrime)
        salva(v)
    }

    /// Copia in chiaro, solo se la chiedi tu (es. per un backup su chiavetta).
    static func esporta(in cartella: URL) {
        let v = carica()
        func scrivi(_ elenco: [VocePersonale], _ file: String) {
            var t = "nome,varianti,classe\n"
            for e in elenco {
                let campi = [e.nome, e.varianti.joined(separator: ";"), e.classe].map { c -> String in
                    c.contains(",") || c.contains("\"") ? "\"" + c.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : c
                }
                t += campi.joined(separator: ",") + "\n"
            }
            try? t.write(to: cartella.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        scrivi(v.clienti, "clienti.csv")
        scrivi(v.fornitori, "fornitori.csv")
        scrivi(v.materiePrime, "materie_prime.csv")
    }

    /// Aggiunge le voci di un CSV scelto da te (colonne nome,varianti[,classe]).
    static func importaCSV(_ url: URL, categoria: String) {
        var v = carica()
        let nuove = CSV.leggi(url).compactMap { r -> VocePersonale? in
            let n = (r["nome"] ?? "").spazi
            if n.isEmpty { return nil }
            return VocePersonale(nome: n, varianti: (r["varianti"] ?? "").split(separator: ";").map { String($0).spazi },
                                 classe: (r["classe"] ?? "").spazi)
        }
        switch categoria {
        case "MATERIA_PRIMA": v.materiePrime += nuove
        default: v.clienti += nuove   // aziende
        }
        salva(v)
    }
}

// MARK: - Mac <-> iPhone senza cloud

/// Il tuo dizionario da un dispositivo all'altro (AirDrop, cavo, chiavetta) senza iCloud e senza rete:
/// un file cifrato AES-256-GCM con una chiave ricavata (PBKDF2-SHA256) da un codice di 12 caratteri
/// che IANUS mostra una volta sola sul dispositivo che invia. Il codice non sta nel file:
/// chi trova il file senza il codice non legge niente. Chi riceve AGGIUNGE le voci (non cancella nulla).
enum PacchettoDizionario {
    struct Contenuto: Codable {
        var versione = 1
        var aziende: [VocePersonale] = []
        var materiePrime: [VocePersonale] = []
        var codici: [String] = []
        var consentite: [String] = []
        var totale: Int { return aziende.count + materiePrime.count + codici.count + consentite.count }
    }

    enum Errore: LocalizedError {
        case formato, codice
        var errorDescription: String? {
            switch self {
            case .formato: return "This is not an IANUS dictionary file."
            case .codice: return "Wrong code, or the file is damaged."
            }
        }
    }

    static let estensione = "ianusdict"
    private static let intestazione = Data("IANUSDIZ1".utf8)
    private static let iterazioni: UInt32 = 310_000
    /// Senza 0/O, 1/I/L: si legge e si scrive senza errori.
    private static let alfabeto = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// Es. "K7QM-3XPA-W9TD" (circa 59 bit casuali).
    static func nuovoCodice() -> String {
        var c = ""
        for i in 0..<12 {
            if i > 0 && i % 4 == 0 { c += "-" }
            c.append(alfabeto[Int.random(in: 0..<alfabeto.count)])
        }
        return c
    }

    /// Maiuscole, senza trattini e spazi: "k7qm 3xpa-w9td" vale come "K7QM-3XPA-W9TD".
    static func pulisci(_ codice: String) -> String {
        return String(codice.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    private static func chiave(_ codice: String, sale: Data) -> SymmetricKey? {
        let parola = Array(pulisci(codice).utf8)
        var out = [UInt8](repeating: 0, count: 32)
        let esito = sale.withUnsafeBytes { s -> Int32 in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                 parola.map { Int8(bitPattern: $0) }, parola.count,
                                 s.bindMemory(to: UInt8.self).baseAddress, sale.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterazioni,
                                 &out, out.count)
        }
        return esito == Int32(kCCSuccess) ? SymmetricKey(data: Data(out)) : nil
    }

    static func cifra(_ c: Contenuto, codice: String) throws -> Data {
        var sale = Data(count: 16)
        let ok = sale.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard ok == errSecSuccess, let k = chiave(codice, sale: sale) else { throw Errore.formato }
        let chiaro = try JSONEncoder().encode(c)
        guard let scatola = try AES.GCM.seal(chiaro, using: k, authenticating: intestazione).combined else { throw Errore.formato }
        return intestazione + sale + scatola
    }

    static func decifra(_ d: Data, codice: String) throws -> Contenuto {
        let n = intestazione.count
        guard d.count > n + 16 + 28, d.prefix(n) == intestazione else { throw Errore.formato }
        let sale = d.subdata(in: n..<(n + 16))
        let resto = d.subdata(in: (n + 16)..<d.count)
        guard let k = chiave(codice, sale: sale) else { throw Errore.codice }
        do {
            let chiaro = try AES.GCM.open(try AES.GCM.SealedBox(combined: resto), using: k, authenticating: intestazione)
            return try JSONDecoder().decode(Contenuto.self, from: chiaro)
        } catch {
            throw Errore.codice
        }
    }

    /// Aggiunge le voci nuove; se una voce c'e' gia' prende le varianti (e il tipo, se mancava). Quante nuove.
    static func unisci(_ esistenti: inout [VocePersonale], _ nuove: [VocePersonale]) -> Int {
        var aggiunte = 0
        for v in nuove where !v.nome.spazi.isEmpty {
            if let i = esistenti.firstIndex(where: { Testo.normalizza($0.nome) == Testo.normalizza(v.nome) }) {
                for x in v.varianti where !esistenti[i].varianti.contains(where: { Testo.normalizza($0) == Testo.normalizza(x) }) {
                    esistenti[i].varianti.append(x)
                }
                if esistenti[i].classe.isEmpty { esistenti[i].classe = v.classe }
            } else {
                esistenti.append(VocePersonale(nome: v.nome, varianti: v.varianti, classe: v.classe))
                aggiunte += 1
            }
        }
        return aggiunte
    }

    static func unisci(_ esistenti: inout [String], _ nuove: [String]) -> Int {
        var aggiunte = 0
        for x in nuove where !x.spazi.isEmpty && !esistenti.contains(where: { Testo.normalizza($0) == Testo.normalizza(x) }) {
            esistenti.append(x)
            aggiunte += 1
        }
        return aggiunte
    }

    /// File temporaneo da inviare (si cancella da solo dopo 15 minuti).
    static func fileTemporaneo(_ dati: Data) throws -> URL {
        let cartella = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        let u = cartella.appendingPathComponent("IANUS dictionary." + estensione)
        try dati.write(to: u, options: .atomic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 900) { try? FileManager.default.removeItem(at: cartella) }
        return u
    }
}

enum CSV {
    /// Legge un CSV (virgole, virgolette, BOM) come elenco di righe chiave -> valore.
    static func leggi(_ url: URL) -> [[String: String]] {
        guard var testo = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        if testo.hasPrefix("\u{FEFF}") { testo.removeFirst() }
        let righe = celle(testo)
        guard let intestazione = righe.first else { return [] }
        let chiavi = intestazione.map { $0.spazi }
        var out: [[String: String]] = []
        out.reserveCapacity(righe.count)
        for r in righe.dropFirst() {
            if r.count == 1 && r[0].isEmpty { continue }
            var d: [String: String] = [:]
            for (i, k) in chiavi.enumerated() where i < r.count {
                d[k] = r[i]
            }
            out.append(d)
        }
        return out
    }

    static func celle(_ testo: String) -> [[String]] {
        var righe: [[String]] = []
        var riga: [String] = []
        var campo = ""
        var tra = false
        var it = testo.unicodeScalars.makeIterator()
        var prossimo = it.next()
        while let c = prossimo {
            prossimo = it.next()
            if tra {
                if c == "\"" {
                    if prossimo == "\"" {
                        campo.unicodeScalars.append("\"")
                        prossimo = it.next()
                    } else {
                        tra = false
                    }
                } else {
                    campo.unicodeScalars.append(c)
                }
            } else {
                switch c {
                case "\"": tra = true
                case ",": riga.append(campo); campo = ""
                case "\r": break
                case "\n": riga.append(campo); righe.append(riga); riga = []; campo = ""
                default: campo.unicodeScalars.append(c)
                }
            }
        }
        if !campo.isEmpty || !riga.isEmpty {
            riga.append(campo)
            righe.append(riga)
        }
        return righe
    }
}

enum Dizionari {
    static let categorie = ["materie_prime": "MATERIA_PRIMA", "fornitori": "FORNITORE",
                            "clienti": "CLIENTE", "aziende": "AZIENDA"]

    /// I tuoi elenchi (cartella dei dati) + gli elenchi pubblici inclusi nell'app.
    static func voci(pubblici: Bool = true) -> [Voce] {
        var files: [(URL, String, Bool)] = []
        if pubblici {
            for base in ["aziende", "materie_prime"] {
                if let u = Cartelle.risorsa(base + "_pubblico", "csv") { files.append((u, base, true)) }
            }
        }
        var voci: [Voce] = []
        for (url, base, pubblico) in files {
            guard let cat = categorie[base] else { continue }
            for r in CSV.leggi(url) {
                let nome = (r["nome"] ?? "").spazi
                if nome.isEmpty { continue }
                let varianti = (r["varianti"] ?? "").split(separator: ";").map { String($0).spazi }.filter { !$0.isEmpty }
                voci.append(Voce(nome: nome, categoria: cat, varianti: varianti, pubblico: pubblico,
                                 cas: (r["cas"] ?? "").spazi, classe: (r["classe"] ?? "").spazi))
            }
        }
        return voci
    }

    /// I tuoi dizionari (cifrati): da leggere sul filo principale.
    static func vociPersonali() -> [Voce] {
        var voci: [Voce] = []
        let mio = ArchivioDizionari.carica()
        for (elenco, cat) in [(mio.clienti, "AZIENDA"), (mio.fornitori, "AZIENDA"), (mio.materiePrime, "MATERIA_PRIMA")] {
            for e in elenco where !e.nome.spazi.isEmpty {
                voci.append(Voce(nome: e.nome, categoria: cat, varianti: e.varianti, pubblico: false, classe: e.classe))
            }
        }
        return voci
    }

    static func marchi() -> [Marchio] {
        guard let u = Cartelle.risorsa("marchi", "csv") else { return [] }
        return CSV.leggi(u).compactMap { r in
            let m = (r["marchio"] ?? "").spazi
            if m.isEmpty { return nil }
            return Marchio(nome: m, fornitore: r["fornitore"] ?? "",
                           soloConCodice: (r["solo_con_codice"] ?? "").spazi == "si",
                           classe: (r["classe"] ?? "").spazi)
        }
    }

    static func paroleComuni() -> Set<String> {
        guard let u = Cartelle.risorsa("parole_comuni", "txt"),
              let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        var s = Set<String>()
        s.reserveCapacity(110_000)
        for w in t.split(whereSeparator: { $0 == "\n" || $0 == " " || $0 == "\r" || $0 == "\t" }) {
            s.insert(String(w))
        }
        return s
    }

    /// prodotti.csv (nome,classe) e sigle.csv (sigla,classe) per il livello 3.
    static func tabella(_ file: String, chiave: String) -> [String: String] {
        guard let u = Cartelle.risorsa(file, "csv") else { return [:] }
        var d: [String: String] = [:]
        for r in CSV.leggi(u) {
            guard let k = r[chiave], !k.isEmpty else { continue }
            d[chiave == "nome" ? Testo.compatta(k) : k.spazi] = (r["classe"] ?? "").spazi
        }
        return d
    }
}

// MARK: - Salvataggio su questo Mac (scelto in Settings)

/// Ianus parte senza salvare nulla e senza toccare il Portachiavi.
/// Solo se attivi il salvataggio in Settings la chiave viene messa nel Portachiavi (e macOS lo chiede in quel momento).
enum Salvataggio {
    /// C'e' un archivio cifrato di una sessione precedente, non caricato perche' il salvataggio e' spento.
    static var datiSalvatiPresenti: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: Cartelle.fileDizionari.path) || fm.fileExists(atPath: Cartelle.fileSegnaposto.path)
    }

    /// Accende il salvataggio. Torna false se il Portachiavi ha rifiutato (resta tutto solo in memoria).
    static func attiva() -> Bool {
        Cassaforte.attiva = true
        guard Cassaforte.provaChiave() else {
            Cassaforte.attiva = false
            return false
        }
        ArchivioDizionari.passaSuDisco()
        ArchivioSegnaposto.passaSuDisco()
        return true
    }

    /// Spegne il salvataggio: i dati restano in memoria finche' Ianus e' aperto, i file cifrati vengono distrutti.
    static func disattiva() {
        ArchivioSegnaposto.tieniInMemoria()
        _ = ArchivioDizionari.carica()
        Cassaforte.attiva = false
        Cassaforte.distruggi(Cartelle.fileDizionari)
        Cassaforte.distruggi(Cartelle.fileSegnaposto)
    }
}
