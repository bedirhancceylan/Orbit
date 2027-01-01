import SwiftUI
import EventKit

extension WorkReminderItem {
    init(_ reminder:EKReminder) {
        self.init(id:reminder.calendarItemIdentifier,title:reminder.title ?? orbitText("Başlıksız","Untitled"),
                  due:reminder.dueDateComponents,list:reminder.calendar?.title ?? "",priority:reminder.priority,
                  readOnly:reminder.calendar?.allowsContentModifications != true)
    }
}

extension ReminderAccess {
    /// Asks nobody. macOS only tells what was decided before.
    static var current:Self {
        switch EKEventStore.authorizationStatus(for:.reminder) {
        case .notDetermined:return .undecided
        case .fullAccess:return .granted
        default:return .denied
        }
    }
}

/// Reads the open reminders after a click and saves only what was confirmed.
/// The lists close with the screen, so a locked Mac holds nothing of them.
struct WorkReminders:View {
    private let example:Bool
    init(example:Bool=false) {self.example=example}
    enum Issue {
        case access,write,changed,time
        var message:String {
            switch self {
            case .access:return orbitText("Bu liste değiştirilemiyor.","This list is read only.")
            case .write:return orbitText("Kaydedilemedi. Önceki değer korundu.","Couldn’t save. Previous value kept.")
            case .changed:return orbitText("Kayıt değişti. Yeniden gözden geçir.","Reminder changed. Review it again.")
            case .time:return orbitText("Bu saat yarın kullanılamıyor.","This time is unavailable tomorrow.")
            }
        }
    }

    @State private var store:EKEventStore?
    @State private var access=ReminderAccess.undecided
    @State private var phase:ReminderFace.Phase?
    @State private var items=[WorkReminderItem]()
    @State private var chosen:String?
    @State private var question:ReminderQuestion?
    @State private var notice:WorkNotice?
    @State private var loading=false
    @State private var byPriority=false
    @State private var token:Any?
    @State private var generation=UUID()
    @State private var now=Date.now
    @State private var leave=ReminderLeave()
    @Environment(\.catalogSampleTime) private var sampleTime

    var body:some View {
        let shown=example ? sampleTime ?? now:now
        ReminderFace(phase:example ? .open:phase ?? .closed(access),items:example ? CardSamples.reminders(now:shown):items,now:shown,example:example,
                     // macOS can still be asking the person. Nothing is read until the answer.
                     loading:loading && store != nil,question:question,leave:leave,chosen:$chosen,byPriority:$byPriority,notice:$notice,act:perform)
            .listMoment($now,next:ReminderOrder.nextMoment(items,after:now),live:!example && store != nil)
            .onAppear {if !example {access = .current}}
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)) {_ in
                if store != nil,question==nil {refresh()}
            }
            .onReceive(NotificationCenter.default.orbitVisits) {_ in
                guard !example else{return}
                // The permission can change in System Settings meanwhile.
                guard store != nil else {
                    if !loading {access = .current}
                    return
                }
                if permitted(),question==nil {refresh()}
            }
            .workHideSensitive{stop()}
            .onDisappear{stop()}
    }

    private func perform(_ command:ReminderFace.Command) {
        switch command {
        case .connect:Task {await connect()}
        case .settings:
            if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {NSWorkspace.shared.open(url)}
        case .refresh:refresh()
        case .hide:stop()
        case .ask(let id,let change):prepare(id,change)
        case .confirm:if let question {apply(question)}
        case .cancel:
            question=nil
            refresh()
        }
    }
    private func report(_ issue:Issue) {notice = .failed(issue.message)}

    private func connect() async {
        guard !loading,store==nil else{return}
        loading=true
        let key=UUID()
        generation=key
        let candidate=EKEventStore()
        if EKEventStore.authorizationStatus(for:.reminder) == .notDetermined {
            _=try? await candidate.requestFullAccessToReminders()
        }
        guard key==generation,permitted() else{return}
        store=candidate
        refresh()
    }
    private func permitted()->Bool {
        guard EKEventStore.authorizationStatus(for:.reminder) == .fullAccess else {
            stop()
            return false
        }
        return true
    }
    private func refresh() {
        guard let store,permitted() else{return}
        if let token {store.cancelFetchRequest(token)}
        loading=true
        let key=UUID()
        generation=key
        token=store.fetchReminders(matching:store.predicateForReminders(in:nil)) {values in
            DispatchQueue.main.async {
                guard key==generation,permitted() else{return}
                loading=false
                token=nil
                now = .now
                items=(values ?? []).filter{!$0.isCompleted}.map{WorkReminderItem($0)}
                phase=values==nil ? .unreadable:.open
            }
        }
    }
    private func stop() {
        generation=UUID()
        if let token {store?.cancelFetchRequest(token)}
        token=nil
        store=nil
        phase=nil
        question=nil
        chosen=nil
        notice=nil
        items=[]
        loading=false
        if !example {access = .current}
    }
    private func prepare(_ id:String,_ change:ReminderChange) {
        guard let item=items.first(where:{$0.id==id}) else{return}
        prepare(item,change)
    }
    private func prepare(_ item:WorkReminderItem,_ change:ReminderChange) {
        // It can have reached tomorrow somewhere else in the meantime.
        guard ReminderChange.offered(item,now:.now).contains(change) else {
            question=nil
            refresh()
            return
        }
        let plan=change == .tomorrow ? WorkReminderPlan(now:.now,original:item.due):nil
        guard change != .tomorrow || plan != nil else {
            question=nil
            report(.time)
            return
        }
        // A question from a row belongs on the stage.
        chosen=item.id
        now = .now
        question=ReminderQuestion(identifier:item.id,title:item.title,old:item.due,change:change,plan:plan)
    }
    private func apply(_ asked:ReminderQuestion) {
        guard question?.id==asked.id,let store,permitted() else{return}
        question=nil
        guard let item=store.calendarItem(withIdentifier:asked.identifier) as? EKReminder,!item.isCompleted else {
            // It was completed or deleted somewhere else in the meantime.
            report(.changed)
            refresh()
            return
        }
        guard item.calendar?.allowsContentModifications==true else {
            report(.access)
            refresh()
            return
        }
        let current=WorkReminderItem(item)
        guard current.title==asked.title,current.due==asked.old else {
            prepare(current,asked.change)
            report(.changed)
            return
        }
        if asked.change == .tomorrow {
            guard let plan=WorkReminderPlan(now:.now,original:item.dueDateComponents) else {
                report(.time)
                refresh()
                return
            }
            guard plan==asked.plan else {
                prepare(current,.tomorrow)
                report(.changed)
                return
            }
            item.dueDateComponents=plan.target
        } else {item.isCompleted=true}
        do {
            try store.save(item,commit:true)
            chosen=nil
            if asked.change == .complete {
                // Saved, so the card may show its check.
                leave.finish(asked)
                items.removeAll{$0.id==asked.identifier}
            }
            refresh()
        } catch {
            item.dueDateComponents=asked.old
            item.isCompleted=false
            report(.write)
        }
    }
}
