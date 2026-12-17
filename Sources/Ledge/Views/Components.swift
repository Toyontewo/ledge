import LedgeCore
import SwiftUI

/// The macOS 27 SDK makes `@State` a macro whose plugin only ships with Xcode.
/// Naming the property wrapper type through a typealias skips the macro, so the app
/// still builds with just the Command Line Tools.
typealias ViewState = SwiftUI.State

/// Layout constants. Shape rule: containers use `Theme.groupRadius` (14), anything you can
/// press or type into is a capsule or circle, and hover highlights inside a group use 10.
enum Theme {
    static let overdue = Color(red: 0.90, green: 0.55, blue: 0.08)
    static let popoverWidth: CGFloat = 372
    static let groupRadius: CGFloat = 14
    static let hoverRadius: CGFloat = 10
    static let gutter: CGFloat = 14
}

/// Appearance values that follow the user's preferences. Read with `@Environment(\.ledgeTheme)`.
struct LedgeTheme: Equatable {
    var accent: Color = AccentChoice.blue.color
    /// Glass on controls (add field, tabs, pills, buttons). Content rows stay plain, per Apple's guidance.
    var glassControls = true
    /// How see-through the panel is; groups get more contrast when it's low.
    var panelOpacity = AppSettings.defaultOpacity
    var isGlassBackground = true

    private var seeThrough: Bool { isGlassBackground && panelOpacity < 0.6 }
    /// Fill behind a group of rows.
    var groupFill: Color { Color.primary.opacity(seeThrough ? 0.065 : 0.045) }
    var rowFill: Color { groupFill }
    var rowHover: Color { Color.primary.opacity(seeThrough ? 0.07 : 0.055) }
    var separator: Color { Color.primary.opacity(0.08) }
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

    /// A rounded group container (the only "card" shape in the app).
    func ledgeGroup(_ theme: LedgeTheme) -> some View {
        background(RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous).fill(theme.groupFill))
    }
}

/// Plain sentence-case section title. No uppercase tracking: the list itself carries the structure.
struct SectionHeader: View {
    let title: String
    var trailing: String?
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.8))
            if let count {
                Text("\(count)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .padding(.bottom, 5)
    }
}

/// Rows stacked in one rounded group with inset hairlines, like a Reminders list.
struct TaskGroup: View {
    @Environment(\.ledgeTheme) private var theme
    let items: [TaskItem]
    var now: Date = Date()
    var showDay: (TaskItem) -> Bool = { _ in true }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TaskRow(item: item, now: now, showDay: showDay(item))
                if index < items.count - 1 {
                    Rectangle().fill(theme.separator).frame(height: 1).padding(.leading, 43).padding(.trailing, 12)
                }
            }
        }
        .padding(4)
        .ledgeGroup(theme)
    }
}

/// Round checkbox in the list colour. Fills and draws a tick, then reports after a short
/// beat so the completion is seen before the row moves.
struct CheckCircle: View {
    let isOn: Bool
    let tint: Color
    var size: CGFloat = 19
    let action: () -> Void
    @ViewState private var pressed = false
    @ViewState private var hovering = false

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.3, bounce: 0.35)) { pressed.toggle() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { action() }
        } label: {
            let filled = isOn != pressed
            ZStack {
                Circle()
                    .strokeBorder(filled ? tint : tint.opacity(hovering ? 0.9 : 0.55), lineWidth: 1.6)
                    .background(Circle().fill(filled ? tint : tint.opacity(hovering ? 0.12 : 0)))
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(.white)
                    .scaleEffect(filled ? 1 : 0.3)
                    .opacity(filled ? 1 : 0)
            }
            .frame(width: size, height: size)
            .scaleEffect(pressed ? 1.08 : 1)
            .contentShape(Circle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onChange(of: isOn) { pressed = false }
        .help(isOn ? "Mark as not done" : "Mark as done")
        .accessibilityLabel(isOn ? "Completed" : "Not completed")
    }
}

