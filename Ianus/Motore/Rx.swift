import Foundation

/// Piccolo aiuto per le espressioni regolari (NSRegularExpression lavora in posizioni UTF-16,
/// le stesse che usa l'Accessibilita' del Mac: tutto il motore ragiona in UTF-16).
final class Rx {
    let re: NSRegularExpression?

    init(_ pattern: String, _ opzioni: NSRegularExpression.Options = []) {
        do {
            re = try NSRegularExpression(pattern: pattern, options: opzioni)
        } catch {
            NSLog("Ianus: espressione regolare non valida (%@): %@", pattern, String(describing: error))
            re = nil
        }
    }

    /// Versione che deve coprire tutto il testo (come re.fullmatch di Python).
    static func intera(_ pattern: String, _ opzioni: NSRegularExpression.Options = []) -> Rx {
        return Rx("^(?:" + pattern + ")$", opzioni)
    }

    func tutte(_ s: String) -> [NSTextCheckingResult] {
        guard let re = re else { return [] }
        return re.matches(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length))
    }

    func prima(_ s: String) -> NSTextCheckingResult? {
        guard let re = re else { return nil }
        return re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length))
    }

    /// Come re.search: c'e' almeno una corrispondenza?
    func cerca(_ s: String) -> Bool {
        return prima(s) != nil
    }

    /// Come re.match: corrispondenza che parte dall'inizio del testo.
    func dallInizio(_ s: String) -> NSTextCheckingResult? {
        guard let re = re else { return nil }
        return re.firstMatch(in: s, options: [.anchored], range: NSRange(location: 0, length: (s as NSString).length))
    }

    func copre(_ s: String) -> Bool {
        return prima(s) != nil
    }

    /// Sostituzione con testo fisso (niente $1 interpretati).
    func sostituisci(_ s: String, con t: String) -> String {
        guard let re = re else { return s }
        return re.stringByReplacingMatches(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length),
                                           withTemplate: NSRegularExpression.escapedTemplate(for: t))
    }

    static func escape(_ s: String) -> String {
        return NSRegularExpression.escapedPattern(for: s)
    }
}

extension NSTextCheckingResult {
    /// Testo di un gruppo con nome ("" se il gruppo non ha partecipato).
    func gruppo(_ nome: String, in s: NSString) -> String {
        let r = range(withName: nome)
        return r.location == NSNotFound ? "" : s.substring(with: r)
    }

    func gruppo(_ i: Int, in s: NSString) -> String {
        guard i < numberOfRanges else { return "" }
        let r = range(at: i)
        return r.location == NSNotFound ? "" : s.substring(with: r)
    }

    var inizio: Int { return range.location }
    var fine: Int { return range.location + range.length }
}

extension String {
    var ns: NSString { return self as NSString }
    var lunghezza16: Int { return (self as NSString).length }

    /// Pezzo di testo tra due posizioni UTF-16.
    func pezzo(_ a: Int, _ b: Int) -> String {
        let n = (self as NSString).length
        let aa = max(0, min(a, n)), bb = max(aa, min(b, n))
        return (self as NSString).substring(with: NSRange(location: aa, length: bb - aa))
    }

    func togli(_ caratteri: String) -> String {
        return trimmingCharacters(in: CharacterSet(charactersIn: caratteri))
    }

    var spazi: String { return trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Un carattere UTF-16 e' uno spazio (come str.isspace di Python, per i casi che servono qui)?
@inline(__always) func eSpazio(_ c: unichar) -> Bool {
    switch c {
    case 9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000: return true
    case 0x2000...0x200A: return true
    default: return false
    }
}
