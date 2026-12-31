import SwiftUI
import EventKit

/// The visible part of a reminder. The view never edits this copy.
struct WorkReminderItem:Identifiable {
    let id:String
    let title:String
    let due:DateComponents?
    let list:String
    let priority:Int
    let readOnly:Bool
}

extension WorkReminderItem {
    init(_ reminder:EKReminder) {
        self.init(id:reminder.calendarItemIdentifier,title:reminder.title ?? orbitText("Başlıksız","Untitled"),
                  due:reminder.dueDateComponents,list:reminder.calendar?.title ?? "",priority:reminder.priority,
                  readOnly:reminder.calendar?.allowsContentModifications != true)
    }
}

struct WorkReminders:View {
    private let example:Bool
    init(example:Bool=false) {self.example=example}
    enum Action {
        case tomorrow,complete
        var name:String {self == .tomorrow ? orbitText("Yarına taşı","Move to tomorrow"):orbitText("Bitir","Complete")}
    }
    struct Pending {
        let id=UUID()
        let identifier:String
        let title:String
        let old:DateComponents?
        let action:Action
        let plan:WorkReminderPlan?
    }
    enum Issue {
        case permission,access,read,write,changed,time
        var message:String {
            switch self {
            case .permission:return orbitText("Anımsatıcılar erişimi kapalı.","Reminders access off.")
            case .access:return orbitText("Bu liste değiştirilemiyor.","This list is read only.")
            case .read:return orbitText("Liste okunamadı. Yeniden dene.","Couldn’t read the list. Try again.")
            case .write:return orbitText("Kaydedilemedi. Önceki değer korundu.","Couldn’t save. Previous value kept.")
            case .changed:return orbitText("Kayıt değişti. Yeniden gözden geçir.","Reminder changed. Review it again.")
            case .time:return orbitText("Bu saat yarın kullanılamıyor.","This time is unavailable tomorrow.")
            }
        }
    }

    @State private var store:EKEventStore?
    @State private var items=[EKReminder]()
    @State private var issue:Issue?
    @State private var selected:String?
    @State private var pending:Pending?
    @State private var loading=false
    @State private var byPriority=false
    @State private var token:Any?
    @State private var generation=UUID()

