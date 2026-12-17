import LedgeCore
import SwiftUI

/// The global-shortcut capture box. Type, press Return, it's in Reminders.
struct QuickEntryView: View {
    @Environment(\.ledgeTheme) private var theme
    let onDone: () -> Void
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var text = ""
    @ViewState private var listID: String?
    @ViewState private var added = false
    @FocusState private var focused: Bool

    private var parsed: ParsedTask { settings.parser.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(added ? Color.green : theme.accent)
                    Image(systemName: added ? "checkmark" : "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 28, height: 28)
                .animation(.spring(duration: 0.3, bounce: 0.4), value: added)
                TextField("", text: $text, prompt: Text("New task"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 22))
                    .focused($focused)
                    .focusEffectDisabled()
                    .onSubmit(add)
            }
            HStack(spacing: 10) {
                if store.access == .granted {
                    ListMenu(listID: $listID)
                } else {
                    Text("Open Ledge from the menu bar to connect Reminders first.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.overdue)
                }
                if text.isEmpty {
                    Text("Try “pay rent fri 9am”")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                } else {
                    ParsePreview(parsed: parsed)
                }
                Spacer()
                KeyHint(key: "return", label: "Add")
                KeyHint(key: "esc", label: "Close")
            }
            .padding(.leading, 42)
            .animation(.snappy(duration: 0.2), value: text.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(width: 580)
        .onAppear(perform: reset)
        .onReceive(NotificationCenter.default.publisher(for: .ledgeQuickEntryShown)) { _ in reset() }
    }

    private func reset() {
        text = ""
        added = false
        listID = settings.defaultListID
        focused = true
    }

    private func add() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, store.access == .granted else { return }
        guard store.add(settings.parser.parse(trimmed), listID: listID ?? settings.defaultListID) else { return }
        withAnimation { added = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onDone() }
    }
}

/// Small key-cap hint, e.g. [return] Add.
struct KeyHint: View {
    let key: String
    let label: String
    var body: some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.2)))
            Text(label).font(.system(size: 11))
        }
        .foregroundStyle(.secondary)
    }
}
