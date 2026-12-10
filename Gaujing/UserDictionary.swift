import Foundation

/// Learned user dictionary: remembers which candidate the user picks for
/// each code, so a chosen character rises to first for that code next time.
///
/// This is the standalone equivalent of Rime's userdb (which the Squirrel
/// version used). It is deliberately simple:
///   code -> character -> selection count
/// Persisted as JSON in Application Support (ai.muse.gaujing/userdict.json).
/// No counts are ever deleted here; clearing means deleting that file
/// (or the whole Application Support folder for the app).
///
/// Ordering rule (applied in `ordered(_:for:)`): a candidate the user has
/// picked sorts above one they have not, by pick count descending; ties
/// (including two never-picked characters) keep dictionary weight order.
/// So the dictionary order is the baseline and learning only promotes.
final class UserDictionary {
    private var counts: [String: [String: Int]] = [:]
    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first!
        let dir = base.appendingPathComponent("ai.muse.gaujing", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("userdict.json")
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: [String: Int]].self, from: data) else {
            return // No file yet, or corrupt — start empty.
        }
        counts = decoded
    }

    /// Write the current counts to disk (atomic, so a crash cannot corrupt it).
    func save() {
        guard let data = try? JSONEncoder().encode(counts) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Record that the user picked `char` for `code`.
    func recordSelection(code: String, char: String) {
        counts[code, default: [:]][char, default: 0] += 1
        save()
    }

    /// How many times the user has picked `char` for `code` (0 if never).
    func count(for code: String, char: String) -> Int {
        counts[code]?[char] ?? 0
    }

    /// Reorder `candidates` for `code`: learned picks first (by count desc),
    /// then dictionary weight order. The input order is the dictionary order,
    /// so a stable sort keeps it for equal counts.
    func ordered(_ candidates: [Candidate], for code: String) -> [Candidate] {
        candidates.sorted { a, b in
            let ca = count(for: code, char: a.char)
            let cb = count(for: code, char: b.char)
            if ca != cb { return ca > cb }
            return a.weight > b.weight
        }
    }
}
