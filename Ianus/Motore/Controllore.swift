import Foundation

/// Un dato sensibile trovato nel testo. Posizioni in UTF-16 (come NSString e l'Accessibilita').
struct Trovato: Equatable {
    var inizio: Int
    var fine: Int
    var testo: String
    var categoria: String   // CAS, FORMULA, SIGLA, MATERIA_PRIMA, FORNITORE, CLIENTE, AZIENDA, QTA, ...
    var rif: String         // valore canonico (stesso segnaposto per le varianti)
    var fonte: String       // regola | dizionario | pubblico | marchio | fuzzy | struttura | euristica | sospetto
    var classe: String = "" // famiglia funzionale, se nota
}

/// Mappa dei segnaposto, condivisa tra i messaggi (e con la versione Python: stesso file).
struct StatoSegnaposto: Codable {
    var mappa: [String: String] = [:]       // segnaposto -> valore vero
    var assegnati: [String: String] = [:]   // "modo|LAB|valore" -> segnaposto
    var contatori: [String: Int] = [:]
    var date: [String: Double]? = [:]      // segnaposto -> ultimo uso (per la scadenza)

    mutating func usato(_ seg: String) {
        if date == nil { date = [:] }
        date?[seg] = Date().timeIntervalSince1970
    }
}

final class Controllore {
    static let componenti: Set<String> = ["CAS", "FORMULA", "SIGLA", "MATERIA_PRIMA"]
    static let etichette: [String: String] = [
        "CAS": "CAS", "FORMULA": "MATERIA_PRIMA", "SIGLA": "MATERIA_PRIMA", "MATERIA_PRIMA": "MATERIA_PRIMA",
        "FORNITORE": "AZIENDA", "CLIENTE": "AZIENDA", "ORGANIZZAZIONE": "AZIENDA", "AZIENDA": "AZIENDA",
        "QTA": "QTA", "PREZZO": "PREZZO", "PROCESSO": "PROCESSO", "CODICE": "CODICE", "SOSPETTO": "NOME",
        "PROPRIETA": "PROPRIETA", "CONTATTO": "CONTATTO", "PERSONA": "PERSONA",
    ].merging(DatiPersonali.gruppi) { a, _ in a }
    /// Nome inglese che compare nei segnaposto: [COMPANY_1], [RAW_MATERIAL_1]...
    static let nomiSegnaposto: [String: String] = [
        "MATERIA_PRIMA": "RAW_MATERIAL", "CAS": "CAS", "QTA": "QTY", "FORNITORE": "COMPANY", "CLIENTE": "COMPANY",
        "PREZZO": "PRICE", "AZIENDA": "COMPANY", "PROCESSO": "PROCESS", "CODICE": "CODE", "NOME": "NAME",
        "PROPRIETA": "PROPERTY", "CONTATTO": "CONTACT", "PERSONA": "PERSON",
    ].merging(DatiPersonali.nomi) { a, _ in a }
    static let priorita: [String: Int] = [
        "dizionario": 0, "marchio": 1, "pubblico": 1, "regola": 2, "rapporto": 2, "struttura": 3, "fuzzy": 4,
        "euristica": 5, "ner": 6, "sospetto": 7,
    ]

    let voci: [Voce]
    let soglia: Double
    private(set) var indice: [String: Voce] = [:]
    private var indiceFuzzy: [String: Voce] = [:]
    private(set) var marchi: [String: Marchio] = [:]
    private var marchiRe: Rx?
    let prodotti: [String: String]
    let sigle: [String: String]
    private var perCas: [String: String] = [:]
    private let codiciRe: [Rx]
    let paroleComuni: Set<String>
    var fasce = true            // livello 3: quantita' a fasce ([10–20 % #1])
    var dettaglio = "preciso"   // livello 3: "preciso" o "largo" ([isocianato #1])
    private var maxParole = 1
    /// Parole che non vanno mai mascherate (scelte da te nella scheda dizionari), gia' normalizzate.
    var consentite: Set<String> = []
    /// Solo il dizionario dell'utente (Mac, impostazione di base): niente riconoscimento automatico.
    var soloDizionario = false
    /// Categorie che l'utente mette nel suo dizionario: valgono sempre, qualunque categoria sia accesa.
    static let mie: Set<String> = ["AZIENDA", "MATERIA_PRIMA", "CODICE"]
    /// Ricerca in un elenco esterno, senza caricarlo in memoria (tastiera dell'iPhone: database su file).
    var esterno: ((String) -> Voce?)? {
        didSet { if esterno != nil { maxParole = max(maxParole, 5) } }
    }
    /// Altri riconoscitori (iPhone: nomi di persona trovati dal riconoscitore di Apple).
    var extra: ((String) -> [Trovato])?
    /// Chiave della tabella trasformata in un'impronta (iPhone: i valori veri non si salvano mai).
    var impronta: ((String) -> String)?
    /// false: la tabella non tiene i valori veri (niente ripristino, nessun dato reale salvato).
    var conservaValori = true

