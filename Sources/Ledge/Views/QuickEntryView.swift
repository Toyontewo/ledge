import LedgeCore
import SwiftUI

/// The global-shortcut capture box. Type, press Return, it's in Reminders.
struct QuickEntryView: View {
    let onDone: () -> Void
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var text = ""
    @ViewState private var listID: String?
    @ViewState private var added = false
    @FocusState private var focused: Bool

    private var parsed: ParsedTask { TaskParser().parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(added ? .green : Theme.accent)
                    .contentTransition(.symbolEffect(.replace))
                TextField("", text: $text, prompt: Text("New task, e.g. call mom tomorrow 3pm"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($focused)
                    .onSubmit(add)
            }
            HStack(spacing: 8) {
                if store.access == .granted {
                    ListMenu(listID: $listID)
                } else {
                    Text("Open Ledge from the menu bar to connect Reminders first.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.overdue)
                }
                ParsePreview(parsed: parsed).opacity(text.isEmpty ? 0 : 1)
                Spacer()
                Text("↩ add   esc close")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(.leading, 34)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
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
        guard store.add(TaskParser().parse(trimmed), listID: listID ?? settings.defaultListID) else { return }
        withAnimation { added = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onDone() }
    }
}
