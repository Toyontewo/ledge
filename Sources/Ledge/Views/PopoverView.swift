import LedgeCore
import SwiftUI

struct PopoverView: View {
    @Environment(ReminderStore.self) private var store
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            if store.access != .granted {
                AccessView()
            } else {
                // A ZStack, not a VStack: during a transition the outgoing and incoming views
                // overlap instead of stacking, so the panel never briefly doubles in height.
                ZStack(alignment: .top) {
                    if let id = router.editingTaskID, let item = store.item(id: id) {
                        TaskEditor(item: item)
                            .transition(Motion.push)
                    } else {
                        VStack(spacing: 0) {
                            PopoverHeader()
                            ZStack(alignment: .top) {
                                switch router.tab {
                                case .today: TodayPage().transition(Motion.crossfade)
                                case .upcoming: UpcomingPage().transition(Motion.crossfade)
                                case .focus: FocusPage().transition(Motion.crossfade)
                                }
                            }
                        }
                        .transition(Motion.crossfade)
                    }
                }
            }
            if let error = store.lastError {
                ErrorBanner(message: error) { store.lastError = nil }
            }
        }
        .frame(width: Theme.popoverWidth)
        // Top-aligned, so content stays put while the panel animates its height.
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(Motion.page, value: router.editingTaskID)
        .animation(Motion.page, value: router.tab)
    }
}

struct PopoverHeader: View {
    @Environment(ReminderStore.self) private var store
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        let now = Date()
        let remaining = store.remainingTodayCount(now: now)
        let done = store.doneToday.count

        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(now.formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 21, weight: .bold))
                    Text(now.formatted(.dateTime.day().month(.wide)))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ProgressRing(done: done, total: done + remaining)
                Menu {
                    Button("Settings…") { router.openSettings() }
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
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .tint(.secondary)
            }
            LedgeTabBar(selection: $router.tab)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

/// Scrolls only when content is taller than `maxHeight`, so short lists keep the popover compact.
///
/// The measured height is remembered per `key`, so a page that's rebuilt (switching tabs)
/// opens at its real height instead of starting small and jumping a frame later.
struct FittedScroll<Content: View>: View {
    var maxHeight: CGFloat = 470
    let key: String
    let content: Content
    @ViewState private var height: CGFloat

    init(maxHeight: CGFloat = 470, key: String, @ViewBuilder content: () -> Content) {
        self.maxHeight = maxHeight
        self.key = key
        self.content = content()
        _height = ViewState(initialValue: FittedScrollCache.heights[key] ?? 60)
    }

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    height = $0
                    FittedScrollCache.heights[key] = $0
                }
        }
        .scrollIndicators(height > maxHeight ? .automatic : .never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(height, 1), maxHeight))
    }
}

@MainActor enum FittedScrollCache {
    static var heights: [String: CGFloat] = [:]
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
        .background(RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous).fill(Theme.overdue.opacity(0.12)))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

struct AccessView: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: LedgeGlyph.image)
                .resizable()
                .frame(width: 34, height: 34)
                .foregroundStyle(theme.accent)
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
