import Foundation

/// Il motore condiviso da tutta l'app (finestra, barra dei menu, guardia, Siri).
/// I dizionari sono grandi: si caricano in sottofondo all'avvio.
final class Servizio: ObservableObject {
    static let condiviso = Servizio()

    let imp = Impostazioni()
    @Published private(set) var motore: Controllore?
    /// Scudo tasti: i termini del tuo dizionario non arrivano alla chat nemmeno mentre li scrivi.
    private(set) var scudo: Scudo?
    @Published private(set) var pronto = false
    /// Quante voci ha il database integrato (per mostrarlo nella scheda dizionari).
    @Published private(set) var numeri = NumeriDatabase()
    private var paroleComuni: Set<String>?
    private var firma = ""
    private var inCorso = false     // un solo caricamento alla volta
    private var daRifare = false

    private init() {
        imp.spegniTutteLeAppUnaVolta()
        let accendi = imp.salvaDizionarioDiSerieUnaVolta()
        Cassaforte.attiva = imp.salvaCifrato
        Cartelle.prepara()
        ArchivioSegnaposto.scadenzaGiorni = imp.scadenzaGiorni
        ArchivioSegnaposto.soloMemoria = imp.tabellaSoloInMemoria
        if imp.tabellaSoloInMemoria { Cassaforte.distruggi(Cartelle.fileSegnaposto) }
        // le tue parole restano salvate (cifrate); i messaggi non si salvano mai
        if accendi && Salvataggio.attiva() { imp.salvaCifrato = true }
        ricarica()
    }

    /// Ricostruisce il motore dalle impostazioni e dai dizionari (in sottofondo, uno alla volta).
    func ricarica() {
        if inCorso { daRifare = true; return }
        inCorso = true
        let auto = imp.automatico
        DatiPersonali.quotidiano = auto   // come sull'iPhone: indirizzi, password, targhe, date di nascita
        let pubblici = imp.dizionariPubblici && auto, soglia = imp.sogliaFuzzy, codici = imp.codiciInterni
        let segnala = imp.segnalaNomi && auto, fasce = imp.fasce, dettaglio = imp.dettaglio, stile = imp.stileSegnaposto
        let consentite = Set(imp.paroleConsentite.map { Testo.normalizza($0) })
        let paroleGia = paroleComuni
        let personali = Dizionari.vociPersonali()   // letti qui, sul filo principale: niente conflitti
        firma = firmaMotore()
        DispatchQueue.global(qos: .userInitiated).async {
            let parole = paroleGia ?? Dizionari.paroleComuni()
            let vociPubbliche = Dizionari.voci(pubblici: pubblici)
            let elencoMarchi = pubblici ? Dizionari.marchi() : []
            let elencoProdotti = pubblici ? Dizionari.tabella("prodotti", chiave: "nome") : [:]
            var n = NumeriDatabase()
            n.sostanze = Set(vociPubbliche.filter { $0.pubblico && $0.categoria == "MATERIA_PRIMA" }.map { $0.nome.lowercased() }).count
            n.aziende = Set(vociPubbliche.filter { $0.pubblico && $0.categoria != "MATERIA_PRIMA" }.map { $0.nome.lowercased() }).count
            n.marchi = elencoMarchi.count
            n.prodotti = elencoProdotti.count
            let numeri = n
            let m = Controllore(voci: personali + vociPubbliche, soglia: soglia,
                                marchi: elencoMarchi,
                                prodotti: elencoProdotti,
                                sigle: Dizionari.tabella("sigle", chiave: "sigla"),
                                codici: codici, paroleComuni: segnala ? parole : [])
            m.fasce = fasce
            m.dettaglio = dettaglio
            m.stile = stile
            m.consentite = consentite
            m.soloDizionario = !auto
            // anche i marchi della libreria (se attiva): "Acronal 3939" esce intero, con la descrizione del grado
            let sc = Scudo(termini: m.terminiPersonali, marchi: m.nomiMarchi)
            DispatchQueue.main.async {
                self.paroleComuni = parole
                sc.maschera = { [weak self] t in self?.maschera(t) ?? t }
                self.scudo = sc
                self.motore = m
                self.numeri = numeri
                self.pronto = true
                self.inCorso = false
                if self.daRifare {
                    self.daRifare = false
                    self.ricarica()
                }
            }
        }
    }

    /// Se hai cambiato i tuoi dizionari o le impostazioni da fuori, ricarica.
    /// Ricarica il motore solo se e' cambiato qualcosa che lo riguarda (non per ogni impostazione).
    func ricaricaSeCambiato() {
        if firmaMotore() != firma { ricarica() }
    }

    private func firmaMotore() -> String {
        var parti = [String(imp.automatico), String(imp.dizionariPubblici), String(imp.sogliaFuzzy), imp.codiciInterni.joined(separator: "\u{1}"),
                     String(imp.segnalaNomi), String(imp.fasce), imp.dettaglio, imp.paroleConsentite.joined(separator: "\u{1}")]
        parti.append(String(ArchivioDizionari.versione))
        return parti.joined(separator: "|")
    }

    // MARK: - Operazioni usate da tutta l'app

    func trovati(_ testo: String) -> [Trovato] {
        return motore?.daMascherare(testo, attive: imp.attive) ?? []
    }

    func sospetti(_ testo: String) -> [Trovato] {
        guard let m = motore, !imp.attive.contains("NOME") else { return [] }
        return m.sospetti(testo)
    }

    /// Testo mascherato al livello scelto (minimo 2: chi maschera vuole sostituire).
    func maschera(_ testo: String, livello: Int? = nil, conNomi: Bool = false) -> String {
        guard let m = motore else { return testo }
        var stato = ArchivioSegnaposto.carica()
        let attive = conNomi ? imp.attive.union(["NOME"]) : imp.attive
        let out = m.maschera(testo, attive: attive, stato: &stato, livello: max(2, livello ?? imp.livello))
        ArchivioSegnaposto.salva(stato)
        return out
    }

    /// Anteprima: dato -> segnaposto, senza salvare.
    func anteprima(_ testo: String) -> [String: String] {
        guard let m = motore, imp.livello > 1 else { return [:] }
        var stato = ArchivioSegnaposto.carica()
        var d: [String: String] = [:]
        for (t, s) in m.sostituzioni(testo, attive: imp.attive, stato: &stato, livello: imp.livello) { d[t.testo] = s }
        return d
    }

    func rimetti(_ testo: String) -> (String, [String]) {
        return Controllore.rimetti(testo, mappa: ArchivioSegnaposto.carica().mappa)
    }

    /// Aggiunge una voce al tuo dizionario (cifrato) o ai codici interni.
    func impara(_ voce: String, categoria: String) {
        let v = voce.spazi
        if v.isEmpty { return }
        if categoria == "CODICE" {
            var c = imp.codiciInterni
            if !c.contains(v) { c.append(v) }
            imp.codiciInterni = c
        } else {
            var d = ArchivioDizionari.carica()
            let nuova = VocePersonale(nome: v)
            switch categoria {
            case "MATERIA_PRIMA": if !d.materiePrime.contains(where: { $0.nome == v }) { d.materiePrime.append(nuova) }
            default: if !d.clienti.contains(where: { $0.nome == v }) { d.clienti.append(nuova) }
            }
            ArchivioDizionari.salva(d)
        }
        ricarica()
    }
}

struct NumeriDatabase {
    var sostanze = 0
    var aziende = 0
    var marchi = 0
    var prodotti = 0
}
