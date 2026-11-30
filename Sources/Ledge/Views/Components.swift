import LedgeCore
import SwiftUI

/// The macOS 27 SDK makes `@State` a macro whose plugin only ships with Xcode.
/// Naming the property wrapper type through a typealias skips the macro, so the app
/// still builds with just the Command Line Tools.
typealias ViewState = SwiftUI.State

enum Theme {
    static let accent = Color(red: 0.18, green: 0.48, blue: 0.92)
    static let overdue = Color(red: 0.88, green: 0.56, blue: 0.10)
    static let rowFill = Color.primary.opacity(0.045)
    static let rowHover = Color.primary.opacity(0.085)
    static let popoverWidth: CGFloat = 368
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
            .background(Capsule().fill(prominent ? Theme.accent : Color.primary.opacity(0.09)))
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
    let parsed: ParsedTask
    var body: some View {
        HStack(spacing: 6) {
            if let due = parsed.dueDate {
                Chip(systemImage: "calendar",
                     text: DueFormatter().describe(due, hasTime: parsed.hasTime),
                     tint: Theme.accent)
            }
            if let rec = parsed.recurrence {
                Chip(systemImage: "repeat", text: rec.label, tint: Theme.accent)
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
