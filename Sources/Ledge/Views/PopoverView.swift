import LedgeCore
import SwiftUI

struct PopoverView: View {
    @Environment(ReminderStore.self) private var store
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            if store.access != .granted {
                AccessView()
            } else if let id = router.editingTaskID, let item = store.item(id: id) {
                TaskEditor(item: item)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                PopoverHeader()
                Group {
                    switch router.tab {
                    case .today: TodayPage()
                    case .upcoming: UpcomingPage()
                    case .focus: FocusPage()
                    }
                }
                .transition(.opacity)
            }
            if let error = store.lastError {
                ErrorBanner(message: error) { store.lastError = nil }
            }
        }
        .frame(width: Theme.popoverWidth)
        .animation(.snappy(duration: 0.22), value: router.editingTaskID)
        .animation(.snappy(duration: 0.18), value: router.tab)
    }
}

struct PopoverHeader: View {
    @Environment(ReminderStore.self) private var store
    @Environment(PopoverRouter.self) private var router
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var router = router
        let now = Date()
        let remaining = store.remainingTodayCount(now: now)
        let done = store.doneToday.count

        HStack(spacing: 10) {
            Text("\(done)/\(done + remaining)")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
                .help("Done today / total today")

            Picker("", selection: $router.tab) {
                ForEach(PopoverRouter.Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)

            Menu {
                Button("Settings…") {
                    NSApp.activate()
                    openSettings()
                }
                .keyboardShortcut(",")
                Button("Open Reminders") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
                }
                Button("Refresh") { store.refresh() }
                    .keyboardShortcut("r")
                Divider()
                Button("Quit Ledge") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

/// Scrolls only when content is taller than `maxHeight`, so short lists keep the popover compact.
struct FittedScroll<Content: View>: View {
    var maxHeight: CGFloat = 470
    @ViewBuilder var content: Content
    @ViewState private var height: CGFloat = 60

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollIndicators(height > maxHeight ? .automatic : .never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(height, 1), maxHeight))
    }
}

struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.overdue)
            Text(message).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.overdue.opacity(0.12)))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

struct AccessView: View {
    @Environment(ReminderStore.self) private var store

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: LedgeGlyph.image)
                .resizable()
                .frame(width: 34, height: 34)
                .foregroundStyle(Theme.accent)
                .padding(.top, 8)
            Text("Ledge keeps your tasks in Apple Reminders")
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.center)
            Text("That's how they sync to your iPhone and work with Siri. Nothing leaves your Apple account.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if store.access == .denied {
                Text("Access is turned off. Turn on Ledge under Privacy & Security → Reminders.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.overdue)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open Privacy Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                }
                .controlSize(.large)
            } else {
                Button("Connect Reminders") {
                    Task { await store.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }
}
