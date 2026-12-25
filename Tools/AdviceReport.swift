import SwiftUI

/// Prints every suggestion the app would give on a real folder. It only reads.
@main struct AdviceReport {
    @MainActor static func main() async throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        let items = Reader.habits(in: try await Reader.read(folder, hidden: false) { _, _ in })
        for family in Hint.Family.allCases {
            let found = items.filter { $0.hint?.family == family }.sorted { $0.bytes > $1.bytes }
            guard !found.isEmpty else { continue }
            print("\n\(family.title)")
            for item in found { print("  \(Say.weight(item.bytes))  \(item.name)") }
        }
        let all = items.filter { $0.hint != nil }
        print("\n\(all.count) suggerimenti su \(items.count) elementi, \(Say.weight(all.reduce(0) { $0 + $1.bytes }))")
        print("\(items.filter(\.personal).count) documenti personali")
    }
}
