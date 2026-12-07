import AppKit
import Combine
import CoreGraphics
import Foundation

/// Impostazioni (stesso file impostazioni.json della versione Python; le chiavi sconosciute si conservano).
/// Un solo posto per le impostazioni: chi le mostra (menu, finestra) si aggiorna da solo quando cambiano.
final class Impostazioni: ObservableObject {
    static let categorieTutte = TestiIanus.categorie.map { $0.0 } + ["NOME"]
    /// Categorie aggiunte dopo: si accendono anche per chi aveva gia' scelto le sue.
    static let categorieNuove = ["FINANZA", "IDENTITA", "SALUTE", "INDIRIZZO", "CREDENZIALI"]
    static let appAI = ["com.anthropic.claudefordesktop", "com.openai.chat", "com.microsoft.copilot", "com.google.Gemini",
                        "ai.perplexity.mac", "com.mistral.lechat", "com.openai.codex"]
    static let sitiAI = ["claude.ai", "chatgpt.com", "chat.openai.com", "gemini.google.com", "copilot.microsoft.com",
                         "perplexity.ai", "chat.mistral.ai", "chat.deepseek.com", "poe.com", "grok.com", "aistudio.google.com"]

    private var dati: [String: Any] = [:]

    init() {
        ricarica()
        if var c = dati["categorie"] as? [String], dati["categorie_v2"] == nil {
            for n in Impostazioni.categorieNuove where !c.contains(n) { c.append(n) }
            dati["categorie"] = c
            dati["categorie_v2"] = true
            dati["categorie_v3"] = true
            salva()
        }
        // indirizzi e password (come sull'iPhone): si accendono una volta anche per chi aveva gia' scelto
        if var c = dati["categorie"] as? [String], dati["categorie_v3"] == nil {
            for n in ["INDIRIZZO", "CREDENZIALI"] where !c.contains(n) { c.append(n) }
            dati["categorie"] = c
            dati["categorie_v3"] = true
            salva()
        }
    }

