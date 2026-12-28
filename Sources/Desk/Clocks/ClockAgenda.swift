import SwiftUI
import EventKit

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
            Image(systemName: "calendar.badge.clock").font(.title3).frame(width: 28,height: 28)
        }
        .help("Günün etkinliklerini görüntüle")
        .disabled(preview)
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
    @State private var error: String?

    private struct Entry: Identifiable {
        let id = UUID()
        let title: String
        let start: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(date.formatted(.dateTime.day().month(.wide).weekday(.wide).locale(ClockMath.tr))).font(.headline)
            if waiting { ProgressView().controlSize(.small) }
            else if let error { Text(error).foregroundStyle(.secondary) }
            else if !optedIn {
                Text("macOS takvimleri okumak için tam erişim ister. Yalnızca seçili gün okunur. Etkinlikler değiştirilmez ve kaydedilmez.")
                Button("Takvim erişimi iste") {
                    Task { await read(allowPrompt: true) }
                }.buttonStyle(.borderedProminent)
            } else {
                if entries.isEmpty {
                    Text("Bugün için etkinlik yok.").foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(entries) { item in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(item.start).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 58, alignment: .leading)
                                    Text(item.title).lineLimit(3)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }.frame(height: min(208, CGFloat(entries.count) * 50))
                }
                Button("Takvimi bu widget’ta gizle") {
                    optedIn = false
                    entries.removeAll()
                }
            }
        }.padding().frame(width: 280).fixedSize(horizontal: false, vertical: true)
            .task { if optedIn { await read(allowPrompt: false) } }
            .onDisappear { entries.removeAll() }
    }

    @MainActor
    private func read(allowPrompt: Bool) async {
        waiting = true
        defer { waiting = false }
        do {
            let store = EKEventStore()
            if allowPrompt, EKEventStore.authorizationStatus(for: .event) == .notDetermined {
                _ = try await store.requestFullAccessToEvents()
            }
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
                  let day = Calendar.current.dateInterval(of: .day, for: date) else {
                optedIn = false
                error = "Takvimi okumak için macOS erişimi yok. Gün notları kullanılabilir."
                return
            }
            let filter = store.predicateForEvents(withStart: day.start, end: day.end, calendars: nil)
            let events = store.events(matching: filter).sorted { $0.startDate < $1.startDate }
            entries = events.map { event in
                let time = event.startDate.formatted(.dateTime.hour().minute().locale(ClockMath.tr))
                return Entry(title: event.title ?? "Başlıksız", start: event.isAllDay ? "Tüm gün" : time)
            }
            optedIn = true
        } catch { self.error = error.localizedDescription }
    }
}
