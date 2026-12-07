import AppIntents
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// L'AI di Apple (quella su cui si appoggia Siri), che gira SUL Mac: il testo non esce mai.
/// Serve a scovare nomi di clienti, fornitori, persone e prodotti che le regole non conoscono.
/// Richiede macOS 26 (Tahoe), un Mac con Apple Intelligence e Xcode 26 per compilare.
enum AppleIntelligence {
    static var stato: String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "available (runs on this Mac, your text never leaves it)"
            case .unavailable(let motivo):
                switch motivo {
                case .deviceNotEligible: return "this Mac does not support Apple Intelligence"
                case .appleIntelligenceNotEnabled:
                    return "turned off: enable it in System Settings → Apple Intelligence & Siri"
                case .modelNotReady: return "the model is still downloading, try again later"
                @unknown default: return "not available"
                }
            }
        }
        return "requires macOS 26 (Tahoe)"
        #else
        return "requires Xcode 26 to build this feature"
        #endif
    }

    static var disponibile: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Nomi propri sensibili trovati dall'AI di Apple (copiati esattamente come nel testo).
    static func trovaNomi(_ testo: String, giaNoti: [String]) async -> [String] {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard disponibile, !testo.spazi.isEmpty else { return [] }
            do {
                let sessione = LanguageModelSession(instructions: """
                    You are the confidentiality checker of a chemical lab that develops coatings and polymers.
                    In the user's text, find the proper names that reveal business secrets: customer companies, \
                    suppliers, people, trade names of chemical products, internal project names.
                    The text may be in English, Italian or another language.
                    Do not list common words, generic chemical substances (such as epoxy resin), \
                    units of measure, cities or countries.
                    Answer ONLY with the list, one name per line, copied exactly as it appears in the text.
                    If you find nothing, answer only: NONE
                    """)
                let risposta = try await sessione.respond(to: "Text to check:\n\n" + testo)
                return pulisci(risposta.content, testo: testo, giaNoti: giaNoti)
            } catch {
                NSLog("Ianus: Apple Intelligence: %@", String(describing: error))
                return []
            }
        }
        #endif
        return []
    }

    static func pulisci(_ risposta: String, testo: String, giaNoti: [String]) -> [String] {
        let noti = Set(giaNoti.map { $0.lowercased() })
        var visti = Set<String>()
        var out: [String] = []
        for riga in risposta.split(separator: "\n") {
            var n = String(riga).spazi
            while let c = n.first, "-•*0123456789.) ".contains(c) { n.removeFirst() }
            n = n.togli("\"'“”«» ")
            if n.count < 3 || n.uppercased() == "NONE" || noti.contains(n.lowercased()) || visti.contains(n.lowercased()) { continue }
            if testo.range(of: n) == nil { continue }  // solo cio' che c'e' davvero nel testo
            visti.insert(n.lowercased())
            out.append(n)
        }
        return out
    }
}

// MARK: - Comandi per Siri e Comandi Rapidi

private func aspettaMotore() async -> Bool {
    for _ in 0..<75 {
        if await MainActor.run(body: { Servizio.condiviso.motore != nil }) { return true }
        try? await Task.sleep(nanoseconds: 200_000_000)
    }
    return false
}

struct MascheraAppuntiIntent: AppIntent {
    static var title: LocalizedStringResource = "Mask the clipboard"
    static var description = IntentDescription("Replaces the sensitive data in the copied text with IANUS placeholders.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard await aspettaMotore() else { return .result(dialog: "IANUS is still starting, try again in a moment.") }
        let s = Servizio.condiviso
        guard let testo = Appunti.testo, !testo.isEmpty else { return .result(dialog: "There is no text on the clipboard.") }
        let n = s.trovati(testo).count
        if n == 0 { return .result(dialog: "No sensitive data on the clipboard.") }
        Appunti.scrivi(s.maschera(testo))
        let messaggio = "Done: \(n) sensitive items masked. You can now paste the text into the AI."
        return .result(dialog: "\(messaggio)")
    }
}

struct IanusScorciatoie: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: MascheraAppuntiIntent(),
                    phrases: ["Mask the clipboard with \(.applicationName)", "\(.applicationName) mask the clipboard",
                              "Protect the clipboard with \(.applicationName)"],
                    shortTitle: "Mask the clipboard", systemImageName: "shield.lefthalf.filled")
    }
}
