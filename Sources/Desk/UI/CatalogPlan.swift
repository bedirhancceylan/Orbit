import SwiftUI

struct CatalogPlan:Identifiable {
    let id=UUID()
    let profile:UUID
    let study:Bool
    var entries:[CatalogEntry] {
        study ? InkDesign.work.map(CatalogEntry.ink):[.panel(.weather),.panel(.timer),.panel(.clock),.panel(.batteries),.panel(.system)]
    }
    func existing(in desk:Desktop)->Set<CatalogEntry> {
        Set(entries.filter {entry in desk.profileCards.contains{entry.matches($0)}})
    }
    var title:String {
        study ? orbitText("Çalışma düzenini ekle","Add study layout"):orbitText("Başlangıç düzeni","Starter layout")
    }
}

struct CatalogConfirmation:View {
    @ObservedObject var desk:Desktop
    let plan:CatalogPlan
    @Environment(\.colorScheme) private var scheme
    @State private var noRoom=false
    private var style:ShellStyle {ShellStyle(scheme)}
    private var existing:Set<CatalogEntry> {plan.existing(in:desk)}
    private var count:Int {plan.study ? plan.entries.count-existing.count:plan.entries.count}
    private var done:Bool {count==0}
    private var submit:String {
        if noRoom {return orbitText("Tek tek ekle","Add individually")}
        if done {return orbitText("Tamam","OK")}
        if !plan.study {return orbitText("Beş kartı ekle","Add five cards")}
        return orbitText("Düzeni ekle","Add layout")+" · "+String(count)
    }
    private func close(){desk.catalogPlan=nil}
    private func add(){
        guard plan.profile==desk.board.active else {close();return}
        if done || noRoom {close();return}
        guard desk.writable && !desk.arranging && desk.placement==nil else{return}
        let before=desk.current.placements.count
        if plan.study {desk.addInkWork()} else {desk.addExamples()}
        if before==desk.current.placements.count {
            noRoom=true
        } else {close()}
    }

    var body:some View {
        let known=existing
        VStack(alignment:.leading,spacing:16) {
            Label(desk.current.title,systemImage:"macwindow").font(ShellStyle.action).foregroundStyle(style.muted)
            Text(plan.title).font(ShellStyle.heading).tracking(CardLook.Role.figure.tracking)
            if plan.study {
                Text(done ? orbitText("Dört çalışma kartı zaten bu profilde.","This profile already contains all four study cards."):
                    orbitText("Mevcut kartların yerleri korunur.","Existing cards stay in place."))
                    .font(ShellStyle.body).foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    ForEach(plan.entries){entry in
                        let installed=known.contains(entry)
                        HStack(spacing:8) {
                            Image(systemName:entry.symbol).frame(width:24).foregroundStyle(style.muted)
                            Text(entry.name).font(ShellStyle.action)
                            Spacer(minLength:4)
                            Label(installed ? orbitText("Mevcut","Existing"):orbitText("Yeni","New"),
                                  systemImage:installed ? "checkmark.circle":"plus")
                                .font(ShellStyle.note)
                                .foregroundStyle(installed ? style.muted:style.accent)
                        }.frame(minHeight:42)
                        if entry != plan.entries.last {Divider()}
                    }
                }.padding(.horizontal,12).background(style.panel,in:RoundedRectangle(cornerRadius:14,style:.continuous))
            }.scrollBounceBehavior(.basedOnSize)
                .frame(height:min(CGFloat(plan.entries.count*43+4),max(85,(desk.window?.contentLayoutRect.height ?? 680)-266)))
            if noRoom {
                Label(desk.message ?? orbitText("Boş alan yetersiz.","Not enough space."),systemImage:"exclamationmark.circle")
                    .font(ShellStyle.body).foregroundStyle(style.warning).fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                Spacer()
                if !done {
                    Button(orbitText("Vazgeç","Cancel"),action:close)
                        .buttonStyle(ShellButton(.quiet)).keyboardShortcut(.cancelAction)
                }
                Button(submit,action:add).buttonStyle(ShellButton(.primary)).keyboardShortcut(.defaultAction)
                    .disabled(!done && !noRoom && (!desk.writable || desk.arranging || desk.placement != nil))
            }
        }
        .padding(CardLook.inset).frame(width:420,alignment:.leading).background(style.window)
        .onExitCommand(perform:close)
        .onChange(of:desk.board.active){_,_ in close()}
    }
}
