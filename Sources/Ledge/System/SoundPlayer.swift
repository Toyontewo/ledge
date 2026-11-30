import AppKit

/// Which moment a sound belongs to.
enum SoundEvent: String, CaseIterable, Identifiable {
    case complete, focusEnd, breakEnd
    var id: String { rawValue }
    var label: String {
        switch self {
        case .complete: "Task completed"
        case .focusEnd: "Focus session ends"
        case .breakEnd: "Break ends"
        }
    }
    var defaultSound: String {
        switch self {
        case .complete: "Pop"
        case .focusEnd: "Glass"
        case .breakEnd: "Hero"
        }
    }
}

@MainActor
enum SoundPlayer {
    static let none = "None"

    /// System alert sounds found on this Mac (Basso, Blow, Bottle, Funk, Glass, ...).
    static let available: [String] = {
        let dirs = ["/System/Library/Sounds", NSHomeDirectory() + "/Library/Sounds"]
        let names = dirs.flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
                .filter { file in [".aiff", ".aif", ".wav", ".caf", ".m4a", ".mp3"].contains { file.lowercased().hasSuffix($0) } }
                .map { ($0 as NSString).deletingPathExtension }
        }
        return Array(Set(names)).sorted()
    }()

    private static var current: NSSound?

    static func play(_ name: String, volume: Double) {
        guard name != none, let sound = NSSound(named: name)?.copy() as? NSSound else { return }
        current?.stop()
        sound.volume = Float(max(0, min(1, volume)))
        sound.play()
        current = sound
    }

    static func play(_ event: SoundEvent, settings: AppSettings) {
        guard settings.playSounds else { return }
        play(settings.sound(for: event), volume: settings.soundVolume)
    }
}
