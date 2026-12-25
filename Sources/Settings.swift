import SwiftUI

/// The preferences of the app, kept in UserDefaults.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()

    /// Hidden files are left out by default: in a downloads folder they are
    /// almost always system files you do not want to judge.
    @Published var showHidden: Bool {
        didSet { defaults.set(showHidden, forKey: "sweep.showHidden") }
    }
    @Published var reopenLast: Bool {
        didSet { defaults.set(reopenLast, forKey: "sweep.reopenLast") }
    }
    /// Learning from your choices: only counters for extension and
    /// source, never the names of the files.
    @Published var useLearning: Bool {
        didSet { defaults.set(useLearning, forKey: "sweep.useLearning") }
    }

    private let defaults = UserDefaults.standard

    private init() {
        showHidden = defaults.bool(forKey: "sweep.showHidden")
        reopenLast = defaults.object(forKey: "sweep.reopenLast") as? Bool ?? true
        useLearning = defaults.object(forKey: "sweep.useLearning") as? Bool ?? true
    }
}