    private var records:[WorkReminderItem] {
        (example ? CardSamples.reminders():items.map {WorkReminderItem($0)}).sorted {a,b in
            if byPriority && a.priority != b.priority {
                return (a.priority==0 ? 10:a.priority)<(b.priority==0 ? 10:b.priority)
            }
            let aDate=a.due.flatMap{WorkReminderPlan.time($0)} ?? .distantFuture
            let bDate=b.due.flatMap{WorkReminderPlan.time($0)} ?? .distantFuture
            return aDate<bDate
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(orbitText("Anımsatıcılar","Reminders")).workType(20,WorkInk.white,.bold)
                Spacer()
                if loading {ProgressView().controlSize(.small)}
                if store != nil || example {
                    WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true){refresh()}
                        .disabled(loading || pending != nil)
                    WorkButton(orbitText("Kapat","Close"),symbol:"xmark",iconOnly:true){stop()}
                }
            }
            if let issue {Text(issue.message).workType(13,WorkInk.ember)}
            if store==nil,!example {
                Spacer()
                WorkInputDrawing(kind:.reminders,height:87).frame(maxWidth:.infinity,alignment:.center)
                Text(orbitText("Listelerini görmek için Anımsatıcılar erişimi gerekiyor.",
                               "Allow Reminders access to see your lists."))
                    .font(.system(size:16,weight:.medium)).foregroundStyle(WorkInk.white)
                    .fixedSize(horizontal:false,vertical:true)
                    .multilineTextAlignment(.center).frame(maxWidth:.infinity,alignment:.center)
                Spacer()
                if issue == .permission {
                    WorkButton(orbitText("Ayarlar","Settings"),WorkInk.ice,symbol:"gearshape"){
                        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"){
                            NSWorkspace.shared.open(url)
                        }
                    }
                } else {
                    WorkButton(orbitText("Erişim iste","Request access"),WorkInk.ice,symbol:"hand.raised") {
                        Task {await connect()}
                    }.disabled(loading)
                }
            } else if let pending {
                confirmation(pending)
            } else {
                Picker(orbitText("Sırala","Sort"),selection:$byPriority) {
                    Text(orbitText("Tarih","Due date")).tag(false)
                    Text(orbitText("Öncelik","Priority")).tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if items.isEmpty,!example {
                    Spacer()
                    if !loading,issue==nil {
                        Label(orbitText("Hepsi tamam","All done"),systemImage:"checkmark.circle")
                            .workType(18,WorkInk.mint,.semibold)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:10) {
                            ForEach(records){row($0)}
                        }.padding(.trailing,5)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)) { _ in
            if store != nil,pending==nil {refresh()}
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            if store != nil {
                if !permitted() {return}
                if pending==nil {refresh()}
            } else if issue == .permission,EKEventStore.authorizationStatus(for:.reminder) == .fullAccess {issue=nil}
        }
        .workHideSensitive{stop()}
        .onDisappear{stop()}
    }

    private func row(_ reminder:WorkReminderItem)->some View {
        let key=reminder.id,title=reminder.title,readOnly=reminder.readOnly
        return VStack(alignment:.leading,spacing:7) {
            Button {selected=selected==key ? nil:key} label:{
                HStack {
                    Image(systemName:readOnly ? "lock":"circle")
                        .foregroundStyle(selected==key ? WorkInk.mint:WorkInk.gray)
                        .font(.system(size:16))
                    VStack(alignment:.leading,spacing:4) {
                        Text(title).workType(16,WorkInk.white,.semibold)
                        HStack(spacing:5) {
                            if reminder.priority>0 {
                                Image(systemName:"flag.fill").foregroundStyle(WorkInk.gold)
                                    .accessibilityLabel(orbitText("Öncelik","Priority")+" \(reminder.priority)")
                            }
                            if let date=reminder.due,let label=WorkReminderPlan.label(date) {
                                Text(label).workType(13,WorkReminderPlan.late(date,at:.now) ? WorkInk.ember:WorkInk.gray)
                                    .layoutPriority(1)
                            }
                            Text(reminder.list).workType(13,WorkInk.gray)
                        }
                    }
                    Spacer(minLength:3)
                    Image(systemName:"chevron.down").foregroundStyle(WorkInk.gray)
                        .rotationEffect(.degrees(selected==key ? -180:0)).workReading(selected==key,numeric:false)
                }.contentShape(Rectangle())
            }.buttonStyle(ClockPressure()).help(title)
            if selected==key {
                if readOnly {Text(Issue.access.message).workType(13,WorkInk.gray)}
                else {
                    HStack {
                        WorkButton(Action.complete.name,WorkInk.mint,symbol:"checkmark"){prepare(key,.complete)}
                        WorkButton(Action.tomorrow.name,symbol:"calendar.badge.clock"){prepare(key,.tomorrow)}
                    }.disabled(loading)
                }
            }
            Divider()
        }
    }

    private func confirmation(_ op:Pending)->some View {
        VStack(alignment:.leading,spacing:12) {
            Spacer(minLength:1)
            ScrollView {
                Text(op.title).font(.system(size:18,weight:.semibold)).foregroundStyle(WorkInk.white)
                    .frame(maxWidth:.infinity,alignment:.leading)
            }.frame(maxHeight:84)
            if let target=op.plan?.target,let label=WorkReminderPlan.label(target) {
                if let old=op.old,let oldLabel=WorkReminderPlan.label(old) {Text(oldLabel).workType(14,WorkInk.gray)}
                Label(label,systemImage:"arrow.right").workType(17,WorkInk.mint,.semibold)
            } else {
                Text(orbitText("Tamamlandı olarak işaretlensin mi?","Mark this reminder as complete?"))
                    .workType(15,WorkInk.gray)
            }
            Spacer(minLength:3)
            HStack {
                WorkButton(orbitText("Vazgeç","Cancel")){pending=nil;refresh()}
                WorkButton(op.action.name,WorkInk.mint){apply(op)}
            }
        }
    }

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
            issue = .permission
            return false
        }
        return true
    }
    private func refresh() {
        guard let store,permitted() else{return}
        if let token {store.cancelFetchRequest(token)}
        issue=nil
        loading=true
        let key=UUID()
        generation=key
        token=store.fetchReminders(matching:store.predicateForReminders(in:nil)) {values in
            DispatchQueue.main.async {
                guard key==generation,permitted() else{return}
                loading=false
                token=nil
                guard let values else {items=[];issue = .read;return}
                items=values.filter{!$0.isCompleted}
            }
        }
    }
    private func stop() {
        generation=UUID()
        if let token {store?.cancelFetchRequest(token)}
        token=nil
        store=nil
        pending=nil
        selected=nil
        items=[]
        loading=false
        issue=nil
    }
    private func prepare(_ id:String,_ action:Action) {
        guard let reminder=items.first(where:{$0.calendarItemIdentifier==id}) else{return}
        prepare(reminder,action)
    }
    private func prepare(_ reminder:EKReminder,_ action:Action) {
        let plan=action == .tomorrow ? WorkReminderPlan(now:.now,original:reminder.dueDateComponents):nil
        guard action != .tomorrow || plan != nil else{issue = .time;return}
        issue=nil
        pending=Pending(identifier:reminder.calendarItemIdentifier,title:reminder.title ?? orbitText("Başlıksız","Untitled"),
                        old:reminder.dueDateComponents,action:action,plan:plan)
    }
    private func apply(_ op:Pending) {
        guard pending?.id==op.id,let store,permitted() else{return}
        pending=nil
        guard let item=store.calendarItem(withIdentifier:op.identifier) as? EKReminder,
              item.calendar?.allowsContentModifications==true,!item.isCompleted else {
            issue = .access
            return
        }
        guard (item.title ?? orbitText("Başlıksız","Untitled"))==op.title,
              item.dueDateComponents==op.old else {
            prepare(item,op.action)
            issue = .changed
            return
        }
        if op.action == .tomorrow {
            guard let current=WorkReminderPlan(now:.now,original:item.dueDateComponents) else {issue = .time;return}
            guard current==op.plan else {
                prepare(item,.tomorrow)
                issue = .changed
                return
            }
            item.dueDateComponents=current.target
        } else {item.isCompleted=true}
        do {
            try store.save(item,commit:true)
            selected=nil
            refresh()
        } catch {
            item.dueDateComponents=op.old
            item.isCompleted=false
            issue = .write
        }
    }
}