    func ricarica() {
        objectWillChange.send()
        if let d = try? Data(contentsOf: Cartelle.fileImpostazioni),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            dati = o
        } else {
            dati = [:]
        }
    }

    func salva() {
        try? FileManager.default.createDirectory(at: Cartelle.dati, withIntermediateDirectories: true)
        // solo valori salvabili: un valore strano non deve impedire di salvare tutto il resto
        let validi = dati.filter { JSONSerialization.isValidJSONObject(["v": $0.value]) }
        do {
            let d = try JSONSerialization.data(withJSONObject: validi, options: [.prettyPrinted, .sortedKeys])
            try d.write(to: Cartelle.fileImpostazioni, options: .atomic)
        } catch {
            NSLog("Ianus: impostazioni non salvate: %@", String(describing: error))
        }
    }

    private func bool(_ k: String, _ def: Bool) -> Bool { return dati[k] as? Bool ?? def }
    private func int(_ k: String, _ def: Int) -> Int { return (dati[k] as? NSNumber)?.intValue ?? def }
    private func stringa(_ k: String, _ def: String) -> String { return dati[k] as? String ?? def }
    private func elenco(_ k: String, _ def: [String]) -> [String] { return dati[k] as? [String] ?? def }
    private func metti(_ k: String, _ v: Any?) {
        objectWillChange.send()
        dati[k] = v ?? NSNull()
        salva()
    }

    var livello: Int { get { return min(3, max(1, int("livello", 2))) } set { metti("livello", newValue) } }
    var categorie: [String] {
        get {
            var c = elenco("categorie", Impostazioni.categorieTutte.filter { $0 != "NOME" })
            // versioni precedenti: "clienti" e "fornitori" ora sono un'unica voce "aziende"
            if c.contains("CLIENTE") || c.contains("FORNITORE") {
                c = c.filter { $0 != "CLIENTE" && $0 != "FORNITORE" }
                if !c.contains("AZIENDA") { c.append("AZIENDA") }
            }
            return c
        }
        set { metti("categorie", newValue) }
    }
    var fasce: Bool { get { return bool("fasce", true) } set { metti("fasce", newValue) } }
    var dettaglio: String { get { return stringa("dettaglio", "preciso") } set { metti("dettaglio", newValue) } }
    /// Come si scrivono i segnaposto: "quadre" [COMPANY_1], "caporali" «COMPANY_1», "nudo" COMPANY_1.
    var stileSegnaposto: String { get { return stringa("stile_segnaposto", "quadre") } set { metti("stile_segnaposto", newValue) } }
    var codiciInterni: [String] { get { return elenco("codici_interni", []) } set { metti("codici_interni", newValue) } }
    var segnalaNomi: Bool { get { return bool("segnala_nomi", true) } set { metti("segnala_nomi", newValue) } }
    /// Riconoscimento automatico (chimica, aziende note, IBAN, telefoni...). Di serie SPENTO, come sull'iPhone:
    /// Ianus protegge solo cio' che l'utente mette nel suo dizionario.
    var automatico: Bool { get { return bool("rilevamento_automatico", false) } set { metti("rilevamento_automatico", newValue) } }
    /// Aspetto della finestra: "chiaro" (di serie), "scuro" o "sistema" (come il Mac).
    var aspetto: String { get { return stringa("aspetto", "chiaro") } set { metti("aspetto", newValue); Impostazioni.applicaAspetto(newValue) } }
    static func applicaAspetto(_ a: String) {
        switch a {
        case "scuro": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "sistema": NSApp.appearance = nil
        default: NSApp.appearance = NSAppearance(named: .aqua)
        }
    }
    var guardia: Bool { get { return bool("guardia", true) } set { metti("guardia", newValue) } }
    var attivoAllAvvio: Bool { get { return bool("attivo_all_avvio", true) } set { metti("attivo_all_avvio", newValue) } }
    var evidenzia: Bool { get { return bool("evidenzia", true) } set { metti("evidenzia", newValue) } }
    var mascotte: Bool { get { return bool("mascotte", true) } set { metti("mascotte", newValue) } }
    var appProtette: [String] { get { return elenco("app_protette", []) } set { metti("app_protette", newValue) } }
    var sitiProtetti: [String] { get { return elenco("siti_protetti", Impostazioni.sitiAI) } set { metti("siti_protetti", newValue) } }
    var sogliaFuzzy: Double { return Double(int("soglia_fuzzy", 88)) }
    var dizionariPubblici: Bool { get { return bool("dizionari_pubblici", true) } set { metti("dizionari_pubblici", newValue) } }
    /// Giorni dopo i quali un segnaposto non usato si cancella (0 = mai).
    var scadenzaGiorni: Int {
        get { return int("scadenza_giorni", 30) }
        set { metti("scadenza_giorni", newValue); ArchivioSegnaposto.scadenzaGiorni = newValue }
    }
    /// Modalita' rigorosa nelle app di AI: sostituisce a fine parola e copre anche i nomi da verificare.
    var rigorosa: Bool { get { return bool("rigorosa", true) } set { metti("rigorosa", newValue) } }

    /// Per ogni app: "protetta" (evidenzia, sostituisce, guardia), "evidenzia" (solo colori) o "ignora".
    var modiApp: [String: String] {
        get { return dati["modi_app"] as? [String: String] ?? [:] }
        set { metti("modi_app", newValue) }
    }

    /// App che Ianus non legge MAI, qualunque cosa dicano le impostazioni:
    /// gestori di password, banche e pagamenti, portachiavi, dialoghi di sistema per le password.
    static let vietateEsatte: Set<String> = [
        "com.apple.keychainaccess", "com.apple.Passwords", "com.apple.SecurityAgent", "com.apple.loginwindow",
        "com.apple.systempreferences", "com.apple.Wallet", "com.apple.Health", "com.apple.ScreenSharing",
        "com.agilebits.onepassword7", "com.1password.1password", "com.bitwarden.desktop", "com.lastpass.LastPass",
        "com.dashlane.dashlanephonefinal", "org.keepassxc.keepassxc", "com.apple.coreservices.uiagent",
    ]
    static let paroleVietate = ["bank", "banca", "banco", "intesa", "unicredit", "fineco", "mediolanum", "bper", "credem",
                                "postepay", "bancoposta", "revolut", "n26", "paypal", "satispay", "wise", "hype", "widiba",
                                "isybank", "trading", "broker", "crypto", "wallet", "password", "passkey", "keychain",
                                "authenticator", "1password", "bitwarden", "lastpass", "dashlane", "keepass", "vault"]

    static func vietata(_ bundle: String) -> Bool {
        if vietateEsatte.contains(bundle) { return true }
        let b = bundle.lowercased()
        return paroleVietate.contains { b.contains($0) }
    }

    /// App che non hai scelto: "ignora" (consigliato: Ianus non le guarda) oppure "protetta" (acceso).
    var modoPredefinito: String { get { return stringa("modo_predefinito", "ignora") } set { metti("modo_predefinito", newValue) } }

    /// Ogni app e' solo accesa ("protetta") o spenta ("ignora"): cosa fa Ianus lo decide il livello.
    /// (Il vecchio "evidenzia" conta come acceso.)
    func modo(per bundle: String) -> String {
        if Impostazioni.vietata(bundle) { return "vietata" }
        if let m = modiApp[bundle] { return m == "ignora" ? "ignora" : "protetta" }
        if appProtette.contains(bundle) { return "protetta" }
        return modoPredefinito == "ignora" ? "ignora" : "protetta"
    }

    /// Parole che non vuoi mai mascherare (anche se sono nel database integrato).
    var paroleConsentite: [String] { get { return elenco("parole_consentite", []) } set { metti("parole_consentite", newValue) } }

    /// Siti in cui Ianus puo' leggere anche se non sono di AI (tutti gli altri, comprese le banche, ignorati).
    var sitiConsentiti: [String] { get { return elenco("siti_consentiti", []) } set { metti("siti_consentiti", newValue) } }

    /// Tabella dei segnaposto solo in memoria: niente su disco, si cancella quando chiudi Ianus.
    var tabellaSoloInMemoria: Bool { get { return bool("tabella_solo_memoria", false) } set { metti("tabella_solo_memoria", newValue) } }

    /// Salvare dizionari e tabella su questo Mac (cifrati, chiave nel Portachiavi). Spento di serie: nessuna richiesta all'avvio.
    var salvaCifrato: Bool { get { return bool("salva_cifrato", false) } set { metti("salva_cifrato", newValue) } }

    /// Una volta sola (dopo questo aggiornamento): tutte le app spente, poi accendi tu quelle che vuoi.
    /// Una volta sola: il dizionario resta salvato (cifrato) di serie, la tabella dei segnaposto solo in memoria.
    /// Torna true se il salvataggio va acceso adesso.
    func salvaDizionarioDiSerieUnaVolta() -> Bool {
        if bool("dizionario_salvato_v1", false) { return false }
        metti("dizionario_salvato_v1", true)
        if salvaCifrato { return false }
        tabellaSoloInMemoria = true
        return true
    }

    func spegniTutteLeAppUnaVolta() {
        if bool("app_tutte_spente_v1", false) { return }
        var d = modiApp
        for k in d.keys { d[k] = "ignora" }
        modiApp = d
        appProtette = []
        modoPredefinito = "ignora"
        metti("app_tutte_spente_v1", true)
    }

    func impostaModo(_ m: String, per bundle: String) {
        var d = modiApp
        d[bundle] = m
        modiApp = d
        var p = appProtette
        p.removeAll { $0 == bundle }
        if m == "protetta" { p.append(bundle) }
        appProtette = p
    }

    /// Livelli 2 e 3: nelle app di AI sostituisce da solo i dati sensibili quando smetti di scrivere.
    var sostituisciAuto: Bool { get { return bool("sostituisci_auto", true) } set { metti("sostituisci_auto", newValue) } }
    /// Scudo tasti (livelli 2 e 3, nelle chat AI): le parole del tuo dizionario arrivano alla pagina gia' mascherate,
    /// mai lettera per lettera. Acceso di serie.
    var scudoTasti: Bool { get { return bool("scudo_tasti", true) } set { metti("scudo_tasti", newValue) } }
    var appleIntelligence: Bool { get { return bool("apple_intelligence", true) } set { metti("apple_intelligence", newValue) } }

    var posizioneMascotte: CGPoint? {
        get {
            guard let a = dati["mascotte_posizione"] as? [NSNumber], a.count == 2 else { return nil }
            return CGPoint(x: a[0].doubleValue, y: a[1].doubleValue)
        }
        set { metti("mascotte_posizione", newValue.map { [Int($0.x), Int($0.y)] }) }
    }

    /// Categorie attive (le vecchie "clienti"/"fornitori" valgono come aziende).
    var attive: Set<String> {
        var a = Set(categorie)
        if a.contains("CLIENTE") || a.contains("FORNITORE") { a.insert("AZIENDA") }
        return a
    }
}

/// Finestre di IANUS nelle registrazioni dello schermo, negli screenshot e nella condivisione (Zoom, Teams...).
/// Di serie escluse. Per un video dimostrativo si possono mostrare: la scelta vale solo finche' IANUS e' aperto.
enum Riservatezza {
    static private(set) var visibileNeiVideo = false
    static var condivisione: NSWindow.SharingType { return visibileNeiVideo ? .readOnly : .none }

    static func mostraNeiVideo(_ si: Bool) {
        visibileNeiVideo = si
        for w in NSApp.windows { w.sharingType = condivisione }
    }
}
