import Foundation

/// Regole fisse del motore (stesse del motore Python di Ianus).
enum Regole {
    // --- 1. Componenti chimici ------------------------------------------------
    static let cas = Rx(#"\b(\d{2,7})-(\d{2})-(\d)\b"#)

    static func casValido(_ a: String, _ b: String, _ c: String) -> Bool {
        let cifre = Array((a + b).reversed())
        var somma = 0
        for (i, d) in cifre.enumerated() {
            guard let v = d.wholeNumberValue else { return false }
            somma += (i + 1) * v
        }
        return somma % 10 == (Int(c) ?? -1)
    }

    static let elementi: Set<String> = Set(("H He Li Be B C N O F Ne Na Mg Al Si P S Cl Ar K Ca Sc Ti V Cr Mn Fe Co Ni Cu Zn " +
        "Ga Ge As Se Br Kr Rb Sr Y Zr Nb Mo Tc Ru Rh Pd Ag Cd In Sn Sb Te I Xe Cs Ba La " +
        "Ce Pr Nd Sm Eu Gd Tb Dy Ho Er Tm Yb Lu Hf Ta W Re Os Ir Pt Au Hg Tl Pb Bi").split(separator: " ").map(String.init))
    static let formula = Rx(#"(?<![\w(])(?:[A-Z][a-z]?\d*|\((?:[A-Z][a-z]?\d*)+\)\d*){2,}(?![\w(])"#)
    static let tokenElemento = Rx(#"([A-Z][a-z]?)(\d*)"#)

    static func formulaValida(_ s0: String) -> Bool {
        let s = s0.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        let ns = s as NSString
        var ricostruita = ""
        var elementiVisti = Set<String>()
        var conIndice = false
        for m in tokenElemento.tutte(s) {
            let e = m.gruppo(1, in: ns), n = m.gruppo(2, in: ns)
            if e.isEmpty { continue }
            ricostruita += e + n
            if !elementi.contains(e) { return false }
            elementiVisti.insert(e)
            if !n.isEmpty { conIndice = true }
        }
        return ricostruita == s && conIndice && elementiVisti.count >= 2
    }

    static let sigleChimiche: Set<String> = [
        "HDI", "MDI", "TDI", "IPDI", "HMDI", "H12MDI", "EVA", "PET", "PEN", "PVB", "PVDF",
        "PVF", "PMMA", "PP", "PE", "LDPE", "HDPE", "PA6", "PA66", "PBT", "PU", "PUR", "TPU",
        "EPDM", "DBTL", "DBTDL", "BPA", "TMP", "NPG", "MEK", "MIBK", "PGMEA", "DMF", "NMP",
        "TGIC", "HALS", "UVA", "ATH", "MDH", "SEBS", "SBS", "EPM", "XLPE", "MBTS", "TMTD", "DCP", "BPO", "DETA",
        "TETA", "IPDA", "DGEBA", "GMA", "HEMA", "MMA", "BA",
    ]
    /// Sigle con anche altri significati: valgono solo con quantita' o altri componenti sulla riga.
    static let sigleAmbigue: Set<String> = ["BA", "PP", "PE", "PA", "PU", "PET", "PEN", "TMP", "UVA", "EVA", "MMA",
                                            "PUR", "HALS", "NPG", "GMA"]
    static let sigla = Rx(#"\b[A-Z][A-Z0-9]{1,6}\b"#)

    // --- Aziende fuori anagrafica ----------------------------------------------
    static let maiusc = #"[A-ZÀ-Ý][\w&\-À-ÿ]*"#
    static let spiaAzienda = Rx(#"\b(?<spia>(?i:client[ei]|fornitor[ei]|customers?|suppliers?|ditta|azienda|società|company))"#
        + #"\s+(?:(?i:è|e'|is|la|il|lo|l')\s+)?(?<nome>"# + maiusc + #"(?:\s"# + maiusc + #"){0,3})"#)
    static let paroleAzienda = #"Chemie|Chemicals?|Coatings|Polymers|Resins|Pigments|Materials|Industries|Group|Holding|"#
        + #"Motori|Motors|Trasformatori|Cables|Cavi|Energia|Energy|Elettromeccanica|Plastics|Plast|Vernici|Colori"#
    static let suffissiAzienda = #"S\.?p\.?A\.?|S\.?r\.?l\.?|GmbH|AG|Ltd\.?|Limited|Inc\.?|S\.A\.|B\.V\.|N\.V\.|LLC|SE"#
    static let nomeAzienda = Rx(#"(?<![\w])(?<nome>(?:[A-ZÀ-Ý][\w&\-À-ÿ]+\s){1,3}(?:(?:"# + paroleAzienda
        + #")(?![\w])|(?:"# + suffissiAzienda + #")(?![\w])))"#)
    static let paroleVuote: Set<String> = [
        "per", "il", "la", "lo", "le", "gli", "i", "un", "una", "uno", "da", "di", "del", "della", "con", "su", "e",
        "ciao", "visita", "the", "for", "from", "with", "and", "hi", "dear", "to", "a", "at", "of", "by", "abbiamo",
        "oggetto", "nota", "re", "fw", "cc",
    ]

    // --- Nomi commerciali "Nome + codice" fuori dizionario -----------------------
    static let unitaDopo = #"(?![.,]?\d*\s*(?:%|phr\b|part|pbw\b|kg\b|g\b|wt\b|min\b|minuti|h\b|ore\b|°|gradi|rpm|bar\b|µm|mm\b|sec\b))"#
    static let nomeCodice = Rx(#"(?<![\w])(?<nome>[A-Z][a-zà-ÿ]{3,})[ -](?<cod>(?:[A-Z]{1,3}[ -]?)?\d{2,5}"# + unitaDopo
        + #"(?:[ -]?[A-Z]{1,2})?)(?![\w])"#)
    static let nonMarchi: Set<String> = [
        "prova", "lotto", "rev", "versione", "ordine", "codice", "articolo", "tabella", "figura", "pagina", "capitolo",
        "norma", "windows", "office", "reparto", "linea", "forno", "campione", "test", "batch", "fase", "punto",
        "allegato", "formula", "ricetta", "primer", "riunione", "sala", "ufficio", "stanza", "anno", "classe", "modello",
        "disegno", "progetto", "report", "turno", "settimana", "commessa", "offerta", "fattura", "nota", "step", "item",
        "page", "table", "figure", "version", "order", "sample", "room", "line", "model", "class", "project", "week",
        "year", "invoice", "quote", "giorno", "mese", "ore", "minuti", "via", "piazza", "corso", "cap", "iphone",
        "macbook", "excel", "word", "mattina", "pomeriggio", "temperatura", "spessore", "durezza",
        "cura", "cottura", "essiccazione", "stufa", "tempo", "durata", "velocità", "agitazione", "macinazione",
        "totale", "subtotale", "somma", "total", "post", "reticolazione", "invecchiamento", "pagine", "pag",
    ]
    static let contestoChimico = Rx(#"resin|acrilic|acrylic|poliol|polyol|isocian|eposs|epoxy|additiv|pigment|caric|filler|catalizz|catalyst|"#
        + #"silan|solvent|coating|vernic|primer|formul|ricett|polimer|polymer|legante|binder|indurent|hardener|"#
        + #"dispers|plastific|stabilizz|antiossid|antioxid|reticol|crosslink|monomer|emulsion|lattice|latex|"#
        + #"campion|sample|grade|scheda tecnica|\bTDS\b|\bSDS\b"#, [.caseInsensitive])

    // --- Codici "nudi": "666" invece di "DER 666" --------------------------------
    static let unitaFormulazione = #"(?:phr|pph|parti|parte|parts?|pbw|pp|wt\s*%|%\s*(?:w/w|p/p|wt|in peso)?|w/w|p/p|g|kg)"#
    /// "60 parti 666", "30 % di 666"
    static let codiceDopoQta = Rx(#"(?<![\w.,])\d+(?:[.,]\d+)?\s*(?<u>"# + unitaFormulazione
        + #")\s+(?:(?:di|of|de|del|della|dello)\s+)?(?<c>\d{3,5}[A-Z]{0,2})(?![\w%]|[.,]\d|\s*"# + unitaFormulazione + #"(?![\w]))"#,
        [.caseInsensitive])
    /// "666 60 parti", "666: 30 %"
    static let codicePrimaQta = Rx(#"(?<![\w.,:\-])(?<c>\d{3,5}[A-Z]{0,2})(?:\s*[:;=\t]\s*|\s+)\d+(?:[.,]\d+)?\s*(?<u>"#
        + unitaFormulazione + #")(?![\w])"#, [.caseInsensitive])
    /// Un'unita' subito dopo "666: 40" -> non e' un rapporto ma codice + quantita'
    static let unitaDopoRapporto = Rx(#"\s*"# + unitaFormulazione + #"(?![\w])"#, [.caseInsensitive])
    /// Il codice alla fine di un nome commerciale: "DER 666" -> "666"
    static let codiceFinale = Rx(#"(?<![\d])(?<c>\d{3,5}[A-Z]{0,2})\s*$"#)

    // --- 2. Quantita' e processo --------------------------------------------------
    static let processo = Rx(#"(?<![\w.,])\d+(?:[.,]\d+)?(?:\s*(?:[-–÷]|\ba\b|\bto\b)\s*\d+(?:[.,]\d+)?)?\s*"#
        + #"(?:°\s?[CF]|gradi|h|ore|min|minuti|sec|secondi|µm|um|micron|mm|bar|MPa|kPa|mPa[·.\s]?s|cP|cps|rpm|giri/min)(?![\w])"#)
    static let contestoProcesso = Rx(#"\bcur[aei]|curing|reticol|essicc|cottur|polimerizz|miscel|dispers|forno|stufa|bake|baking|\bmix|"#
        + #"applica|spessore|viscosit|gel ?time|pot ?life|indurim|laminaz|estrusion|stampaggio|post-?cura"#, [.caseInsensitive])

    static let num = #"\d+(?:[.,]\d+)?"#
    static let intervallo = #"(?:\s*(?:[-–÷]|\ba\b|\bto\b)\s*"# + num + #")?"#
    static let unitaQta = #"(?:%\s*(?:w/w|p/p|wt|in peso)?|wt\s*%|w/w|p/p|per\s?cento|phr|pph|parti|parte|parts?|pbw|pp|ppm|kg|g)"#
    static let qta = Rx(#"(?<![\w.,])"# + num + intervallo + #"\s*"# + unitaQta + #"(?![\w])"#, [.caseInsensitive])
    static let rapporto = Rx(#"(?<![\w.,:])"# + num + #"\s*:\s*"# + num + #"(?![\w:]|[.,]\d)"#)
    static let contestoRapporto = Rx(#"rapport|ratio|\bmix|miscel|stechiometr|in peso|by weight|\bA\s*:\s*B\b"#, [.caseInsensitive])
    static let orarioPrima = Rx(#"(ore|alle|h)\s*$"#)
    static let proprieta = Rx(#"\b(?:EEW|WPE|AHEW|HEW|NCO|OHV|numero (?:di )?(?:OH|ossidrile|acido|acidit[àa])|acid (?:value|number)|"#
        + #"hydroxyl (?:value|number)|indice di (?:acidit[àa]|ossidrile|rifrazione)|Tg|Mw|Mn|residuo secco|solidi|"#
        + #"solid content|contenuto di solidi|densit[àa]|density|peso specifico|viscosit[àa]|viscosity|durezza|hardness|"#
        + #"punto di (?:fusione|infiammabilit[àa])|flash point|equivalente epossidico|peso equivalente)\b"#
        + #"[^\d\n\[\]]{0,25}?(?<v>"# + num + intervallo
        + #"(?:\s*(?:%|mg\s*KOH/g|g/eq|g/mol|g/cm3|g/cm³|kg/l|°\s?C|mPa[·.\s]?s|cP|Shore\s?[AD]|k?Da))?)"#, [.caseInsensitive])
    static let email = Rx(#"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#)
    static let url = Rx(#"\b(?:https?://|www\.)[^\s<>"'\])]+|\b[\w-]{3,}\.(?:it|com|de|fr|eu|net|org|cn|ch|at|es|co\.uk)\b(?!\.\w)"#)
    static let persona = Rx(#"\b(?i:ing|dott\.?ssa|dott|dr|sig\.?ra|sig\.?na|sig|geom|prof|avv|arch|rag|mr|mrs|ms|mister)\.?\s+"#
        + #"(?<n>[A-ZÀ-Ý][a-zà-ÿ']+(?:\s+[A-ZÀ-Ý][a-zà-ÿ']+){0,2})"#)
    /// segnaposto gia' presenti: il motore non deve mai toccarli
    /// Con le parentesi [..] o i caporali «..» (sempre riconosciuti) e, se scegli lo stile senza parentesi,
    /// anche COMPANY_1 ed "epoxy resin #1". Le forme senza parentesi si riconoscono solo in quello stile:
    /// altrimenti un tuo codice tipo "ABC_12" sembrerebbe gia' mascherato.
    private static let segnapostoChiusi = #"\[[^\[\]\n]{1,90}?(?:#\d+|_\d+)\]|«[^«»\n]{1,90}?(?:#\d+|_\d+)»"#
    private static let segnapostoNudi = #"|(?<![\w\[«])[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*_\d+(?![\w\]»])"#
        + #"|(?<![\w#\[«])(?:[\w()/,.+\-–%]+ ){0,4}?[\w()/,.+\-–%]+ #\d+(?![\w\]»])"#
    private static let rxChiusi = Rx(segnapostoChiusi)
    private static let rxTutti = Rx(segnapostoChiusi + segnapostoNudi)
    /// Stile senza parentesi attivo (un Bool: si puo' cambiare da qualsiasi filo senza rischi).
    private(set) static var senzaParentesi = false
    static var segnaposto: Rx { return senzaParentesi ? rxTutti : rxChiusi }

    /// "quadre" = [COMPANY_1], "caporali" = «COMPANY_1», "nudo" = COMPANY_1 (stessa scelta su tutto IANUS).
    static func impostaStile(_ stile: String) { senzaParentesi = stile == "nudo" }
    static let riga = Rx(#"^[ \t]*(?:[-*•][ \t]*)?(?<nome>[A-Za-zÀ-ÿ][^\n;\t]*?[^\s;\t])[ \t]*[;\t: ]+[ \t]*"#
        + #"(?<num>\d+(?:[.,]\d+)?[ \t]*(?:%|wt[ \t]*%|phr|parti|pp|g|kg)?)[ \t]*$"#, [.anchorsMatchLines, .caseInsensitive])
    static let prezzo = Rx(#"(?:(?:€|EUR|USD|\$)\s*\d+(?:[.,]\d+)?|\d+(?:[.,]\d+)?\s*(?:€|EUR|USD|\$))(?:\s*/\s*(?:kg|t|l|pz|m2|m²))?"#,
                           [.caseInsensitive])
    static let blocco = Rx(#"(?:[^\n]+\n?)+"#)
    static let parola = Rx(#"[A-Za-zÀ-ÿ0-9](?:[\w&\-À-ÿ]|\.(?=\w))*"#)
    static let frammentoVietato = Rx(#"\n\s*\n|[()\[\];:\t]"#)
    static let sospetto = Rx(#"(?<![\w\-\[])([A-ZÀ-Ý][a-zà-ÿ]+(?:[-'][A-Za-zà-ÿ]+)*|[A-Z]{4,})(?![\w\]])"#)
    static let unoODueSpazi = Rx.intera(#"[ ]{1,2}"#)
    static let unitaStruttura = Rx(#"%|\bphr\b|\bparti\b|\bwt\b|\bpp\b"#, [.caseInsensitive])
    static let cifra = Rx(#"\d"#)
    static let lettera = Rx(#"[A-Za-z]"#)
    static let parolaSemplice = Rx(#"[A-Za-zà-ÿ]+"#)

    // --- Fasce (livello 3) --------------------------------------------------------
    static let fasce: [String: [(Double, Double?)]] = [
        "%": [(0, 1), (1, 5), (5, 10), (10, 20), (20, 40), (40, 60), (60, 100)],
        "parti": [(0, 1), (1, 5), (5, 10), (10, 25), (25, 50), (50, 100), (100, nil)],
        "g": [(0, 1), (1, 10), (10, 50), (50, 100), (100, 500), (500, nil)],
        "kg": [(0, 1), (1, 10), (10, 100), (100, 1000), (1000, nil)],
        "ppm": [(0, 100), (100, 1000), (1000, nil)],
        "°C": [(0, 25), (25, 60), (60, 100), (100, 150), (150, 200), (200, nil)],
        "h": [(0, 1), (1, 4), (4, 24), (24, nil)],
        "min": [(0, 10), (10, 30), (30, 60), (60, nil)],
    ]
    static let unita: [(String, Rx)] = [
        ("%", Rx.intera(#"%(?:\s*(?:w/w|p/p|wt|in peso))?|wt\s*%|w/w|p/p|per\s?cento"#, [.caseInsensitive])),
        ("parti", Rx.intera(#"phr|pph|parti|parte|parts?|pbw|pp"#, [.caseInsensitive])),
        ("kg", Rx.intera("kg", [.caseInsensitive])), ("g", Rx.intera("g", [.caseInsensitive])),
        ("ppm", Rx.intera("ppm", [.caseInsensitive])),
        ("°C", Rx.intera(#"°\s?C|gradi"#, [.caseInsensitive])), ("h", Rx.intera("h|ore", [.caseInsensitive])),
        ("min", Rx.intera("min|minuti", [.caseInsensitive])),
    ]
    static let quantita = Rx(#"\s*(\d+(?:[.,]\d+)?)(?:\s*(?:[-–÷]|a|to)\s*(\d+(?:[.,]\d+)?))?\s*(.*?)\s*$"#)

    /// Come si scrive l'unita' nei segnaposto (in inglese).
    static func unitaInglese(_ u: String) -> String { return u == "parti" ? "parts" : u }

    static func numeroG(_ v: Double) -> String {
        return v == v.rounded() ? String(Int(v)) : String(v)
    }

    /// '18 %' -> '10–20 %'; '2,5 phr' -> '1–5 parti'. Vuoto se non classificabile.
    static func fascia(_ q: String) -> String {
        let ns = q as NSString
        guard let m = quantita.dallInizio(q) else { return "" }
        let v1 = m.gruppo(1, in: ns), v2 = m.gruppo(2, in: ns), u = m.gruppo(3, in: ns).spazi
        guard let unitaTrovata = unita.first(where: { $0.1.copre(u) })?.0 else { return "" }
        if !v2.isEmpty {  // intervallo: fascia che copre entrambi gli estremi
            let f1 = fascia(v1 + " " + u), f2 = fascia(v2 + " " + u)
            if f1 == f2 || f1.isEmpty || f2.isEmpty { return f1.isEmpty ? f2 : f1 }
            let inizio = String(f1.components(separatedBy: "–")[0]).togli("≥")
            let fine: String
            if f2.contains("–") {
                fine = f2.components(separatedBy: "–").last ?? f2
            } else {
                fine = (f2.togli("≥").split(separator: " ").first.map(String.init) ?? f2) + "+ " + unitaInglese(unitaTrovata)
            }
            return inizio + "–" + fine
        }
        guard let valore = Double(v1.replacingOccurrences(of: ",", with: ".")), let righe = fasce[unitaTrovata] else { return "" }
        for (lo, hi) in righe {
            if hi == nil && valore >= lo { return "≥" + numeroG(lo) + " " + unitaInglese(unitaTrovata) }
            if let hi = hi, lo <= valore && valore < hi {
                return numeroG(lo) + "–" + numeroG(hi) + " " + unitaInglese(unitaTrovata)
            }
        }
        if unitaTrovata == "%" && valore >= 100, let ultima = righe.last { return "≥" + numeroG(ultima.0) + " %" }
        return ""
    }

    /// Famiglie "larghe" (livello 3, dettaglio largo), riconosciute dalla descrizione inglese.
    static let coppieFamiglie: [(String, String)] = [
        ("silan", "silane"), ("isocyan", "isocyanate"), ("polyamine|polyetheramine|hardener|amine", "hardener / amine"),
        ("epoxy", "epoxy resin"), ("acryl|methacryl", "acrylic"), ("polyol|glycol", "polyol"),
        ("polyester|alkyd", "polyester"), ("melamine|amino resin|urea", "amino resin"),
        ("HALS|UV absorber|light stabilizer", "UV stabilizer"), ("antioxidant", "antioxidant"),
        ("pigment", "pigment"), ("filler|silicate|carbonate|hydroxide|silica|sulfate", "mineral filler"),
        ("solvent", "solvent"), ("catalyst|drier", "catalyst"), ("peroxide|initiator", "initiator"),
        ("photoinit", "photoinitiator"),
        ("dispersant|defoamer|surfactant|wetting|thickener|rheolog|leveling|surface|additive|wax", "additive"),
        ("plasticizer", "plasticizer"), ("flame retard", "flame retardant"), ("silicone|siloxane", "silicone"),
        ("EVA|olefin|ethylene", "polyolefin"), ("elastomer|rubber|SEBS", "elastomer"), ("fluoro", "fluoropolymer"),
        ("dispersion|latex", "polymer dispersion"), ("resin", "resin"),
    ]
    static let famiglieLarghe: [(Rx, String)] = coppieFamiglie.map { (Rx($0.0, [.caseInsensitive]), $0.1) }

    /// 'poliisocianato alifatico HDI trimero (in solvente)' -> 'isocianato'.
    static func famigliaLarga(_ desc: String) -> String {
        for (r, larga) in famiglieLarghe where r.cerca(desc) { return larga }
        let prima = desc.components(separatedBy: "(")[0]
        let parole = prima.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).prefix(2).map(String.init)
        let s = parole.joined(separator: " ")
        return s.isEmpty ? "raw material" : s
    }

    // --- Normalizzazione ---------------------------------------------------------
    static let suffissi = Rx(#"[\s,]+(s\.?\s?p\.?\s?a\.?|s\.?\s?r\.?\s?l\.?|s\.?\s?a\.?\s?s\.?|s\.?\s?n\.?\s?c\.?|"#
        + #"gmbh|ag|ltd\.?|limited|inc\.?|corp\.?|co\.?|llc|bv|nv|sa|sas|plc|kg)\s*$"#, [.caseInsensitive])
    static let spaziMultipli = Rx(#"\s+"#)
    static let perCompatta = Rx(#"[\s\-.]"#)
}

enum Testo {
    static func normalizza(_ s0: String) -> String {
        var s = s0.spazi.lowercased()
        var prec = ""
        while prec != s {  // toglie anche suffissi multipli ("Co. Ltd")
            prec = s
            s = Regole.suffissi.sostituisci(s, con: "").spazi.togli(" ,.")
        }
        return Regole.spaziMultipli.sostituisci(s, con: " ")
    }

    /// 'Tinuvin-292', 'TINUVIN 292', 'Tinuvin292' -> 'tinuvin292'.
    static func compatta(_ s: String) -> String {
        return Regole.perCompatta.sostituisci(normalizza(s), con: "")
    }

    /// Inizio e fine della frase che contiene la posizione i (non spezza i decimali: 0.3, 7.80).
    static func frase(_ u: [unichar], _ i: Int) -> (Int, Int) {
        func separatore(_ k: Int) -> Bool {
            let c = u[k]
            if c == 10 || c == 59 || c == 33 || c == 63 { return true }    // \n ; ! ?
            if c == 46 { return k + 1 >= u.count || eSpazio(u[k + 1]) }    // .
            return false
        }
        var a = min(i, u.count)
        while a > 0 && !separatore(a - 1) { a -= 1 }
        var b = min(i, u.count)
        while b < u.count && !separatore(b) { b += 1 }
        return (a, b)
    }

    /// Inizio e fine della riga che contiene la posizione i.
    static func riga(_ u: [unichar], _ i: Int) -> (Int, Int) {
        var a = min(i, u.count)
        while a > 0 && u[a - 1] != 10 { a -= 1 }
        var b = min(i, u.count)
        while b < u.count && u[b] != 10 { b += 1 }
        return (a, b)
    }

    /// Somiglianza 0–100 come fuzz.ratio di rapidfuzz (distanza con solo inserimenti/cancellazioni).
    static func somiglianza(_ a: String, _ b: String) -> Double {
        let x = Array(a.unicodeScalars), y = Array(b.unicodeScalars)
        if x.isEmpty && y.isEmpty { return 100 }
        var prec = [Int](repeating: 0, count: y.count + 1)
        var cor = prec
        for i in 1...max(1, x.count) where i <= x.count {
            for j in 1...max(1, y.count) where j <= y.count {
                cor[j] = x[i - 1] == y[j - 1] ? prec[j - 1] + 1 : max(prec[j], cor[j - 1])
            }
            prec = cor
        }
        let lcs = prec[y.count]
        return 200.0 * Double(lcs) / Double(x.count + y.count)
    }
}

// MARK: - Dati personali e finanziari

/// Conti, carte, codici fiscali, partite IVA, documenti, telefoni, dati sanitari.
/// Dove esiste una cifra di controllo (IBAN, carte, codice fiscale, partita IVA) il numero viene verificato:
/// cosi' una quantita' o un codice qualsiasi non viene scambiato per un conto.
enum DatiPersonali {
    /// Tipo fine -> gruppo mostrato in Settings.
    static let gruppi: [String: String] = [
        "IBAN": "FINANZA", "CARTA": "FINANZA", "CONTO": "FINANZA", "BIC": "FINANZA",
        "CODICE_FISCALE": "IDENTITA", "PARTITA_IVA": "IDENTITA", "DOCUMENTO": "IDENTITA", "TELEFONO": "IDENTITA",
        "SALUTE": "SALUTE",
        // vita quotidiana (iPhone)
        "INDIRIZZO": "INDIRIZZO", "POSIZIONE": "INDIRIZZO", "TARGA": "IDENTITA", "NASCITA": "IDENTITA",
        "CREDENZIALE": "CREDENZIALI", "PRIVATO": "PRIVATO",
    ]
    /// Nome inglese nel segnaposto: [IBAN_1], [TAX_ID_1]...
    static let nomi: [String: String] = [
        "IBAN": "IBAN", "CARTA": "CARD_NUMBER", "CONTO": "BANK_ACCOUNT", "BIC": "BIC",
        "CODICE_FISCALE": "TAX_ID", "PARTITA_IVA": "VAT_NUMBER", "DOCUMENTO": "ID_DOCUMENT", "TELEFONO": "PHONE",
        "SALUTE": "HEALTH_INFO",
        "INDIRIZZO": "ADDRESS", "POSIZIONE": "LOCATION", "TARGA": "PLATE", "NASCITA": "BIRTH_DATE",
        "CREDENZIALE": "SECRET", "PRIVATO": "PRIVATE",
    ]

    // MARK: vita quotidiana (iPhone): nomi, indirizzi, targhe, date di nascita, password e codici

    /// Acceso dall'iPhone. Sul Mac resta spento (li' Ianus e' per il lavoro).
    static var quotidiano = false
    /// Modalita' "Strict": segnala anche un nome da solo e una via senza numero civico.
    /// Di serie no: si segnala cio' che identifica davvero una persona (nome e cognome, via con numero...).
    static var rigoroso = false
    private static let separatoreCredenziale = Rx(#"(?i)(?:[:=]|\s(?:è|e'|is)\s*$)"#)
    /// Nomi di persona (minuscolo). Quelli che sono anche parole comuni valgono solo con la maiuscola.
    static var nomiPropri: Set<String> = []
    static var nomiSoloMaiuscola: Set<String> = []

    static func caricaNomi(da url: URL?) {
        guard let u = url, let t = try? String(contentsOf: u, encoding: .utf8) else { return }
        var tutti = Set<String>(), maiusc = Set<String>()
        for riga in t.components(separatedBy: "\n") {
            var n = riga.trimmingCharacters(in: .whitespaces).lowercased()
            if n.isEmpty { continue }
            if n.hasSuffix("*") { n.removeLast(); maiusc.insert(n) }
            tutti.insert(n)
        }
        nomiPropri = tutti
        nomiSoloMaiuscola = maiusc
    }

    private static let parolaNome = Rx(#"(?<![\w'’])[A-Za-zÀ-ÿ][a-zà-ÿ'’]{1,}(?![\w])"#)
    private static let cognome = Rx(#"^\s+([A-ZÀ-Ý][a-zà-ÿ'’]+)"#)
    private static let parentela = Rx(#"(?i:mi[oaei]|tu[oaei]|su[oaei]|nostr[oaei]|il|la|lo|my|his|her|our)\s+(?i:moglie|marito|figli[oae]|madre|padre|mamma|pap[àa]|fratell[oi]|sorell[ae]|nonn[oai]|zi[oa]|cugin[oa]|fidanzat[oa]|compagn[oa]|ragazz[oa]|amic[oa]|collega|capo|vicin[oa]|suocer[oa]|cognat[oa]|nipote|wife|husband|son|daughter|mother|father|mom|mum|dad|brother|sister|friend|boss|colleague|girlfriend|boyfriend|partner|neighbou?r|grandma|grandpa|uncle|aunt|cousin)\s+(?:(?i:si\s+chiama|che\s+si\s+chiama|is\s+called|called|named)\s+)?(?<n>[A-Za-zÀ-ÿ'’]{2,}(?:\s+[A-ZÀ-Ý][a-zà-ÿ'’]+)?)"#)
    private static let presentazione = Rx(#"(?i:mi\s+chiamo|il\s+mio\s+nome\s+[eè]|my\s+name\s+is|i\s+am\s+called)\s+(?<n>[A-Za-zÀ-ÿ'’]{2,}(?:\s+[A-ZÀ-Ý][a-zà-ÿ'’]+)?)"#)
    private static let paroleVuoteNomi: Set<String> = ["e", "è", "ed", "ha", "non", "sta", "che", "mi", "ti", "ci", "si", "a", "di", "da", "in", "con", "per",
        "su", "ma", "o", "the", "is", "has", "and", "was", "will", "a", "an", "to", "of", "lavora", "dice", "vuole", "deve", "era", "sono",
        "abita", "vive", "works", "says", "lives", "wants", "mio", "mia", "tuo", "tua", "suo", "sua"]

    private static let indirizzoNumero = Rx(#"(?<![\w])(?i:via|viale|v\.le|piazza|p\.zza|p\.za|piazzale|corso|c\.so|largo|vicolo|strada|contrada|localit[àa]|loc\.|borgo|lungomare|frazione|fraz\.)\s+(?:[A-Za-zÀ-ÿ'’.]+\s+){0,4}?[A-Za-zÀ-ÿ'’.]+,?\s*(?:n\.?\s*)?\d{1,4}(?:\s*/\s*[A-Za-z0-9]{1,3}|[A-Za-z](?![\w]))?"#)
    private static let indirizzoNome = Rx(#"(?<![\w])(?i:via|viale|v\.le|piazza|p\.zza|piazzale|corso|c\.so|largo|vicolo|contrada|borgo|lungomare)\s+(?<n>(?:(?:dei|degli|delle|della|dello|del|di|de|d['’])\s*)?(?:[A-ZÀ-Ý][A-Za-zÀ-ÿ'’.]*)(?:\s+(?:dei|degli|delle|della|del|di|de|da|d['’]|[A-ZÀ-Ý][A-Za-zÀ-ÿ'’.]*)){0,4})"#)
    private static let nonVie: Set<String> = ["whatsapp", "email", "e-mail", "mail", "sms", "telegram", "internet", "web", "pec", "posta",
        "fax", "messenger", "app", "chat", "zoom", "teams", "skype", "facebook", "instagram", "linkedin", "google", "messaggio", "telefono"]
    private static let capCitta = Rx(#"(?<![\w])\d{5}\s+[A-ZÀ-Ý][a-zà-ÿ'’]+(?:\s+[A-ZÀ-Ý][a-zà-ÿ'’]+){0,2}(?:\s*\(?[A-Z]{2}\)?)?(?![\w])"#)
    private static let indirizzoEn = Rx(#"(?<![\w])\d{1,5}\s+(?:[A-Z][a-z]+\s+){1,3}(?:Street|St\.?|Road|Rd\.?|Avenue|Ave\.?|Lane|Ln\.?|Drive|Dr\.?|Boulevard|Blvd\.?|Way|Court|Ct\.?|Place|Pl\.?)(?![\w])"#)
    private static let targa = Rx(#"(?<![A-Za-z0-9])[A-HJ-NPR-TV-Z]{2}\s?\d{3}\s?[A-HJ-NPR-TV-Z]{2}(?![A-Za-z0-9])"#)
    private static let targaContesto = Rx(#"(?i:targa|targata|plate|licen[cs]e\s+plate)\W{0,4}(?<n>[A-Za-z]{2}\s?\d{3}\s?[A-Za-z]{2})(?![A-Za-z0-9])"#)
    private static let nascita = Rx(#"(?i:nat[oa]\s+(?:a\s+[A-Za-zÀ-ÿ'’ ]{2,30}?\s+)?il|data\s+di\s+nascita|nascita|born(?:\s+on)?|date\s+of\s+birth|dob|compleanno|birthday)\W{0,4}(?<n>\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{1,2}\s+(?i:gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre|january|february|march|april|may|june|july|august|september|october|november|december)(?:\s+\d{4})?)"#)
    private static let credenziale = Rx(#"(?<![\w])(?i:password|passwd|pwd|pass|parola\s+d['’]ordine|pin|puk|otp|codice\s+(?:di\s+)?(?:verifica|sblocco|accesso|conferma|segreto)|verification\s+code|security\s+code|cvv|cvc|username|user\s*name|nome\s+utente|login|chiave\s+(?:del\s+)?wi-?fi|wi-?fi\s+password)\s*(?:(?i:[eè]|e'|is|=|:)\s*)?(?<n>[^\s,;]{3,64})"#)
    private static let coordinate = Rx(#"(?<![\d.])-?\d{1,2}\.\d{4,},\s*-?\d{1,3}\.\d{4,}(?![\d])"#)

    static func trovaQuotidiano(_ testo: String) -> [Trovato] {
        let ns = testo as NSString
        var r: [Trovato] = []
        func agg(_ a: Int, _ b: Int, _ cat: String) {
            let t = ns.substring(with: NSRange(location: a, length: b - a))
            r.append(Trovato(inizio: a, fine: b, testo: t, categoria: cat, rif: t.lowercased(), fonte: "dizionario"))
        }
        func gruppoN(_ m: NSTextCheckingResult) -> NSRange? {
            let g = m.range(withName: "n")
            return g.location == NSNotFound ? nil : g
        }
        // nomi di persona da elenco (+ cognome con la maiuscola subito dopo)
        if !nomiPropri.isEmpty {
            for m in parolaNome.tutte(testo) {
                let p = ns.substring(with: m.range)
                let k = p.lowercased()
                guard nomiPropri.contains(k) else { continue }
                let maiuscola = p.first.map { $0.isUppercase } ?? false
                if nomiSoloMaiuscola.contains(k) && !maiuscola { continue }
                var fine = m.fine
                let resto = ns.substring(from: m.fine) as String
                if let c = cognome.prima(resto) {
                    let g = c.range(at: 1)
                    let parola = (resto as NSString).substring(with: g)
                    if !paroleVuoteNomi.contains(parola.lowercased()) { fine = m.fine + g.location + g.length }
                }
                // un nome da solo ("ho visto Marco") non identifica nessuno: serve anche il cognome
                if fine == m.fine && !rigoroso { continue }
                agg(m.inizio, fine, "PERSONA")
            }
        }
        for re in [parentela, presentazione] {
            for m in re.tutte(testo) {
                guard let g = gruppoN(m) else { continue }
                let n = ns.substring(with: g)
                let prima = n.split(separator: " ").first.map { String($0).lowercased() } ?? ""
                if paroleVuoteNomi.contains(prima) { continue }
                agg(g.location, g.location + g.length, "PERSONA")
            }
        }
        for m in indirizzoNumero.tutte(testo) {
            let parole = ns.substring(with: m.range).lowercased().split(separator: " ")
            if parole.count > 1, nonVie.contains(String(parole[1]).trimmingCharacters(in: .punctuationCharacters)) { continue }
            agg(m.inizio, m.fine, "INDIRIZZO")
        }
        // "via Roma" senza numero civico non e' un indirizzo di qualcuno
        for m in indirizzoNome.tutte(testo) where rigoroso {
            guard let g = gruppoN(m) else { continue }
            let primo = ns.substring(with: g).split(separator: " ").first.map { String($0).lowercased() } ?? ""
            if nonVie.contains(primo) { continue }
            agg(m.inizio, g.location + g.length, "INDIRIZZO")
        }
        for m in capCitta.tutte(testo) {
            let t = ns.substring(with: m.range).lowercased()
            if t.contains("euro") || t.contains("dollar") { continue }
            agg(m.inizio, m.fine, "INDIRIZZO")
        }
        for m in indirizzoEn.tutte(testo) { agg(m.inizio, m.fine, "INDIRIZZO") }
        for m in targa.tutte(testo) { agg(m.inizio, m.fine, "TARGA") }
        for m in targaContesto.tutte(testo) { if let g = gruppoN(m) { agg(g.location, g.location + g.length, "TARGA") } }
        for m in nascita.tutte(testo) { if let g = gruppoN(m) { agg(g.location, g.location + g.length, "NASCITA") } }
        for m in credenziale.tutte(testo) {
            guard let g = gruppoN(m) else { continue }
            // "login con Google" no; "password: Gatto77", "pin 4821", "pass = x" si'
            let valore = ns.substring(with: g)
            let primaDelValore = ns.substring(with: NSRange(location: m.inizio, length: g.location - m.inizio))
            if !rigoroso && !separatoreCredenziale.cerca(primaDelValore) && !valore.contains(where: { !$0.isLetter }) { continue }
            agg(g.location, g.location + g.length, "CREDENZIALE")
        }
        for m in coordinate.tutte(testo) { agg(m.inizio, m.fine, "POSIZIONE") }
        return r
    }

    private static let iban = Rx(#"(?<![A-Za-z0-9])[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,32}"#)
    private static let lunghezzeIban: [String: Int] = [
        "IT": 27, "SM": 27, "VA": 22, "DE": 22, "FR": 27, "MC": 27, "ES": 24, "PT": 25, "GB": 22, "IE": 22, "CH": 21,
        "LI": 21, "AT": 20, "NL": 18, "BE": 16, "LU": 20, "PL": 28, "CZ": 24, "SK": 24, "SI": 19, "HR": 21, "HU": 28,
        "RO": 24, "BG": 22, "GR": 27, "DK": 18, "SE": 24, "NO": 15, "FI": 18, "EE": 20, "LV": 21, "LT": 20, "MT": 31,
        "CY": 28, "TR": 26, "AE": 23, "SA": 24, "IL": 23,
    ]
    private static let carta = Rx(#"(?<!\d|\d[.,])[3-6]\d{3}(?:[ -]?\d){9,15}(?!\d|[.,]\d)"#)
    private static let codiceFiscale = Rx(#"(?<![A-Za-z0-9])[A-Za-z]{6}[0-9LMNPQRSTUVlmnpqrstuv]{2}[ABCDEHLMPRSTabcdehlmprst][0-9LMNPQRSTUVlmnpqrstuv]{2}[A-Za-z][0-9LMNPQRSTUVlmnpqrstuv]{3}[A-Za-z](?![A-Za-z0-9])"#)
    private static let partitaIva = Rx(#"(?<ctx>(?i:p\.?\s?iva|partita\s+iva|vat(?:\s+(?:no|number|id|reg))?\.?|c\.?\s?f\.?|codice\s+fiscale|tax\s+(?:id|code))\W{0,6})?(?<n>(?<![\w])(?:IT\s?)?\d{11}(?![\w]))"#)
    private static let ssn = Rx(#"(?<![\d-])\d{3}-\d{2}-\d{4}(?![\d-])"#)
    private static let conto = Rx(#"(?i:c/c|conto(?:\s+corrente)?|account(?:\s+(?:no|number|nr))?|acct)\.?\s*(?:(?i:n|nr|no|num)\.?\s*)?[:#°]?\s*(?<n>\d[\d \-]{4,22}\d)(?![\d])"#)
    private static let bic = Rx(#"(?i:bic|swift)(?:\s*(?i:code|codice))?\W{0,4}(?<n>[A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)(?![A-Za-z0-9])"#)
    private static let documento = Rx(#"(?i:passaporto|passport|carta\s+d['’]identit[àa]|identity\s+card|id\s+card|patente(?:\s+di\s+guida)?|driver['’]?s?\s+licen[cs]e|documento(?:\s+d['’]identit[àa])?|n\.\s*doc\.?)\W{0,4}(?:(?i:n|nr|no|num)\.?\s*)?[:#°]?\s*(?<n>(?=[A-Z0-9]*\d)[A-Z]{0,3}\d[A-Z0-9]{4,11})(?![A-Za-z0-9])"#)
    private static let telefonoIntl = Rx(#"(?<![\w+])(?:\+|00)[1-9]\d{0,2}[\s.-]?(?:\(0\)[\s.-]?)?\d{2,4}(?:[\s.-]?\d{2,4}){1,4}(?![\w])"#)
    private static let cellulareIt = Rx(#"(?<![\w+]|\d[.,])3\d{2}[\s.-]?\d{3}[\s.-]?\d{3,4}(?!\w|[.,]\d)"#)
    private static let telefonoContesto = Rx(#"(?i:tel|telefono|phone|cell(?:ulare)?|mobile|fax|whatsapp)\.?\s*[:.]?\s*(?<n>[+\d(][\d\s()./-]{5,18}\d)(?![\d])"#)
    /// Dati sanitari personali (categorie particolari GDPR). Solo termini chiaramente medici e personali:
    /// "sensibilizzazione cutanea" di una scheda di sicurezza resta.
    private static let salute = Rx(#"(?<![\w])(?i:diagnosi|diagnosticat[aoie]|ricover(?:o|at[aoie])|malattia|in\s+malattia|certificato\s+medico|cartella\s+clinica|"#
        + #"esami\s+del\s+sangue|invalidit[àa]|disabilit[àa]|gravidanza|incinta|maternit[àa]|chemioterapia|radioterapia|tumore|cancro|"#
        + #"diabete|epilessia|depressione|ansia\s+cronica|disturbo\s+bipolare|psicoterapia|psichiatr[ai]|hiv|aids|sieropositiv[oa]|"#
        + #"medical\s+record|diagnos(?:is|ed)|hospitali[sz]ed|sick\s+leave|pregnan(?:t|cy)|chemotherapy|tumou?r|diabetes|epilepsy|"#
        + #"depression|bipolar|psychiatric|disability|disabled|hiv\s+positive)(?![\w])"#)

    static func trova(_ testo: String) -> [Trovato] {
        let ns = testo as NSString
        var r: [Trovato] = []
        func agg(_ a: Int, _ b: Int, _ cat: String) {
            let t = ns.substring(with: NSRange(location: a, length: b - a))
            let rif = t.filter { !$0.isWhitespace && $0 != "-" && $0 != "." }.uppercased()
            r.append(Trovato(inizio: a, fine: b, testo: t, categoria: cat, rif: rif.isEmpty ? t : rif, fonte: "dizionario"))
        }
        func gruppoN(_ m: NSTextCheckingResult) -> NSRange? {
            let g = m.range(withName: "n")
            return g.location == NSNotFound ? nil : g
        }

        // IBAN: lunghezza del paese + controllo mod 97 (anche se dopo l'IBAN segue altro testo maiuscolo)
        for m in iban.tutte(testo) {
            let s = ns.substring(with: m.range)
            var pos: [Int] = []   // posizione (UTF-16) dopo ogni carattere non-spazio
            var compatto = ""
            for (i, c) in s.utf16.enumerated() where c != 32 {
                compatto.append(Character(UnicodeScalar(c)!))
                pos.append(m.inizio + i + 1)
            }
            let paese = String(compatto.prefix(2))
            let candidati = lunghezzeIban[paese].map { [$0] } ?? Array((15...34).reversed())
            for L in candidati where compatto.count >= L && mod97(String(compatto.prefix(L))) {
                agg(m.inizio, pos[L - 1], "IBAN")
                break
            }
        }
        for m in carta.tutte(testo) {
            let cifre = ns.substring(with: m.range).filter { $0.isNumber }
            if (13...19).contains(cifre.count) && luhn(cifre) { agg(m.inizio, m.fine, "CARTA") }
        }
        for m in codiceFiscale.tutte(testo) where codiceFiscaleValido(ns.substring(with: m.range).uppercased()) {
            agg(m.inizio, m.fine, "CODICE_FISCALE")
        }
        for m in partitaIva.tutte(testo) {
            guard let g = gruppoN(m) else { continue }
            let n = ns.substring(with: g)
            let cifre = String(n.filter { $0.isNumber })
            let conContesto = m.range(withName: "ctx").location != NSNotFound || n.uppercased().hasPrefix("IT")
            if conContesto && partitaIvaValida(cifre) { agg(g.location, g.location + g.length, "PARTITA_IVA") }
        }
        for m in ssn.tutte(testo) { agg(m.inizio, m.fine, "CODICE_FISCALE") }
        for m in conto.tutte(testo) { if let g = gruppoN(m) { agg(g.location, g.location + g.length, "CONTO") } }
        for m in bic.tutte(testo) { if let g = gruppoN(m) { agg(g.location, g.location + g.length, "BIC") } }
        for m in documento.tutte(testo) { if let g = gruppoN(m) { agg(g.location, g.location + g.length, "DOCUMENTO") } }
        for m in telefonoIntl.tutte(testo) where ns.substring(with: m.range).filter({ $0.isNumber }).count >= 8 {
            agg(m.inizio, m.fine, "TELEFONO")
        }
        for m in cellulareIt.tutte(testo) { agg(m.inizio, m.fine, "TELEFONO") }
        for m in telefonoContesto.tutte(testo) {
            guard let g = gruppoN(m) else { continue }
            if ns.substring(with: g).filter({ $0.isNumber }).count >= 6 { agg(g.location, g.location + g.length, "TELEFONO") }
        }
        if quotidiano { r += trovaQuotidiano(testo) }
        for m in salute.tutte(testo) {
            let t = ns.substring(with: m.range)
            r.append(Trovato(inizio: m.inizio, fine: m.fine, testo: t, categoria: "SALUTE", rif: t.lowercased(), fonte: "dizionario"))
        }
        return r
    }

    // MARK: cifre di controllo

    static func mod97(_ s: String) -> Bool {
        guard s.count >= 15 else { return false }
        let riordinato = Array(s.dropFirst(4)) + Array(s.prefix(4))
        var resto = 0
        for c in riordinato {
            let v: Int
            if let d = c.wholeNumberValue, c.isASCII { v = d } else if let a = c.asciiValue, a >= 65, a <= 90 { v = Int(a) - 55 } else { return false }
            resto = v >= 10 ? (resto * 100 + v) % 97 : (resto * 10 + v) % 97
        }
        return resto == 1
    }

    static func luhn(_ cifre: String) -> Bool {
        var somma = 0
        for (i, c) in cifre.reversed().enumerated() {
            guard var d = c.wholeNumberValue else { return false }
            if i % 2 == 1 { d *= 2; if d > 9 { d -= 9 } }
            somma += d
        }
        return somma % 10 == 0
    }

    static func codiceFiscaleValido(_ cf: String) -> Bool {
        let c = Array(cf)
        guard c.count == 16 else { return false }
        let dispari: [Character: Int] = [
            "0": 1, "1": 0, "2": 5, "3": 7, "4": 9, "5": 13, "6": 15, "7": 17, "8": 19, "9": 21,
            "A": 1, "B": 0, "C": 5, "D": 7, "E": 9, "F": 13, "G": 15, "H": 17, "I": 19, "J": 21, "K": 2, "L": 4, "M": 18,
            "N": 20, "O": 11, "P": 3, "Q": 6, "R": 8, "S": 12, "T": 14, "U": 16, "V": 10, "W": 22, "X": 25, "Y": 24, "Z": 23,
        ]
        var somma = 0
        for i in 0..<15 {
            let ch = c[i]
            if i % 2 == 0 {
                guard let v = dispari[ch] else { return false }
                somma += v
            } else if let d = ch.wholeNumberValue {
                somma += d
            } else if let a = ch.asciiValue, a >= 65, a <= 90 {
                somma += Int(a) - 65
            } else {
                return false
            }
        }
        guard let atteso = UnicodeScalar(65 + somma % 26) else { return false }
        return c[15] == Character(atteso)
    }

    static func partitaIvaValida(_ p: String) -> Bool {
        let d = p.compactMap { $0.wholeNumberValue }
        guard d.count == 11, Set(d).count > 1 else { return false }
        var somma = 0
        for i in 0..<10 {
            if i % 2 == 0 { somma += d[i] } else { let x = d[i] * 2; somma += x > 9 ? x - 9 : x }
        }
        return (10 - somma % 10) % 10 == d[10]
    }
}
