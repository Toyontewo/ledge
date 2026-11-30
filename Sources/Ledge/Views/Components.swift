import LedgeCore
import SwiftUI

/// The macOS 27 SDK makes `@State` a macro whose plugin only ships with Xcode.
/// Naming the property wrapper type through a typealias skips the macro, so the app
/// still builds with just the Command Line Tools.
typealias ViewState = SwiftUI.State

enum Theme {
    static let overdue = Color(red: 0.88, green: 0.56, blue: 0.10)
    static let popoverWidth: CGFloat = 368
}

/// Appearance values that follow the user's preferences. Read with `@Environment(\.ledgeTheme)`.
struct LedgeTheme: Equatable {
    var accent: Color = AccentChoice.blue.color
    /// Glass on controls (add field, timer pills, buttons). Content rows stay plain, per Apple's guidance.
    var glassControls = true
    /// How see-through the panel is; rows get more contrast when it's low.
    var panelOpacity = AppSettings.defaultOpacity
    var isGlassBackground = true

    var rowFill: Color { Color.primary.opacity(isGlassBackground && panelOpacity < 0.6 ? 0.07 : 0.045) }
    var rowHover: Color { Color.primary.opacity(isGlassBackground && panelOpacity < 0.6 ? 0.12 : 0.085) }
    var useGlass: Bool {
        if #available(macOS 26, *) { return glassControls }
        return false
    }

    @MainActor init(settings: AppSettings) {
        accent = settings.accent.color
        glassControls = settings.glassControls
        panelOpacity = settings.panelOpacity
        isGlassBackground = settings.panelStyle != .solid
    }

    init() {}
}

private struct LedgeThemeKey: EnvironmentKey {
    static let defaultValue = LedgeTheme()
}

extension EnvironmentValues {
    var ledgeTheme: LedgeTheme {
        get { self[LedgeThemeKey.self] }
        set { self[LedgeThemeKey.self] = newValue }
    }
}

extension View {
    /// Liquid Glass when enabled and available, otherwise a plain fill.
    @ViewBuilder
    func ledgeGlass<S: Shape>(_ theme: LedgeTheme, tint: Color? = nil, interactive: Bool = false,
                              in shape: S, fallback: Color) -> some View {
        if #available(macOS 26, *), theme.useGlass {
            self.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            self.background(shape.fill(tint ?? fallback))
        }
    }

    /// Glass button style when enabled, bordered otherwise.
    @ViewBuilder
    func ledgeButtonStyle(_ theme: LedgeTheme, prominent: Bool = false) -> some View {
        if #available(macOS 26, *), theme.useGlass {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String?
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            if let count {
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }
}

/// Round checkbox. Fills with the list color, then reports after a short beat
/// so the tick is visible before the row moves.
struct CheckCircle: View {
    let isOn: Bool
    let tint: Color
    let action: () -> Void
    @ViewState private var pressed = false

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.25)) { pressed.toggle() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { action() }
        } label: {
            let filled = isOn != pressed
            ZStack {
                Circle()
                    .strokeBorder(filled ? tint : Color.secondary.opacity(0.55), lineWidth: 1.5)
                    .background(Circle().fill(filled ? tint : .clear))
                if filled {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 20, height: 20)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onChange(of: isOn) { pressed = false }
        .help(isOn ? "Mark as not done" : "Mark as done")
        .accessibilityLabel(isOn ? "Completed" : "Not completed")
    }
}

/// "▶ 25:00" capsule used on rows and in the Focus page.
struct TimerPill: View {
    @Environment(\.ledgeTheme) private var theme
    let text: String
    let systemImage: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 8.5, weight: .bold))
                Text(text).font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .ledgeGlass(theme, tint: prominent ? theme.accent : nil, interactive: true,
                        in: Capsule(), fallback: Color.primary.opacity(0.09))
            .foregroundStyle(prominent ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct Chip: View {
    let systemImage: String
    let text: String
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(tint.opacity(0.13)))
        .foregroundStyle(tint)
    }
}

/// Shows what the parser understood: "Tomorrow, 3:00 PM", "Every week", "High priority".
struct ParsePreview: View {
    @Environment(\.ledgeTheme) private var theme
    let parsed: ParsedTask
    var body: some View {
        HStack(spacing: 6) {
            if let due = parsed.dueDate {
                Chip(systemImage: "calendar",
                     text: DueFormatter().describe(due, hasTime: parsed.hasTime),
                     tint: theme.accent)
            }
            if let rec = parsed.recurrence {
                Chip(systemImage: "repeat", text: rec.label, tint: theme.accent)
            }
            if parsed.isHighPriority {
                Chip(systemImage: "exclamationmark", text: "Priority", tint: Theme.overdue)
            }
        }
    }
}

/// List picker used by the add field and quick entry.
struct ListMenu: View {
    @Environment(ReminderStore.self) private var store
    @Binding var listID: String?

    var body: some View {
        let current = store.list(id: listID) ?? store.list(id: store.defaultListID)
        HStack(spacing: 4) {
        Circle().fill(current?.color.color ?? .gray).frame(width: 7, height: 7)
        Menu {
            ForEach(store.lists) { list in
                Button {
                    listID = list.id
                } label: {
                    Text(list.title)
                }
            }
        } label: {
            Text(current?.title ?? "List").font(.system(size: 11)).lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        }
        .help("Reminders list")
    }
}
