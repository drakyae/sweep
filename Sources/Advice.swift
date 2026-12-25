import Foundation

/// Something learned from your choices. **It always carries its reason.**
struct Advice {
    enum Leaning { case discard, keep }

    let leaning: Leaning
    let text: String
}

enum Advisor {
    /// Words in a file name that mean it should not be binned by mistake.
    private static let sensitiveWords = [
        "carta d'identità", "carta identita", "carta_identita", "identità", "passaporto",
        "codice fiscale", "codice_fiscale", "residenza", "contratto", "iban",
        "busta paga", "certificato", "isee", "cud", "visura", "tessera sanitaria",
        "autocertificazione", "patente", "dichiarazione", "delega", "atto notarile",
    ]

    /// A personal document is never suggested, and it is pointed out when you select it.
    static func isPersonal(_ entry: FileEntry) -> Bool {
        let name = entry.name.lowercased()
        return sensitiveWords.contains { name.contains($0) }
    }
}
