import SwiftUI
import EventKit
import AppKit

/// A day query runs only inside the popover after a user action. No event data enters Tile.options.
struct ClockAgenda: View {
    let date: Date
    let preview: Bool
    @State private var show = false
    @State private var optedIn = false

    var body: some View {
        Button {
            guard !preview else { return }
            show.toggle()
        } label: {
            Image(systemName: "calendar.badge.clock").font(.system(size: 15, weight: .medium)).foregroundStyle(ClockInk.gray)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(CardPress())
        .help(orbitText("Günün etkinlikleri","Day’s events"))
        .accessibilityLabel(orbitText("Günün etkinlikleri","Day’s events"))
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) {_ in show=false}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) {_ in show=false}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))) {_ in show=false}
        .allowsHitTesting(!preview)
        .popover(isPresented: $show) {
            if !preview {
                ClockAgendaDetails(date: date, optedIn: $optedIn)
            }
        }
    }
}

private struct ClockAgendaDetails: View {
    let date: Date
    @Binding var optedIn: Bool
    @State private var entries: [Entry] = []
    @State private var waiting = false
    private enum Issue {
        case access,refresh
        var title:String {
            switch self {
            case .access:return orbitText("Takvim erişimi kapalı","Calendar access off")
            case .refresh:return orbitText("Yenilenemedi","Couldn’t refresh")
            }
        }
    }
    @State private var error:Issue?

    private struct Entry: Identifiable {
        let id = UUID()
        let title: String?
        let date: Date
        let allDay: Bool
        var start:String {allDay ? orbitText("Tüm gün","All day"):OrbitFormat.current.time(date)}
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(OrbitFormat.current.date(date)).font(.headline)
            if waiting { ProgressView().controlSize(.small) }
            else if let error {
                Text(error.title).foregroundStyle(.secondary)
                Button(orbitText("Tekrar dene","Retry")) {
                    Task {await read(allowPrompt:false)}
                }
            }
            else if !optedIn {
                Text(orbitText("macOS takvimleri okumak için tam erişim ister. Yalnızca seçili gün okunur. Etkinlikler değiştirilmez ve kaydedilmez.","macOS requires full access to read calendars. Orbit reads the selected day only and never changes or saves events."))
                Button(orbitText("Takvim erişimi iste","Request calendar access")) {
                    Task { await read(allowPrompt: true) }
                }.buttonStyle(.borderedProminent)
            } else {
                if entries.isEmpty {
                    Text(orbitText("Bu güne ait etkinlik yok.","No events for this day.")).foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(entries) { item in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(item.start).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 58, alignment: .leading)
                                    Text(item.title ?? orbitText("Başlıksız","Untitled")).lineLimit(3)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }.frame(height: min(208, CGFloat(entries.count) * 50))
                }
                Button(orbitText("Takvimi bu widget’ta gizle","Hide events on this widget")) {
                    optedIn = false
                    entries.removeAll()
                }
            }
        }.clockPanel(width:292)
            .task { if optedIn { await read(allowPrompt: false) } }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in ensurePermission()}
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)){_ in ensurePermission()}
            .onDisappear { entries.removeAll() }
    }

    private func ensurePermission() {
        guard optedIn,EKEventStore.authorizationStatus(for:.event) != .fullAccess else{return}
        entries.removeAll()
        optedIn=false
        error = .access
    }

    @MainActor
    private func read(allowPrompt: Bool) async {
        waiting = true
        error=nil
        defer { waiting = false }
        do {
            let store = EKEventStore()
            if allowPrompt, EKEventStore.authorizationStatus(for: .event) == .notDetermined {
                _ = try await store.requestFullAccessToEvents()
            }
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
                  let day = Calendar.current.dateInterval(of: .day, for: date) else {
                optedIn = false
                error = .access
                return
            }
            let filter = store.predicateForEvents(withStart: day.start, end: day.end, calendars: nil)
            let events = store.events(matching: filter).sorted { $0.startDate < $1.startDate }
            entries = events.map { event in
                Entry(title:event.title,date:event.startDate,allDay:event.isAllDay)
            }
            optedIn = true
        } catch { self.error = .refresh }
    }
}
