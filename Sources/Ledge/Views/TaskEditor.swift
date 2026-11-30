import LedgeCore
import SwiftUI

/// In-popover detail page, like Stint's habit detail: back button, fields, calendar.
struct TaskEditor: View {
    @Environment(\.ledgeTheme) private var theme
    let item: TaskItem
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PopoverRouter.self) private var router
    @ViewState private var draft: TaskDraft
    @FocusState private var titleFocused: Bool

    init(item: TaskItem) {
        self.item = item
        _draft = ViewState(initialValue: TaskDraft(item))
    }

    private var repeatOptions: [Recurrence?] {
        var options = Recurrence.pickerOptions
        if let current = draft.recurrence, !options.contains(current) { options.append(current) }
        return options
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button { close() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .ledgeGlass(theme, interactive: true, in: Circle(), fallback: Color.primary.opacity(0.08))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Circle().fill(store.list(id: draft.listID)?.color.color ?? item.list.color.color)
                    .frame(width: 9, height: 9)
                Text("Edit task").font(.system(size: 14, weight: .semibold))
                Spacer()
                CapsuleButton(title: "Save", prominent: true) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            TextField("Title", text: $draft.title)
                .textFieldStyle(.plain)
                .font(.system(size: 18, weight: .semibold))
                .focused($titleFocused)
                .focusEffectDisabled()

            TextField("Notes", text: $draft.notes, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .lineLimit(1...4)

            VStack(spacing: 8) {
                SwitchRow(title: "Date", systemImage: "calendar", isOn: $draft.hasDate.animation(.snappy))
                if draft.hasDate {
                    DatePicker("", selection: $draft.date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    SwitchRow(title: "Time", systemImage: "clock", isOn: $draft.hasTime.animation(.snappy))
                    if draft.hasTime {
                        HStack {
                            DatePicker("", selection: $draft.date, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                            Spacer()
                            Text("Alert at this time").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .controlSize(.small)
            .padding(10)
            .ledgeGroup(theme)

            VStack(spacing: 8) {
                HStack {
                    Label("Repeat", systemImage: "repeat").font(.system(size: 12.5))
                    Spacer()
                    Picker("", selection: $draft.recurrence) {
                        ForEach(repeatOptions, id: \.self) { option in
                            Text(option?.label ?? "Never").tag(option)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                HStack {
                    Label("List", systemImage: "list.bullet").font(.system(size: 12.5))
                    Spacer()
                    Picker("", selection: $draft.listID) {
                        ForEach(store.lists) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SwitchRow(title: "Priority", systemImage: "exclamationmark", isOn: $draft.isHighPriority)
            }
            .controlSize(.small)
            .padding(10)
            .ledgeGroup(theme)

            HStack {
                Button(role: .destructive) {
                    if settings.nowTaskID == item.id { settings.nowTaskID = nil }
                    store.delete(item.id)
                    close()
                } label: {
                    Label("Delete", systemImage: "trash").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                Spacer()
                Text("Synced with Reminders").font(.system(size: 10.5)).foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .onAppear { titleFocused = true }
    }

    private func save() {
        store.update(item.id, with: draft)
        close()
    }

    private func close() {
        router.editingTaskID = nil
    }
}

/// Label on the left, switch on the right.
struct SwitchRow: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage).font(.system(size: 12.5))
            Spacer()
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
    }
}