/// "▶ 25:00" capsule used on rows and in the Now card.
struct TimerPill: View {
    @Environment(\.ledgeTheme) private var theme
    let text: String
    let systemImage: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).font(.system(size: 8.5, weight: .bold))
                Text(text).font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .ledgeGlass(theme, tint: prominent ? theme.accent : nil, interactive: true,
                        in: Capsule(), fallback: Color.primary.opacity(0.08))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Round icon button (glass when enabled).
struct CircleButton: View {
    @Environment(\.ledgeTheme) private var theme
    let systemImage: String
    var size: CGFloat = 28
    var prominent = false
    var help: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(prominent ? Color.white : Color.primary.opacity(0.8))
                .frame(width: size, height: size)
                .ledgeGlass(theme, tint: prominent ? theme.accent : nil, interactive: true,
                            in: Circle(), fallback: prominent ? theme.accent : Color.primary.opacity(0.07))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Capsule text button with optional icon.
struct CapsuleButton: View {
    @Environment(\.ledgeTheme) private var theme
    let title: String
    var systemImage: String?
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 10, weight: .bold)) }
                Text(title).font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
            }
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .ledgeGlass(theme, tint: prominent ? theme.accent : nil, interactive: true,
                        in: Capsule(), fallback: prominent ? theme.accent : Color.primary.opacity(0.08))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Shared timing so page changes and the panel's resize move as one.
enum Motion {
    static let pageDuration = 0.3
    /// Fast start, long soft landing (ease-out quint-ish). The panel resize uses the same curve.
    static let controlPoints: (Float, Float, Float, Float) = (0.22, 1, 0.36, 1)
    static let page = Animation.timingCurve(0.22, 1, 0.36, 1, duration: pageDuration)

    /// Outgoing view clears quickly; the new one fades in just behind it, so the two never
    /// sit on top of each other at half opacity.
    static var crossfade: AnyTransition { .asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.06)),
        removal: .opacity.animation(.easeOut(duration: 0.1))
    ) }

    /// Editor sliding in from the side by a short distance, not the whole panel width.
    static var push: AnyTransition { .asymmetric(
        insertion: .offset(x: 28).combined(with: .opacity),
        removal: .offset(x: 28).combined(with: .opacity).animation(.easeOut(duration: 0.14))
    ) }
}

/// Segmented control with a sliding selection, icons plus labels.
struct LedgeTabBar: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Binding var selection: PopoverRouter.Tab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PopoverRouter.Tab.allCases) { tab in
                let selected = tab == selection
                Button {
                    selection = tab   // animated by PopoverView with Motion.page
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.system(size: 11, weight: .semibold))
                        Text(tab.rawValue).font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background {
                        if selected {
                            Capsule()
                                .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.92))
                                .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.08), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selection", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(tab.shortcut, modifiers: .command)
            }
        }
        .padding(3)
        .ledgeGlass(theme, in: Capsule(), fallback: Color.primary.opacity(0.06))
    }
}

/// Small done/total ring for the header.
struct ProgressRing: View {
    @Environment(\.ledgeTheme) private var theme
    let done: Int
    let total: Int
    var size: CGFloat = 36

    private var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.09), lineWidth: 4)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.6), value: fraction)
            if total > 0 && done == total {
                Image(systemName: "checkmark").font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(theme.accent)
            } else {
                Text("\(done)/\(total)")
                    .font(.system(size: size * 0.27, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .help("\(done) of \(total) done today")
        .accessibilityLabel("\(done) of \(total) tasks done today")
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
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(tint.opacity(0.13)))
        .foregroundStyle(tint)
    }
}

/// Shows what the parser understood: "Tomorrow, 3:00 PM", "Every week", "Priority".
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
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// List picker used by the add field and quick entry.
struct ListMenu: View {
    @Environment(ReminderStore.self) private var store
    @Binding var listID: String?

    var body: some View {
        let current = store.list(id: listID) ?? store.list(id: store.defaultListID)
        HStack(spacing: 5) {
            Circle().fill(current?.color.color ?? .gray).frame(width: 7, height: 7)
            Menu {
                ForEach(store.lists) { list in
                    Button(list.title) { listID = list.id }
                }
            } label: {
                Text(current?.title ?? "List").font(.system(size: 11.5, weight: .medium)).lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.secondary)
        }
        .help("Reminders list")
    }
}
