import SwiftUI
import EventKit

struct WorkReminders: View {
    enum Action {
        case tomorrow, complete
        var name: String { self == .tomorrow ? "Yarına ertele" : "Tamamla" }
    }
    struct Pending: Identifiable {
        let id = UUID()
        let reminder: EKReminder
        let action: Action
    }

    @State private var store: EKEventStore?
    @State private var items = [EKReminder]()
    @State private var error = ""
    @State private var pending: Pending?
    @State private var loading = false
    @State private var byPriority = false
    @State private var token: Any?
    @State private var generation = UUID()

    var records: [EKReminder] {
        items.sorted { a,b in
            if byPriority && a.priority != b.priority {
                return (a.priority == 0 ? 10 : a.priority) < (b.priority == 0 ? 10 : b.priority)
            }
            return (due(a) ?? .distantFuture) < (due(b) ?? .distantFuture)
        }
    }

    var body: some View {
        VStack(alignment:.leading, spacing:10) {
            HStack {
                WorkHeading("Anımsatıcılar","checklist")
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                if store != nil {
                    Button("Yenile",systemImage:"arrow.clockwise") { refresh() }.labelStyle(.iconOnly)
                    Button("Kapat") { stop() }
                }
            }
            if store == nil {
                WorkGuide("checklist","Listeleri görmek için Anımsatıcılar izni gerekir. Bir görevi tamamlama veya erteleme işlemi ayrıca onay ister.")
                Button("Erişim iste") { Task { await connect() } }
                    .buttonStyle(.borderedProminent).disabled(loading).frame(maxWidth:.infinity)
            } else {
                Picker("Sırala",selection:$byPriority) {
                    Text("Tarih").tag(false)
                    Text("Öncelik").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if items.isEmpty {
                    WorkGuide("checkmark.circle",loading ? "Yükleniyor…" : "Açık anımsatıcı bulunamadı.")
                } else {
                    ScrollView {
                        LazyVStack {
                            ForEach(records,id:\.calendarItemIdentifier) { reminder in
                                row(reminder)
                            }
                        }
                    }
                }
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
        }
        .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)) { _ in
            if store != nil && pending == nil { refresh() }
        }
        .onDisappear { stop() }
        .alert("Anımsatıcı değiştirilsin mi?", isPresented:Binding(get:{ pending != nil },set:{ if !$0 { pending = nil } }),presenting:pending) { op in
            Button("Vazgeç",role:.cancel) {}
            Button(op.action.name) { apply(op) }
        } message: { op in Text("“\(op.reminder.title ?? "")” için değişiklik Anımsatıcılar’a kaydedilecek.") }
    }

    private func due(_ reminder:EKReminder) -> Date? {
        guard let components = reminder.dueDateComponents else { return nil }
        return (components.calendar ?? .current).date(from:components)
    }

    func row(_ reminder: EKReminder) -> some View {
        let readOnly = reminder.calendar?.allowsContentModifications != true
        return HStack {
            Button("Tamamla",systemImage:"circle") { pending = Pending(reminder:reminder,action:.complete) }
                .labelStyle(.iconOnly).disabled(readOnly)
            VStack(alignment:.leading,spacing:3) {
                Text(reminder.title ?? "Başlıksız").lineLimit(2)
                HStack(spacing:4) {
                    Text(reminder.calendar?.title ?? "").lineLimit(1).foregroundStyle(.secondary)
                    if let date = due(reminder) {
                        let timed = reminder.dueDateComponents?.hour != nil
                        let late = timed ? date < Date() : date < Calendar.current.startOfDay(for:.now)
                        Text(date.formatted(date:.abbreviated,time:timed ? .shortened : .omitted))
                            .foregroundStyle(late ? Color.red : Color.secondary)
                    }
                }.font(.caption2)
            }
            Spacer()
            Button("Yarına ertele",systemImage:"calendar.badge.clock") { pending = Pending(reminder:reminder,action:.tomorrow) }
                .labelStyle(.iconOnly).disabled(readOnly)
        }.padding(7).workCard()
    }

    func connect() async {
        loading = true
        let key = UUID()
        generation = key
        let candidate = EKEventStore()
        do {
            let granted = try await candidate.requestFullAccessToReminders()
            guard key == generation else { return }
            guard granted else { error = "Anımsatıcılar izni verilmedi."; loading = false; return }
            store = candidate
            refresh()
        } catch {
            self.error = error.localizedDescription
            loading = false
        }
    }

    func refresh() {
        guard let store else { return }
        if let token { store.cancelFetchRequest(token) }
        error = ""
        loading = true
        let key = UUID()
        generation = key
        let query = store.predicateForReminders(in:nil)
        token = store.fetchReminders(matching:query) { values in
            DispatchQueue.main.async {
                guard key == generation else { return }
                if values == nil { error = "Liste okunamadı." }
                items = (values ?? []).filter { !$0.isCompleted }
                loading = false
                token = nil
            }
        }
    }

    func stop() {
        generation = UUID()
        if let token { store?.cancelFetchRequest(token) }
        token = nil
        store = nil
        pending = nil
        items = []
        loading = false
        error = ""
    }

    func apply(_ operation: Pending) {
        guard let store, let item = store.calendarItem(withIdentifier:operation.reminder.calendarItemIdentifier) as? EKReminder,
              item.calendar?.allowsContentModifications == true else { error = "Bu liste değiştirilemiyor."; return }
        let oldDate = item.dueDateComponents
        let oldState = item.isCompleted
        if operation.action == .complete {
            item.isCompleted = true
        } else {
            let calendar = Calendar.current
            guard let tomorrow = calendar.date(byAdding:.day,value:1,to:.now) else { return }
            var target = calendar.dateComponents([.year,.month,.day],from:tomorrow)
            target.calendar = calendar
            target.hour = oldDate?.hour
            target.minute = oldDate?.minute
            target.timeZone = oldDate?.timeZone
            item.dueDateComponents = target
        }
        do {
            try store.save(item,commit:true)
            refresh()
        } catch {
            item.dueDateComponents = oldDate
            item.isCompleted = oldState
            self.error = error.localizedDescription
        }
    }
}