    init(voci: [Voce], soglia: Double = 88, marchi: [Marchio], prodotti: [String: String], sigle: [String: String],
         codici: [String], paroleComuni: Set<String>) {
        self.voci = voci
        self.soglia = soglia
        self.prodotti = prodotti
        self.sigle = sigle
        self.paroleComuni = paroleComuni
        self.codiciRe = codici.filter { !$0.spazi.isEmpty }.map { Controllore.modelloCodice($0) }
        // indice: prima gli elenchi pubblici, poi i tuoi (che vincono)
        for v in voci where v.pubblico {
            for forma in [v.nome] + v.varianti {
                indice[v.categoria == "MATERIA_PRIMA" ? forma : Testo.normalizza(forma)] = v
            }
        }
        for v in voci where !v.pubblico {
            for forma in [v.nome] + v.varianti {
                let k = Testo.normalizza(forma)
                indice[k] = v
                indiceFuzzy[k] = v
            }
        }
        for v in voci where !v.cas.isEmpty && !v.classe.isEmpty {
            perCas[v.cas] = v.classe
        }
        // "Dynasylan GLYMO" -> anche "GLYMO" da solo; "Silquest A-174" -> "A-174"
        for v in voci where v.categoria == "MATERIA_PRIMA" && !v.pubblico {
            for forma in [v.nome] + v.varianti {
                let parti = forma.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
                for tok in parti.dropFirst() {
                    let maiuscolo = tok == tok.uppercased() && tok != tok.lowercased()
                    let distintivo = tok.count >= 3 && Regole.lettera.cerca(tok)
                        && (Regole.cifra.cerca(tok) || (maiuscolo && tok.count >= 4))
                    if distintivo {
                        let k = Testo.normalizza(tok)
                        if indice[k] == nil { indice[k] = v }
                    }
                }
            }
        }
        var massimo = 1
        for k in indice.keys {
            let n = k.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).count
            if n > massimo { massimo = n }
        }
        maxParole = min(6, massimo)
        preparaMarchi(marchi)
    }

    /// Le forme dei termini del TUO dizionario (nomi, varianti, sigle distintive), per lo scudo tasti.
    /// Gli elenchi pubblici no: trattenere migliaia di nomi comuni renderebbe la scrittura lenta.
    /// I marchi della libreria (se le liste pubbliche sono attive), per lo scudo tasti.
    var nomiMarchi: [String] {
        return marchi.values.map { $0.nome }.filter { !consentite.contains(Testo.normalizza($0)) }
    }

    var terminiPersonali: [String] {
        var out = indice.filter { !$0.value.pubblico }.map { $0.key }
        for v in voci where !v.pubblico { out.append(v.nome); out += v.varianti }
        return out.filter { !consentite.contains(Testo.normalizza($0)) }
    }

    /// Codici interni scritti in modo semplice: '#' = una cifra, '*' = lettere/cifre.
    static func modelloCodice(_ riga0: String) -> Rx {
        let riga = riga0.spazi
        if riga.contains("#") || riga.contains("*") {
            var p = ""
            for c in riga {
                switch c {
                case "#": p += #"\d"#
                case "*": p += "[A-Za-z0-9]+"
                case " ", "-", "_", "/", ".": p += #"[\s\-_/.]?"#
                default: p += Rx.escape(String(c))
                }
            }
            return Rx(#"(?<![\w-])"# + p + #"(?![\w-])"#, [.caseInsensitive])
        }
        let parole = riga.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { Rx.escape(String($0)) }
        return Rx(#"(?<![\w-])"# + parole.joined(separator: #"\s+"#) + #"(?![\w-])"#, [.caseInsensitive])
    }

    /// Marchio + codice qualsiasi: 'Tinuvin 1130', 'BYK-333', 'Araldite GY 250', 'Vulcan XC72R'.
    private func preparaMarchi(_ elenco: [Marchio]) {
        for m in elenco { marchi[m.nome.lowercased()] = m }
        if marchi.isEmpty { marchiRe = nil; return }
        let nomi = marchi.values.map { $0.nome }.sorted { $0.count > $1.count }
        let alternative = nomi.map { Rx.escape($0) }.joined(separator: "|")
        marchiRe = Rx(#"(?<![\w-])(?<m>(?i:"# + alternative + #"))"#
            + #"(?<cod>[ -]?(?:[A-Z]{1,4}[ -]?)?\d{1,5}"# + Regole.unitaDopo + #"(?:[ -.]?[A-Z]{1,3}\d{0,3})?\+?"#
            + #"|[ -][A-Z][A-Z0-9]{1,6}(?![a-z])|[ -][A-Z](?![\w-]))?(?![\w])"#)   // anche una lettera sola: "Desmodur W", "Tinuvin P"
    }

    // MARK: - Ricerca

    func trova(_ testo: String) -> [Trovato] {
        let ns = testo as NSString
        let u = Array(testo.utf16)
        var r: [Trovato] = []
        func agg(_ m: NSTextCheckingResult, _ cat: String, _ fonte: String, rif: String? = nil) {
            let t = ns.substring(with: m.range)
            r.append(Trovato(inizio: m.inizio, fine: m.fine, testo: t, categoria: cat, rif: rif ?? t, fonte: fonte))
        }
        for m in Regole.cas.tutte(testo) where Regole.casValido(m.gruppo(1, in: ns), m.gruppo(2, in: ns), m.gruppo(3, in: ns)) {
            agg(m, "CAS", "regola")
        }
        for m in Regole.formula.tutte(testo) where Regole.formulaValida(ns.substring(with: m.range)) {
            agg(m, "FORMULA", "regola")
        }
        for m in Regole.sigla.tutte(testo) where Regole.sigleChimiche.contains(ns.substring(with: m.range)) {
            agg(m, "SIGLA", "regola")
        }
        for pat in codiciRe {
            for m in pat.tutte(testo) { agg(m, "CODICE", "dizionario", rif: ns.substring(with: m.range).uppercased()) }
        }
        r += dizionario(testo)
        r += marchiTrovati(testo)
        r += aziende(testo, r)
        r += nomiCodice(testo, u, r)
        r = filtraSigleAmbigue(testo, u, r)
        r += codiciNudi(testo, u, r)
        for m in Regole.qta.tutte(testo) { agg(m, "QTA", "regola") }
        for m in Regole.prezzo.tutte(testo) { agg(m, "PREZZO", "regola") }
        for m in Regole.processo.tutte(testo) { agg(m, "PROCESSO", "regola") }
        for m in Regole.rapporto.tutte(testo) {
            let prima = testo.pezzo(max(0, m.inizio - 8), m.inizio).lowercased()
            let dopo = testo.pezzo(m.fine, m.fine + 12)
            // 10:30 e' un orario; "666: 40 %" e' codice + quantita', non un rapporto
            if !Regole.orarioPrima.cerca(prima) && Regole.unitaDopoRapporto.dallInizio(dopo) == nil { agg(m, "QTA", "rapporto") }
        }
        for m in Regole.proprieta.tutte(testo) {
            let rv = m.range(withName: "v")
            if rv.location == NSNotFound { continue }
            let v = ns.substring(with: rv)
            r.append(Trovato(inizio: rv.location, fine: rv.location + rv.length, testo: v, categoria: "PROPRIETA", rif: v, fonte: "regola"))
        }
        for m in Regole.email.tutte(testo) { agg(m, "CONTATTO", "dizionario", rif: ns.substring(with: m.range).lowercased()) }
        for m in Regole.url.tutte(testo) { agg(m, "CONTATTO", "regola", rif: ns.substring(with: m.range).lowercased()) }
        for m in Regole.persona.tutte(testo) {
            let rn = m.range(withName: "n")
            if rn.location == NSNotFound { continue }
            let n = ns.substring(with: rn)
            r.append(Trovato(inizio: rn.location, fine: rn.location + rn.length, testo: n, categoria: "PERSONA", rif: n, fonte: "regola"))
        }
        r += DatiPersonali.trova(testo)
        if let e = extra { r += e(testo) }
        r = Controllore.senzaSovrapposizioni(r)
        r = Controllore.senzaSovrapposizioni(r + struttura(testo, r))
        r = Controllore.senzaSovrapposizioni(r + sospetti(testo, u, r))
        let segnaposto = Regole.segnaposto.tutte(testo).map { ($0.inizio, $0.fine) }
        if !segnaposto.isEmpty {  // un testo gia' mascherato non si rompe mascherandolo di nuovo
            r = r.filter { t in !segnaposto.contains { $0.0 < t.fine && t.inizio < $0.1 } }
        }
        if !consentite.isEmpty {   // parole che hai scelto di non mascherare mai
            r = r.filter { t in !consentite.contains(Testo.normalizza(t.testo)) && !consentite.contains(Testo.normalizza(t.rif)) }
        }
        return r
    }

    /// Chimica: si mascherano i PRODOTTI con il codice ("Acronal 3939", "Desmodur N 3390") e il tuo dizionario,
    /// non i nomi chimici generici (xilene, TiO2, DGEBA, acetato di butile) ne' un marchio scritto da solo.
    /// I nomi chimici servono comunque a capire che "10 kg" accanto a "xilene" fa parte di una ricetta (si maschera).
    var soloProdottiConCodice = true

    private func soloProdotti(_ r: [Trovato]) -> [Trovato] {
        guard soloProdottiConCodice else { return r }
        return r.filter { t in
            let lab = Controllore.etichette[t.categoria] ?? t.categoria
            guard lab == "MATERIA_PRIMA" else { return true }
            if t.fonte == "dizionario" || t.fonte == "fuzzy" { return true }          // il tuo dizionario vale sempre
            if t.categoria == "FORMULA" || t.categoria == "SIGLA" { return false }   // TiO2, DGEBA: nomi chimici
            if t.fonte == "pubblico" {                                               // sostanze della libreria: no,
                let parole = t.testo.lowercased().split(separator: " ")              // tranne un prodotto con codice
                let marchio = (1...min(2, parole.count)).contains { marchi[parole.prefix($0).joined(separator: " ")] != nil }
                return marchio && t.testo.contains(where: { $0.isNumber })            // ("Tinuvin 1130" e' anche nell'elenco)
            }
            if t.fonte == "marchio" { return marchi[t.testo.lowercased()] == nil }    // marchio + codice, non il marchio da solo
            return t.testo.contains(where: { $0.isNumber })                          // nome + codice ("Resina XR-77")
        }
    }

    private func marchiTrovati(_ testo: String) -> [Trovato] {
        guard let re = marchiRe else { return [] }
        let ns = testo as NSString
        var out: [Trovato] = []
        for m in re.tutte(testo) {
            guard let info = marchi[m.gruppo("m", in: ns).lowercased()] else { continue }
            if info.soloConCodice && m.gruppo("cod", in: ns).isEmpty { continue }  // "Regal", "Ferro" da soli
            let t = ns.substring(with: m.range)
            out.append(Trovato(inizio: m.inizio, fine: m.fine, testo: t, categoria: "MATERIA_PRIMA", rif: t,
                               fonte: "marchio", classe: info.classe))
        }
        return out
    }

    /// Parole con la maiuscola che non sono parole comuni ne' voci note: possibili nomi da verificare.
    private func sospetti(_ testo: String, _ u: [unichar], _ gia: [Trovato]) -> [Trovato] {
        if paroleComuni.isEmpty { return [] }
        let ns = testo as NSString
        let token: [(Int, Int, String)] = Regole.sospetto.tutte(testo).map { ($0.inizio, $0.fine, ns.substring(with: $0.range)) }
        func base(_ w: String) -> String { return (w.components(separatedBy: "'").first ?? w).lowercased() }
        var out: [Trovato] = []
        var i = 0
        while i < token.count {
            var gruppo = [token[i]]
            while i + 1 < token.count && Regole.unoODueSpazi.copre(testo.pezzo(gruppo[gruppo.count - 1].1, token[i + 1].0)) {
                i += 1
                gruppo.append(token[i])
            }
            i += 1
            // la prima parola di una frase con la maiuscola e comune non fa parte del nome
            while let primo = gruppo.first {
                let (fa, _) = Testo.frase(u, primo.0)
                let inizioFrase = fa == primo.0 || testo.pezzo(fa, primo.0).spazi.isEmpty
                if paroleComuni.contains(base(primo.2)) && (inizioFrase || Regole.paroleVuote.contains(primo.2.lowercased())) {
                    gruppo.removeFirst()
                } else {
                    break
                }
            }
            let strane = gruppo.filter { w in
                !paroleComuni.contains(base(w.2)) && indice[Testo.normalizza(w.2)] == nil
                    && !Regole.nonMarchi.contains(w.2.lowercased()) && w.2.count >= 3
            }
            if strane.isEmpty { continue }
            let a = gruppo[0].0, b = gruppo[gruppo.count - 1].1
            if gia.contains(where: { $0.inizio < b && a < $0.fine }) { continue }
            let t = testo.pezzo(a, b)
            out.append(Trovato(inizio: a, fine: b, testo: t, categoria: "SOSPETTO", rif: t, fonte: "sospetto"))
        }
        return out
    }

    /// Blocchi con >=3 righe 'nome + numero': e' una tabella di formulazione.
    private func struttura(_ testo: String, _ gia: [Trovato]) -> [Trovato] {
        let ns = testo as NSString
        var out: [Trovato] = []
        for blocco in Regole.blocco.tutte(testo) {
            let bt = ns.substring(with: blocco.range)
            let bns = bt as NSString
            let righe = Regole.riga.tutte(bt)
            if righe.count < 3 { continue }
            let base = blocco.inizio, fine = blocco.fine
            let conUnita = Regole.unitaStruttura.cerca(bt)
            let conComponenti = gia.contains { base <= $0.inizio && $0.inizio < fine && Controllore.componenti.contains($0.categoria) }
            let conCodici = righe.filter { Regole.cifra.cerca($0.gruppo("nome", in: bns)) }.count >= 2
            if !(conUnita || conComponenti || conCodici) { continue }  // es. elenco presenze
            for m in righe {
                for (gruppo, cat) in [("nome", "MATERIA_PRIMA"), ("num", "QTA")] {
                    let rg = m.range(withName: gruppo)
                    if rg.location == NSNotFound { continue }
                    let a = base + rg.location, b = a + rg.length
                    if !gia.contains(where: { $0.inizio < b && a < $0.fine }) {  // vince il dizionario
                        let t = bns.substring(with: rg)
                        out.append(Trovato(inizio: a, fine: b, testo: t, categoria: cat, rif: t, fonte: "struttura"))
                    }
                }
            }
        }
        return out
    }

    private func dizionario(_ testo: String) -> [Trovato] {
        let ns = testo as NSString
        let parole = Regole.parola.tutte(testo)
        var out: [Trovato] = []
        var i = 0
        while i < parole.count {
            var finestre: [(Int, Int, Int, String, String)] = []
            var n = min(maxParole, parole.count - i)
            while n >= 1 {
                let a = parole[i].inizio, b = parole[i + n - 1].fine
                let frammento = ns.substring(with: NSRange(location: a, length: b - a))
                n -= 1
                if Regole.frammentoVietato.cerca(frammento) { continue }  // un a-capo si', righe vuote/celle/parentesi no
                let chiave = Testo.normalizza(frammento)
                if !chiave.isEmpty { finestre.append((n + 1, a, b, frammento, chiave)) }
            }
            var preso: (Int, Trovato)? = nil
            // 1) corrispondenza esatta, finestra piu' lunga prima
            for (n, a, b, fr, k) in finestre {
                if let v = indice[k] ?? esterno?(k) {
                    preso = (n, Trovato(inizio: a, fine: b, testo: fr, categoria: v.categoria, rif: v.nome,
                                        fonte: v.pubblico ? "pubblico" : "dizionario", classe: v.classe))
                    break
                }
            }
            // 2) tollerante ai refusi (solo i tuoi elenchi), a parita' di numero di parole
            if preso == nil {
                tolleranti: for (n, a, b, fr, k) in finestre where k.count >= 5 {
                    for (kk, v) in indiceFuzzy {
                        let nk = kk.split(separator: " ").count
                        if nk == n && abs(kk.count - k.count) <= 2 && Testo.somiglianza(kk, k) >= soglia {
                            preso = (n, Trovato(inizio: a, fine: b, testo: fr, categoria: v.categoria, rif: v.nome,
                                                fonte: "fuzzy", classe: v.classe))
                            break tolleranti
                        }
                    }
                }
            }
            if let p = preso {
                out.append(p.1)
                i += p.0
            } else {
                i += 1
            }
        }
        return out
    }

    private func filtraSigleAmbigue(_ testo: String, _ u: [unichar], _ r: [Trovato]) -> [Trovato] {
        var out: [Trovato] = []
        for (i, t) in r.enumerated() {
            if t.categoria == "SIGLA" && Regole.sigleAmbigue.contains(t.testo) {
                let (a, b) = Testo.riga(u, t.inizio)
                let riga = testo.pezzo(a, b)
                var altri = false
                for (j, x) in r.enumerated() where j != i && a <= x.inizio && x.inizio < b
                    && Controllore.componenti.contains(x.categoria)
                    && !(x.categoria == "SIGLA" && Regole.sigleAmbigue.contains(x.testo)) {
                    altri = true
                    break
                }
                if !(Regole.qta.cerca(riga) || altri) { continue }
            }
            out.append(t)
        }
        return out
    }

    /// Aziende non in anagrafica. Cedono sempre alle voci di dizionario che si sovrappongono.
    private func aziende(_ testo: String, _ gia: [Trovato]) -> [Trovato] {
        let ns = testo as NSString
        let noti = gia.filter { ["dizionario", "pubblico", "fuzzy", "marchio"].contains($0.fonte) }.map { ($0.inizio, $0.fine) }
        var out: [Trovato] = []
        func spezza(_ s: String) -> [String] {
            return s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" }).map(String.init)
        }
        for m in Regole.spiaAzienda.tutte(testo) {
            // cliente, fornitore o altro: Ianus non sa chi la usa, quindi sono tutte aziende
            let cat = "AZIENDA"
            let rn = m.range(withName: "nome")
            if rn.location == NSNotFound { continue }
            var parole = spezza(ns.substring(with: rn))
            while let ultima = parole.last, Regole.paroleVuote.contains(ultima.lowercased()) { parole.removeLast() }
            if let prima = parole.first, !Regole.paroleVuote.contains(prima.lowercased()) {
                let nome = parole.joined(separator: " ")
                out.append(Trovato(inizio: rn.location, fine: rn.location + nome.lunghezza16, testo: nome, categoria: cat,
                                   rif: nome, fonte: "euristica"))
            }
        }
        for m in Regole.nomeAzienda.tutte(testo) {
            let rn = m.range(withName: "nome")
            if rn.location == NSNotFound { continue }
            var a = rn.location
            let fine = rn.location + rn.length
            var parole = spezza(ns.substring(with: rn))
            while parole.count > 1 && Regole.paroleVuote.contains(parole[0].lowercased()) {
                a += parole[0].lunghezza16 + 1
                parole.removeFirst()
            }
            if parole.count >= 2 {
                let nome = testo.pezzo(a, fine)
                out.append(Trovato(inizio: a, fine: a + nome.lunghezza16, testo: nome, categoria: "AZIENDA", rif: nome, fonte: "euristica"))
            }
        }
        return out.filter { t in !noti.contains { $0.0 < t.fine && t.inizio < $0.1 } }
    }

    private func nomiCodice(_ testo: String, _ u: [unichar], _ gia: [Trovato]) -> [Trovato] {
        let ns = testo as NSString
        var out: [Trovato] = []
        for m in Regole.nomeCodice.tutte(testo) {
            let nome = m.gruppo("nome", in: ns)
            if gia.contains(where: { ["marchio", "dizionario", "pubblico"].contains($0.fonte) && $0.inizio < m.fine && m.inizio < $0.fine }) {
                continue  // gia' riconosciuto come marchio o voce di dizionario
            }
            if Regole.nonMarchi.contains(nome.lowercased()) || Regole.contestoChimico.dallInizio(nome) != nil { continue }
            let (a, b) = Testo.riga(u, m.inizio)
            let riga = testo.pezzo(a, b)
            let vicini = gia.contains { a <= $0.inizio && $0.inizio < b
                && (Controllore.componenti.contains($0.categoria) || $0.categoria == "AZIENDA" || $0.categoria == "FORNITORE") }
            if Regole.contestoChimico.cerca(riga) || Regole.qta.cerca(riga) || vicini {
                let t = ns.substring(with: m.range)
                out.append(Trovato(inizio: m.inizio, fine: m.fine, testo: t, categoria: "MATERIA_PRIMA", rif: t, fonte: "euristica"))
            }
        }
        return out
    }

    /// Codici scritti senza il marchio ("666" invece di "DER 666"): ripetuti dopo che il nome completo
    /// e' gia' comparso nello stesso testo, oppure accanto a una quantita' di formulazione.
    private func codiciNudi(_ testo: String, _ u: [unichar], _ gia: [Trovato]) -> [Trovato] {
        let ns = testo as NSString
        var out: [Trovato] = []
        func libero(_ a: Int, _ b: Int) -> Bool {
            return !gia.contains { $0.inizio < b && a < $0.fine } && !out.contains { $0.inizio < b && a < $0.fine }
        }
        // 1) "DER 666 ... il 666": stesso segnaposto del nome completo
        var noti: [String: Trovato] = [:]
        for t in gia where t.categoria == "MATERIA_PRIMA" {
            let tns = t.testo as NSString
            if let m = Regole.codiceFinale.prima(t.testo) {
                let c = m.gruppo("c", in: tns).uppercased()
                if !c.isEmpty && noti[c] == nil { noti[c] = t }
            }
        }
        for (c, t) in noti {
            let re = Rx(#"(?<![\w.,\-])"# + Rx.escape(c) + #"(?![\w%]|[.,]\d|\s*"# + Regole.unitaFormulazione + #"(?![\w]))"#,
                        [.caseInsensitive])
            for m in re.tutte(testo) where libero(m.inizio, m.fine) {
                out.append(Trovato(inizio: m.inizio, fine: m.fine, testo: ns.substring(with: m.range), categoria: "MATERIA_PRIMA",
                                   rif: t.rif, fonte: "euristica", classe: t.classe))
            }
        }
        // 2) accanto a una quantita' di formulazione: "60 parti 666", "666: 30 %"
        for re in [Regole.codiceDopoQta, Regole.codicePrimaQta] {
            for m in re.tutte(testo) {
                let rc = m.range(withName: "c")
                guard rc.location != NSNotFound, libero(rc.location, rc.location + rc.length) else { continue }
                let unita = m.gruppo("u", in: ns).lowercased()
                if unita.contains("%") || unita.contains("w/w") || unita.contains("p/p") {
                    // con le percentuali serve un contesto chimico: "30 % di 500 persone" resta
                    // paragrafo (fino alle righe vuote): "666: 40 %" in un elenco con una resina
                    let pa = ns.range(of: "\n\n", options: .backwards, range: NSRange(location: 0, length: rc.location)).location
                    let pb = ns.range(of: "\n\n", options: [], range: NSRange(location: rc.location, length: ns.length - rc.location)).location
                    let a = pa == NSNotFound ? 0 : pa, b = pb == NSNotFound ? ns.length : pb
                    let vicini = gia.contains { a <= $0.inizio && $0.inizio < b && Controllore.componenti.contains($0.categoria) }
                    if !(vicini || Regole.contestoChimico.cerca(ns.substring(with: NSRange(location: a, length: b - a)))) { continue }
                }
                let c = ns.substring(with: rc)
                let nota = noti[c.uppercased()]
                out.append(Trovato(inizio: rc.location, fine: rc.location + rc.length, testo: c, categoria: "MATERIA_PRIMA",
                                   rif: nota?.rif ?? c, fonte: "euristica", classe: nota?.classe ?? ""))
            }
        }
        return out
    }

    static func senzaSovrapposizioni(_ r: [Trovato]) -> [Trovato] {
        let ordinati = r.enumerated().sorted { x, y in
            let a = x.element, b = y.element
            if a.inizio != b.inizio { return a.inizio < b.inizio }
            let la = a.fine - a.inizio, lb = b.fine - b.inizio
            if la != lb { return la > lb }
            let pa = priorita[a.fonte] ?? 9, pb = priorita[b.fonte] ?? 9
            if pa != pb { return pa < pb }
            return x.offset < y.offset  // stabile, come Python
        }.map { $0.element }
        var out: [Trovato] = []
        var fine = -1
        for t in ordinati where t.inizio >= fine {
            out.append(t)
            fine = t.fine
        }
        return out
    }

    // MARK: - Formulazioni e mascheratura

    /// Blocchi (paragrafi o gruppi di righe) con >=2 componenti e >=2 quantita'.
    func formulazioni(_ testo: String, _ trovati: [Trovato]) -> [(Int, Int)] {
        var blocchi: [(Int, Int)] = []
        for m in Regole.blocco.tutte(testo) {
            let a = m.inizio, b = m.fine
            let dentro = trovati.filter { a <= $0.inizio && $0.inizio < b }
            var comp = Set(dentro.filter { Controllore.componenti.contains($0.categoria) }.map { $0.rif })
            let qta = dentro.filter { $0.categoria == "QTA" }
            // "silano 2 %", "resina acrilica 60 %": ingredienti generici con quantita'
            for q in qta {
                let prima = testo.pezzo(max(a, q.inizio - 30), q.inizio)
                let pns = prima as NSString
                if let g = Regole.parolaSemplice.tutte(prima).last {
                    let w = pns.substring(with: g.range)
                    if Regole.contestoChimico.dallInizio(w) != nil { comp.insert(w.lowercased()) }
                }
            }
            if comp.count >= 2 && qta.count >= 2 { blocchi.append((a, b)) }
        }
        return blocchi
    }

    /// Cosa verra' davvero sostituito. `attive` = categorie scelte nelle impostazioni (nil = tutte).
    func daMascherare(_ testo: String, attive: Set<String>? = nil) -> [Trovato] {
        let u = Array(testo.utf16)
        let trovati = trova(testo)
        let blocchi = formulazioni(testo, trovati)
        let componenti = trovati.filter { Controllore.componenti.contains($0.categoria) }
        func componenteVicino(_ t: Trovato) -> Bool {
            let (a, b) = Testo.frase(u, t.inizio)
            return componenti.contains { a <= $0.inizio && $0.inizio < b }
        }
        func eMia(_ t: Trovato) -> Bool {
            return (t.fonte == "dizionario" || t.fonte == "fuzzy") && Controllore.mie.contains(Controllore.etichette[t.categoria] ?? t.categoria)
        }
        // le tue materie prime: le loro quantita' fanno parte della ricetta
        let mieMaterie = trovati.filter { eMia($0) && (Controllore.etichette[$0.categoria] ?? $0.categoria) == "MATERIA_PRIMA" }
        func vicinoAMia(_ t: Trovato) -> Bool {
            let (a, b) = Testo.frase(u, t.inizio)
            return mieMaterie.contains { a <= $0.inizio && $0.inizio < b }
        }
        var out: [Trovato] = []
        for t in trovati {
            let lab = Controllore.etichette[t.categoria] ?? t.categoria
            let mia = eMia(t)
            if soloDizionario && !mia {
                // solo dizionario: si maschera anche la quantita' (45 parti, 2 %) scritta accanto a una tua materia prima
                if lab == "QTA" && vicinoAMia(t) { out.append(t) }
                continue
            }
            if mia { out.append(t); continue }   // dal tuo dizionario: sempre
            if let attive = attive, !attive.contains(lab) { continue }
            if lab == "NOME" && (attive == nil || !(attive ?? []).contains("NOME")) { continue }
            let (fa, fb) = Testo.frase(u, t.inizio)
            let laFrase = testo.pezzo(fa, fb)
            if lab == "QTA" && t.fonte == "rapporto" {
                if !(componenteVicino(t) || Regole.contestoRapporto.cerca(laFrase)) { continue }
                out.append(t)
                continue
            }
            if lab == "QTA" {
                let inBlocco = blocchi.contains { $0.0 <= t.inizio && t.inizio < $0.1 }
                if !(t.fonte == "struttura" || componenteVicino(t) || (inBlocco && Regole.contestoChimico.cerca(laFrase))) {
                    continue  // "il 30% del budget" resta; "il 2% di Tinuvin 292" no
                }
            }
            if lab == "PROCESSO" {
                let inBlocco = blocchi.contains { fa <= $0.0 && $0.0 < fb }
                if !(componenteVicino(t) || inBlocco || Regole.contestoProcesso.cerca(laFrase)) {
                    continue  // "30 gradi in reparto" resta; "cura 2 h a 80 °C" no
                }
            }
            out.append(t)
        }
        return soloProdotti(out)
    }

    /// La parola che stai ancora scrivendo (finisce dove finisce il testo, senza spazio dopo):
    /// "Tinuvin 29" non e' ancora un dato sensibile, potresti scrivere "Tinuvin 292". Si segnala quando la finisci.
    static func inScrittura(_ t: Trovato, _ testo: String) -> Bool {
        let ns = testo as NSString
        guard t.fine >= ns.length, ns.length > 0, let u = UnicodeScalar(ns.character(at: ns.length - 1)) else { return false }
        return CharacterSet.alphanumerics.contains(u)
    }

    /// Possibili nomi sconosciuti da far verificare all'utente.
    func sospetti(_ testo: String) -> [Trovato] {
        if soloDizionario { return [] }
        return trova(testo).filter { $0.categoria == "SOSPETTO" }
    }

    /// Famiglia funzionale di un componente (livello 3). Vuoto se sconosciuta.
    /// Come si scrive il segnaposto: "quadre" [COMPANY_1], "caporali" «COMPANY_1», "nudo" COMPANY_1.
    var stile = "quadre" {
        didSet { Regole.impostaStile(stile) }
    }

    func racchiudi(_ s: String) -> String {
        switch stile {
        case "caporali": return "«" + s + "»"
        case "nudo": return s
        default: return "[" + s + "]"
        }
    }

    /// Descrizioni del livello 3 scelte da te (nome normalizzato -> descrizione): vincono su quelle di serie.
    var descrizioniPersonali: [String: String] = [:]

    /// La tua descrizione per questo dato: per il nome trovato, per la voce, o per il marchio
    /// (le prime 1-3 parole: "Acronal S 400" usa quella di "Acronal").
    func descrizionePersonale(_ t: Trovato) -> String? {
        if descrizioniPersonali.isEmpty { return nil }
        for k in [Testo.normalizza(t.testo), Testo.normalizza(t.rif)] where !k.isEmpty {
            if let d = descrizioniPersonali[k] { return d }
        }
        let parole = Testo.normalizza(t.testo).split(separator: " ")
        var n = min(3, parole.count - 1)
        while n >= 1 {
            if let d = descrizioniPersonali[parole.prefix(n).joined(separator: " ")] { return d }
            n -= 1
        }
        return nil
    }

    func descrivi(_ t: Trovato) -> String {
        if let d = descrizionePersonale(t) { return d }
        let prodotto = prodotti[Testo.compatta(t.testo)] ?? prodotti[Testo.compatta(t.rif)]
        if t.fonte == "dizionario" && !t.classe.isEmpty { return t.classe }
        if let p = prodotto, !p.isEmpty { return p }
        if !t.classe.isEmpty { return t.classe }
        if t.categoria == "CAS" { return perCas[t.testo] ?? "" }
        if t.categoria == "SIGLA" || t.categoria == "FORMULA" {
            if let s = sigle[t.testo] { return s }
            if t.categoria == "SIGLA" { return "" }
            var senza = t.testo
            for e in ["Cl", "Ca", "Co", "Cr", "Cu", "Cd", "Cs", "Ce"] { senza = senza.replacingOccurrences(of: e, with: "") }
            return senza.contains("C") ? "" : "inorganic compound"
        }
        // nome trovato per struttura/euristica: prova marchio sulla prima parola o sostanza pubblica
        let prima = t.testo.split(separator: " ").first.map { String($0).lowercased() } ?? ""
        if let m = marchi[prima] { return m.classe }
        let k = Testo.normalizza(t.testo)
        return indice[k]?.classe ?? esterno?(k)?.classe ?? ""
    }

    /// Per ogni dato sensibile, il testo che lo sostituisce. Livello 1 = nessuna sostituzione,
    /// 2 = categoria [MATERIA_PRIMA_1], 3 = famiglia funzionale [resina epossidica #1].
    func sostituzioni(_ testo: String, attive: Set<String>?, stato: inout StatoSegnaposto, livello: Int) -> [(Trovato, String)] {
        let trovati = daMascherare(testo, attive: attive)
        if livello <= 1 { return trovati.map { ($0, "") } }
        var out: [(Trovato, String)] = []
        for t in trovati { out.append((t, segnaposto(t, stato: &stato, livello: livello))) }
        return out
    }

    /// Segnaposto di un singolo dato (lo stesso dato ha sempre lo stesso segnaposto).
    func segnaposto(_ t: Trovato, stato: inout StatoSegnaposto, livello: Int) -> String {
        let lab = Controllore.etichette[t.categoria] ?? t.categoria
        let modo: String
        if livello >= 3 && (lab == "MATERIA_PRIMA" || lab == "CAS") {
            modo = "3" + String(dettaglio.prefix(1))
        } else if livello >= 3 && lab == "AZIENDA" && (!t.classe.isEmpty || descrizionePersonale(t) != nil) {
            modo = "3" + String(dettaglio.prefix(1))
        } else if livello >= 3 && (lab == "QTA" || lab == "PROCESSO") && fasce {
            modo = "3f"
        } else {
            modo = "2"
        }
        let valore = ["QTA", "PREZZO", "PROCESSO", "PROPRIETA"].contains(lab) ? t.testo : t.rif
        let chiaro = modo + "|" + lab + "|" + valore
        let chiave = impronta?(chiaro) ?? chiaro
        if let s = stato.assegnati[chiave] {
            stato.usato(s)
            return s
        }
        var base = ""
        if livello >= 3 && (lab == "MATERIA_PRIMA" || lab == "CAS") {
            var desc = descrivi(t)
            if desc.isEmpty { desc = lab == "MATERIA_PRIMA" ? "raw material" : "substance" }
            if dettaglio == "largo" { desc = Regole.famigliaLarga(desc) }
            base = lab == "CAS" ? "CAS of " + desc : desc
        } else if livello >= 3 && (lab == "QTA" || lab == "PROCESSO") && fasce {
            base = Regole.fascia(t.testo)
        } else if livello >= 3 && lab == "AZIENDA" && (!t.classe.isEmpty || descrizionePersonale(t) != nil) {
            // aziende: il settore (dalla libreria o dalla descrizione che hai scritto tu), mai il nome
            base = dettaglio == "largo" ? "company" : (descrizionePersonale(t) ?? t.classe)
        }
        let seg: String
        if !base.isEmpty {
            let n = (stato.contatori[base] ?? 0) + 1
            stato.contatori[base] = n
            seg = racchiudi(base + " #" + String(n))
        } else {
            let nome = DatiPersonali.nomi[t.categoria] ?? Controllore.nomiSegnaposto[lab] ?? lab
            let n = (stato.contatori[nome] ?? 0) + 1
            stato.contatori[nome] = n
            seg = racchiudi(nome + "_" + String(n))
        }
        stato.assegnati[chiave] = seg
        if conservaValori { stato.mappa[seg] = t.testo }
        stato.usato(seg)
        return seg
    }

    /// Sostituisce con segnaposto.
    func maschera(_ testo: String, attive: Set<String>?, stato: inout StatoSegnaposto, livello: Int) -> String {
        if livello <= 1 { return testo }
        let ns = testo as NSString
        var pezzi = ""
        var pos = 0
        for (t, seg) in sostituzioni(testo, attive: attive, stato: &stato, livello: livello) {
            pezzi += ns.substring(with: NSRange(location: pos, length: t.inizio - pos))
            pezzi += seg
            pos = t.fine
        }
        pezzi += ns.substring(from: pos)
        return pezzi
    }

    /// Rimette i valori veri anche se l'AI ha alterato un po' i segnaposto ('resina epossidica #1'
    /// senza parentesi, maiuscole, '-' al posto di '–'). Restituisce anche i segnaposto non riconosciuti.
    static func rimetti(_ testo0: String, mappa: [String: String]) -> (String, [String]) {
        var testo = testo0
        let chiavi = mappa.keys.sorted { $0.count > $1.count }
        // sostituzione esatta solo per i segnaposto con le parentesi: "COMPANY_1" senza parentesi
        // e' anche dentro "COMPANY_12", quindi quelli passano dal confronto con i confini di parola qui sotto
        for seg in chiavi where seg.hasPrefix("[") || seg.hasPrefix("«") {
            testo = testo.replacingOccurrences(of: seg, with: mappa[seg] ?? seg)
        }
        let soloLettere = Rx.intera(#"[A-Z_]+_\d+"#)
        for seg in chiavi {
            guard seg.count >= 2, let v = mappa[seg] else { continue }
            // il segnaposto senza le sue parentesi (qualunque stile)
            let chiuso = (seg.hasPrefix("[") && seg.hasSuffix("]")) || (seg.hasPrefix("«") && seg.hasSuffix("»"))
            let interno = chiuso ? String(seg.dropFirst().dropLast()) : seg
            if !(interno.contains("#") || soloLettere.copre(interno)) { continue }
            var parti: [String] = []
            for c in interno {
                if c == " " { parti.append(#"\s+"#) }
                else if c == "–" || c == "-" { parti.append("[–-]") }
                else { parti.append(Rx.escape(String(c))) }
            }
            let flessibile = parti.joined(separator: #"\s*"#).replacingOccurrences(of: #"\s*\s+\s*"#, with: #"\s+"#)
            let pat = Rx(#"[\[«]\s*"# + flessibile + #"\s*[\]»]|(?<![\w#\[«])"# + flessibile + #"(?![\w\]»])"#, [.caseInsensitive])
            testo = pat.sostituisci(testo, con: v)
        }
        let ns = testo as NSString
        let rimasti = Regole.segnaposto.tutte(testo).map { ns.substring(with: $0.range) }
        return (testo, rimasti)
    }
}

/// Mappa dei segnaposto su disco: CIFRATA (Cassaforte), esclusa dai backup, con scadenza.
/// E' l'unico posto dove i segnaposto sono collegati ai valori veri: non viene mai inviata a nessuno.
enum ArchivioSegnaposto {
    /// Dopo quanti giorni senza uso un segnaposto si cancella (0 = mai). Lo imposta Servizio.
    static var scadenzaGiorni = 30
    /// true: la tabella non tocca mai il disco (si perde chiudendo Ianus).
    static var soloMemoria = false
    private static var memoria: StatoSegnaposto?   // tabella tenuta solo in memoria

    static func carica() -> StatoSegnaposto {
        var s: StatoSegnaposto
        if soloMemoria || !Cassaforte.attiva || Cassaforte.soloInMemoria {
            s = memoria ?? StatoSegnaposto()
        } else if let d = Cassaforte.leggi(Cartelle.fileSegnaposto),
                  let v = try? JSONDecoder().decode(StatoSegnaposto.self, from: d) {
            s = v
        } else if let d = try? Data(contentsOf: Cartelle.segnapostoVecchio),
                  var v = try? JSONDecoder().decode(StatoSegnaposto.self, from: d) {
            // vecchio file in chiaro (versione Python): si importa, si cifra e si distrugge
            for k in v.mappa.keys { v.usato(k) }
            if scriviSuDisco(v) { Cassaforte.distruggi(Cartelle.segnapostoVecchio) }
            s = v
        } else {
            s = StatoSegnaposto()
        }
        return scaduti(s)
    }

    /// Toglie i segnaposto non usati da piu' di `scadenzaGiorni`.
    private static func scaduti(_ s0: StatoSegnaposto) -> StatoSegnaposto {
        guard scadenzaGiorni > 0, let date = s0.date else { return s0 }
        let limite = Date().timeIntervalSince1970 - Double(scadenzaGiorni) * 86_400
        let vecchi = Set(date.filter { $0.value < limite }.map { $0.key })
        if vecchi.isEmpty { return s0 }
        var s = s0
        for k in vecchi {
            s.mappa[k] = nil
            s.date?[k] = nil
        }
        s.assegnati = s.assegnati.filter { !vecchi.contains($0.value) }
        return s
    }

    @discardableResult
    private static func scriviSuDisco(_ s: StatoSegnaposto) -> Bool {
        try? FileManager.default.createDirectory(at: Cartelle.dati, withIntermediateDirectories: true)
        if soloMemoria { memoria = s; return false }
        guard let d = try? JSONEncoder().encode(s) else { return false }
        if Cassaforte.scrivi(d, in: Cartelle.fileSegnaposto) { return true }
        memoria = s
        return false
    }

    /// Unisce con quanto gia' salvato e salva (cifrato).
    @discardableResult
    static func salva(_ stato: StatoSegnaposto) -> StatoSegnaposto {
        let disco = carica()
        var unito = StatoSegnaposto()
        unito.mappa = disco.mappa.merging(stato.mappa) { _, nuovo in nuovo }
        unito.assegnati = disco.assegnati.merging(stato.assegnati) { _, nuovo in nuovo }
        unito.contatori = disco.contatori.merging(stato.contatori) { max($0, $1) }
        unito.date = (disco.date ?? [:]).merging(stato.date ?? [:]) { max($0, $1) }
        scriviSuDisco(unito)
        return unito
    }

    /// Cancella tutto, sovrascrivendo i file.
    static func azzera() {
        memoria = nil
        Cassaforte.distruggi(Cartelle.fileSegnaposto)
        Cassaforte.distruggi(Cartelle.segnapostoVecchio)
    }

    static var quanti: Int { return carica().mappa.count }

    /// Salvataggio appena acceso: porta su disco (cifrata) la tabella tenuta in memoria.
    static func passaSuDisco() {
        guard !soloMemoria, let m = memoria else { return }
        memoria = nil
        salva(m)
    }

    /// Salvataggio spento: tiene in memoria quanto c'era su disco, finche' Ianus e' aperto.
    static func tieniInMemoria() {
        memoria = carica()
    }
}

/// Testi uguali sul Mac e sull'iPhone (stessi nomi, stesse spiegazioni).
enum TestiIanus {
    /// Categorie del riconoscimento automatico, nell'ordine mostrato.
    static let categorie: [(String, String)] = [
        ("MATERIA_PRIMA", "Raw materials and brands"), ("CAS", "CAS numbers"), ("QTA", "Quantities in formulations"),
        ("PROCESSO", "Process conditions"), ("PROPRIETA", "Properties (EEW, viscosity, Tg…)"),
        ("AZIENDA", "Companies"), ("PREZZO", "Prices"), ("CODICE", "Internal codes"),
        ("CONTATTO", "Emails and websites"), ("PERSONA", "People's names"), ("INDIRIZZO", "Home addresses"),
        ("FINANZA", "Bank accounts, IBAN, cards, BIC"), ("IDENTITA", "Tax codes, VAT numbers, ID documents, phones"),
        ("CREDENZIALI", "Passwords and PINs"), ("SALUTE", "Health information"),
    ]
    /// I tre livelli.
    static let livelli: [(Int, String, String)] = [
        (1, "Warn", "Private words are highlighted and counted. Your text is not changed."),
        (2, "Replace", "Private words become placeholders, e.g. “Veltra” → [COMPANY_1]. The AI never sees the real word."),
        (3, "Describe", "Like Replace, but raw materials become descriptions, e.g. [epoxy resin #1], so the AI still understands the formulation."),
    ]
    static func nomeLivello(_ l: Int) -> String {
        let i = max(1, min(3, l)) - 1
        return "\(livelli[i].0) · \(livelli[i].1)"
    }
    /// Che cosa e' una materia prima (livello 3).
    static let tipiMateria = ["epoxy resin", "polyester resin", "acrylic resin", "polyurethane resin", "silicone resin",
                              "phenolic resin", "curing agent / hardener", "isocyanate", "catalyst / accelerator",
                              "solvent", "reactive diluent", "wetting / dispersing additive", "defoamer", "levelling additive",
                              "adhesion promoter (silane)", "UV / light stabilizer", "antioxidant", "filler", "pigment",
                              "plasticizer", "flame retardant", "rheology modifier", "additive"]
}

// MARK: - Scudo tasti

/// Scudo tasti: decide, lettera per lettera, cosa puo' arrivare al campo di una chat.
/// Le lettere che possono formare un termine del tuo dizionario restano fuori dal campo finche' la parola
/// non e' finita: se e' un termine protetto arriva gia' mascherata, altrimenti arriva com'era.
/// Cosi' la pagina non vede mai un termine protetto, nemmeno per un istante e nemmeno se lo scrivi e poi lo cancelli.
/// Solo in memoria: il testo trattenuto sparisce appena esce.
final class Scudo {
    private(set) var termini = Set<String>()
    private var prefissi = Set<String>()
    /// Marchi della libreria (es. "acronal"): dopo il marchio si aspetta il codice del grado ("Acronal 3939",
    /// "Araldite GY 250") e si maschera tutto insieme, cosi' il livello 3 descrive quel grado e non solo la famiglia.
    private var marchi = Set<String>()
    /// chiave -> la forma scritta nel dizionario (e' quella che si maschera: il motore la conosce)
    private var originale: [String: String] = [:]
    /// Il testo tenuto fuori dal campo (lo vede solo l'utente, in un'etichetta).
    private(set) var trattenuto = ""
    /// Il prossimo carattere comincia una parola? Quando non si sa: si' (e' il lato sicuro).
    private var inizioParola = true
    /// Termine completo -> testo da scrivere al suo posto (segnaposto).
    var maschera: (String) -> String = { $0 }

    init(termini elenco: [String], marchi nomiMarchi: [String] = []) {
        for t in elenco {
            let k = Scudo.chiave(t).trimmingCharacters(in: .whitespaces)
            aggiungi(k, t)
            // "BYK-333" vale anche scritto attaccato: "byk333"
            if k.contains(" ") { aggiungi(k.replacingOccurrences(of: " ", with: ""), t) }
        }
        for m in nomiMarchi {
            let k = Scudo.chiave(m).trimmingCharacters(in: .whitespaces)
            guard k.count >= 2, let primo = k.first, Scudo.alfanumerico(primo) else { continue }
            marchi.insert(k)
            var p = ""
            for c in k { p.append(c); prefissi.insert(p) }
        }
    }

    /// Fine del marchio piu' lungo all'inizio del testo (0 = nessun marchio). "byk333": il marchio finisce prima delle cifre.
    private func fineMarchio(_ s: String) -> Int {
        if marchi.isEmpty { return 0 }
        let car = Array(s)
        var migliore = 0
        var p = ""
        for i in 0..<car.count {
            p.append(car[i])
            guard Scudo.alfanumerico(car[i]) else { continue }
            let dopo: Character? = i + 1 < car.count ? car[i + 1] : nil
            let confine = dopo == nil || !Scudo.alfanumerico(dopo!) || (dopo!.isNumber && car[i].isLetter)
            if confine && marchi.contains(Scudo.chiave(p).trimmingCharacters(in: .whitespaces)) { migliore = i + 1 }
        }
        return migliore
    }

    /// Quello che segue il marchio puo' essere (anche a meta') il codice di un grado?
    /// Come il motore: [lettere maiuscole] numero [suffisso maiuscolo], es. " 3939", " S 400", "-333", " N 3390", " 828 EL".
    static func codaCodice(_ t: String) -> Bool {
        if t.isEmpty { return true }
        var pezzi: [String] = []
        var cur = ""
        var sepPrima = false
        for (i, c) in t.enumerated() {
            if alfanumerico(c) {
                cur.append(c); sepPrima = false
            } else if c == " " || c == "-" || c == "." {
                if sepPrima || (i == 0 && c == ".") { return false }
                if !cur.isEmpty { pezzi.append(cur); cur = "" }
                sepPrima = true
            } else {
                return false
            }
        }
        if !cur.isEmpty { pezzi.append(cur) }
        if pezzi.count > 3 { return false }
        func maiuscole(_ x: String, _ max: Int) -> Bool {
            return !x.isEmpty && x.count <= max && x.allSatisfy { $0.isASCII && $0.isUppercase }
        }
        var numero = false, prima = false, suffisso = false
        for x in pezzi {
            if !numero {
                if x.contains(where: { $0.isNumber }) { numero = true }
                else if !prima && maiuscole(x, 7) { prima = true }
                else { return false }
            } else {
                // suffisso: 1-3 maiuscole e al piu' 3 cifre ("EL", "R2")
                let lettere = String(x.prefix { $0.isLetter })
                let cifre = String(x.dropFirst(lettere.count))
                if suffisso || !maiuscole(lettere, 3) || cifre.count > 3 || !cifre.allSatisfy({ $0.isNumber }) { return false }
                suffisso = true
            }
        }
        return true
    }

    /// Marchio + (inizio di un) codice: "Acronal", "Acronal ", "Acronal 39", "Araldite GY 2".
    private func conMarchio(_ s: String) -> Bool {
        let f = fineMarchio(s)
        return f > 0 && Scudo.codaCodice(String(Array(s)[f...]))
    }

    /// Si sta aspettando il codice dopo un marchio: la tastiera aspetta un po' di piu' prima di far uscire il testo.
    var attendeCodice: Bool { return !trattenuto.isEmpty && conMarchio(trattenuto) }

    private func aggiungi(_ k: String, _ t: String) {
        guard k.count >= 2, let primo = k.first, Scudo.alfanumerico(primo) else { return }
        termini.insert(k)
        if originale[k] == nil { originale[k] = t }
        var p = ""
        for c in k {
            p.append(c)
            prefissi.insert(p)
        }
    }

    var vuoto: Bool { return termini.isEmpty }
    /// Quello che e' trattenuto e' gia' un termine protetto intero?
    var completo: Bool {
        return !trattenuto.isEmpty && (termini.contains(Scudo.chiave(trattenuto)) || conMarchio(trattenuto))
    }

    static func alfanumerico(_ c: Character) -> Bool { return c.isLetter || c.isNumber }

    /// Minuscole, senza accenti; ogni segno che non e' lettera o cifra diventa uno spazio (uno solo).
    /// Cosi' "Tinuvin-292", "TINUVIN 292" e "tinuvin  292" sono la stessa cosa.
    static func chiave(_ s: String) -> String {
        let f = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
        var out = ""
        for c in f {
            if alfanumerico(c) {
                out.append(c)
            } else if out.last != " " {
                out.append(" ")
            }
        }
        return out
    }

    /// Un carattere scritto. Restituisce il testo da far arrivare al campo ("" = trattenuto).
    func scrivi(_ c: Character) -> String {
        if trattenuto.isEmpty {
            if inizioParola && Scudo.alfanumerico(c) && prefissi.contains(Scudo.chiave(String(c))) {
                trattenuto = String(c)
                return ""
            }
            inizioParola = !Scudo.alfanumerico(c)
            return String(c)
        }
        let nuovo = trattenuto + String(c)
        // marchio seguito (forse) dal codice del grado: si aspetta, anche dopo lo spazio
        if conMarchio(nuovo) {
            trattenuto = nuovo
            return ""
        }
        // spazio o a capo: se la parola e' gia' un tuo termine intero parte subito (mascherata);
        // se e' l'inizio di un termine di piu' parole ("BYK" di "BYK 333") resta trattenuta con lo spazio
        if c.isWhitespace {
            if termini.contains(Scudo.chiave(trattenuto)) || !prefissi.contains(Scudo.chiave(nuovo)) {
                trattenuto = ""
                return rilascia(nuovo, fine: false)
            }
            trattenuto = nuovo
            return ""
        }
        if prefissi.contains(Scudo.chiave(nuovo)) {
            trattenuto = nuovo
            return ""
        }
        trattenuto = ""
        return rilascia(nuovo, fine: false)
    }

    /// Testo che esce dallo scudo: il termine protetto piu' lungo all'inizio diventa segnaposto, il resto si riesamina.
    private func rilascia(_ s: String, fine: Bool) -> String {
        let car = Array(s)
        if car.isEmpty { return "" }
        var migliore = 0
        var daMarchio = false
        var p = ""
        for i in 0..<car.count {
            p.append(car[i])
            guard Scudo.alfanumerico(car[i]) else { continue }
            let chiuso = i + 1 == car.count ? fine : !Scudo.alfanumerico(car[i + 1])
            guard chiuso else { continue }
            if termini.contains(Scudo.chiave(p)) { migliore = i + 1; daMarchio = false }
            else if conMarchio(p) { migliore = i + 1; daMarchio = true }   // "Acronal 3939": marchio + codice
        }
        var out: String
        let resto: ArraySlice<Character>
        if migliore > 0 {
            let termine = String(car[0..<migliore])
            let forma = daMarchio ? termine : (originale[Scudo.chiave(termine)] ?? termine)
            let m = maschera(forma)
            out = (m.isEmpty || m == forma) ? termine : m
            inizioParola = false
            resto = car[migliore...]
        } else {
            out = String(car[0])
            inizioParola = !Scudo.alfanumerico(car[0])
            resto = car[1...]
        }
        for c in resto { out += scrivi(c) }
        if fine && !trattenuto.isEmpty {
            let t = trattenuto
            trattenuto = ""
            out += rilascia(t, fine: true)
        }
        return out
    }

    /// La parola finisce senza un altro carattere (Invio, clic, frecce, scorciatoie): esce tutto, mascherato se serve.
    func svuota() -> String {
        guard !trattenuto.isEmpty else { inizioParola = true; return "" }
        let t = trattenuto
        trattenuto = ""
        let out = rilascia(t, fine: true)
        inizioParola = true
        return out
    }

    /// Cancella: se c'e' testo trattenuto si toglie da li' (il campo non l'ha mai visto). true = tasto consumato.
    @discardableResult
    func cancella() -> Bool {
        guard !trattenuto.isEmpty else { inizioParola = true; return false }
        trattenuto.removeLast()
        if trattenuto.isEmpty { inizioParola = true }
        return true
    }

    /// Campo cambiato o cursore spostato altrove: si riparte da capo (il testo trattenuto si butta).
    func azzera() {
        trattenuto = ""
        inizioParola = true
    }
}

/// Prova dello scudo tasti (dentro "Run benchmark"): frasi scritte lettera per lettera con un dizionario di prova.
/// Controlla il testo finale e che, a nessun tasto, il campo contenga un termine protetto in chiaro.
enum ProvaScudo {
    static let termini = ["BASF", "BASF Coatings", "Tinuvin 292", "Tinuvin", "Acme S.r.l.", "A-174", "N33",
                          "Dynasylan GLYMO", "Müller Chemie", "BYK-333"]
    static let segnaposto = ["basf": "[X_1]", "basf coatings": "[X_2]", "tinuvin 292": "[X_3]", "tinuvin": "[X_4]",
                             "a 174": "[X_5]", "n33": "[X_6]", "acme s r l": "[X_7]", "muller chemie": "[X_8]",
                             "dynasylan glymo": "[X_9]", "byk 333": "[X_10]"]
    /// "\u{8}" = cancella, "\u{0}" = fine parola senza altri tasti (Invio, clic).
    static let casi: [(String, String)] = [
        ("il cliente BASF vuole", "il cliente [X_1] vuole"),
        ("BASF.", "[X_1]."),
        ("BASE e basso", "BASE e basso"),
        ("BASF Coatings ok", "[X_1] Coatings ok"),
        ("BASF Corp", "[X_1] Corp"),
        ("usa Tinuvin 292 al 2%", "usa [X_4] 292 al 2%"),
        ("usa Tinuvin 29x", "usa [X_4] 29x"),
        ("Tinuvin-292,", "[X_3],"),
        ("silano A-174 e N33", "silano [X_5] e [X_6]"),
        ("n33 hardener", "[X_6] hardener"),
        ("and acme s.r.l. paid", "and [X_7]. paid"),
        ("acmeX", "acmeX"),
        ("xbasf", "xbasf"),
        ("müller chemie gmbh", "[X_8] gmbh"),
        ("Muller Chemie", "[X_8]"),
        ("BAS\u{8}\u{8}\u{8}ciao", "ciao"),
        ("BASF\u{8}\u{8}\u{8}\u{8}ok", "ok"),
        ("BASF\u{0}", "[X_1]"),
        ("BAS\u{0}", "BAS"),
        ("Dynasylan GLYMO!", "[X_9]!"),
        ("ciao basf", "ciao [X_1]"),
        ("aggiungo byk 333 al 2%", "aggiungo [X_10] al 2%"),
        ("BYK-333 e BYK 333", "[X_10] e [X_10]"),
        ("byk333 ok", "[X_10] ok"),
        ("byk e altro", "byk e altro"),
        ("byk 3x", "byk 3x"),
    ]
    static let spie = ["basf", "tinuvin", "174", "n33", "acme s", "muller", "müller", "glymo", "333"]

    /// Marchi della libreria: si aspetta il codice del grado e si maschera marchio + codice insieme.
    static let marchiProva = ["Acronal", "Araldite", "Desmodur", "Epikote"]
    static let casiMarchi: [(String, String)] = [
        ("Acronal 3939 va bene", "[ACRONAL 3939] va bene"),
        ("Acronal S 400 va bene", "[ACRONAL S 400] va bene"),
        ("acronal sono qui", "[ACRONAL] sono qui"),
        ("Usa Acronal.", "Usa [ACRONAL]."),
        ("Araldite GY 250 ok", "[ARALDITE GY 250] ok"),
        ("Desmodur N 3390 25", "[DESMODUR N 3390] 25"),
        ("Epikote 828 EL al 40%", "[EPIKOTE 828 EL] al 40%"),
        ("Termoplast e Acronal 3939", "[TERMOPLAST] e [ACRONAL 3939]"),
        ("Acronal 3939\u{0}", "[ACRONAL 3939]"),
        ("de sole", "de sole"),
    ]

    /// (superati, totale, righe del rapporto per i casi sbagliati)
    static func esegui() -> (Int, Int, [String]) {
        var ok = 0
        var errori: [String] = []
        for (testo, atteso) in casi {
            let sc = Scudo(termini: termini)
            sc.maschera = { t in segnaposto[Scudo.chiave(t).trimmingCharacters(in: .whitespaces)] ?? "?" + t }
            var campo = ""
            var fuga = ""
            for c in testo {
                if c == "\u{8}" {
                    if !sc.cancella() && !campo.isEmpty { campo.removeLast() }
                } else if c == "\u{0}" {
                    campo += sc.svuota()
                } else {
                    campo += sc.scrivi(c)
                }
                let basso = campo.lowercased()
                if fuga.isEmpty, let s = spie.first(where: { basso.contains($0) && !atteso.lowercased().contains($0) }) {
                    fuga = s
                }
            }
            campo += sc.svuota()
            if campo == atteso && fuga.isEmpty {
                ok += 1
            } else {
                errori.append("Shield: \"\(testo)\" -> \"\(campo)\" (expected \"\(atteso)\")" + (fuga.isEmpty ? "" : " LEAK: \(fuga)"))
            }
        }
        // marchi: a nessun tasto il marchio o il codice deve comparire nel campo
        for (testo, atteso) in casiMarchi {
            let sc = Scudo(termini: ["Termoplast"], marchi: marchiProva)
            sc.maschera = { t in "[" + Scudo.chiave(t).trimmingCharacters(in: .whitespaces).uppercased() + "]" }
            var campo = ""
            var fuga = ""
            for c in testo {
                campo += c == "\u{0}" ? sc.svuota() : sc.scrivi(c)
                let basso = campo.lowercased()
                if fuga.isEmpty, let s = ["acronal", "araldite", "desmodur", "epikote", "3939", "termoplast"].first(where: {
                    basso.contains($0) && !basso.contains("[" + $0) && !basso.contains(" " + $0 + "]") }) {
                    fuga = s
                }
            }
            campo += sc.svuota()
            if campo == atteso && fuga.isEmpty {
                ok += 1
            } else {
                errori.append("Shield (brands): \"\(testo)\" -> \"\(campo)\" (expected \"\(atteso)\")" + (fuga.isEmpty ? "" : " LEAK: \(fuga)"))
            }
        }
        return (ok, casi.count + casiMarchi.count, errori)
    }
}
