import SwiftUI
import AppKit

private struct MathRecord:Identifiable {
    let id=UUID()
    let expression:String?
    let value:Decimal
}

struct WorkCalculator:View {
    @State private var input:String
    @State private var tape=[MathRecord]()
    @State private var confirmed:Decimal?
    @State private var error:WorkMath.MathError?
    @State private var showTape=false
    @State private var column:WorkColumnDraft?
    @State private var editing:OrbitFormat?
    /// Somebody clicked the card. Digits of the keyboard work like its own keys until the keys go elsewhere.
    @State private var listening=false
    @FocusState private var keys:Bool
    @Environment(\.cardExample) private var example
    init(example:Bool=false) {
        _input=State(initialValue:example ? "200+10%":"")
        _confirmed=State(initialValue:example ? 220:nil)
    }
    private var active:OrbitFormat {editing ?? .current}
    private var decimalKey:String {active.numberLocale.decimalSeparator ?? "."}
    private var pads:[String] {
        ["AC","⌫","%","÷","7","8","9","×","4","5","6","−","1","2","3","+","±","0",decimalKey,"="]
    }

    var body:some View {
        Group {
            if let column {
                WorkColumnReview(initial:column,cancel:{self.column=nil}) {total in
                    self.column=nil
                    input=""
                    editing=nil
                    record(total,expression:nil)
                }
            } else {
                VStack(spacing:6) {
                    HStack(spacing:6) {
                        Text(orbitText("Hesap","Calculate")).workType(18,WorkInk.white,.semibold).allowsHitTesting(false)
                        Spacer(minLength:2)
                        if !showTape {
                            WorkButton(orbitText("Sütun topla","Sum column"),action:readColumn)
                        }
                        WorkButton(showTape ? orbitText("Tuşlar","Keys"):orbitText("Geçmiş","History")) {
                            showTape.toggle()
                        }
                    }.frame(height:30)
                    if showTape {history}
                    else {display;pad.background {listener}}
                }.background {if !example {Color.clear.contentShape(Rectangle()).onTapGesture(perform:listen)}}
            }
        }.buttonStyle(ClockPressure()).takesKeys(!example)
            .workHideSensitive {column=nil;input="";editing=nil;confirmed=nil;error=nil;showTape=false;tape.removeAll()}
            .onDisappear {column=nil}
    }

    private var display:some View {
        HStack(spacing:6) {
            VStack(alignment:.trailing,spacing:2) {
                // A field that is switched off is dimmer than the one on the desktop.
                if example {
                    Text(verbatim:input).font(.system(size:18,weight:.medium)).monospacedDigit()
                        .foregroundStyle(WorkInk.gray).lineLimit(1).frame(maxWidth:.infinity,alignment:.trailing)
                } else {
                    TextField(orbitText("İşlem","Expression"),text:Binding(get:{input},set:change))
                        .textFieldStyle(.plain).multilineTextAlignment(.trailing)
                        .font(.system(size:18,weight:.medium)).monospacedDigit()
                        .foregroundStyle(WorkInk.gray).widgetInput().onSubmit {calculate()}
                }
                if let error {Text(error.title).workType(16,WorkInk.ember,.medium).onTapGesture(perform:listen)}
                else if let confirmed {
                    Text(WorkMath.render(confirmed)).workType(28,WorkInk.mint,.semibold)
                        .monospacedDigit().workArrival().help(WorkMath.render(confirmed)).onTapGesture(perform:listen)
                } else {Text("—").workType(25,WorkInk.gray).allowsHitTesting(false)}
            }
            if let confirmed {
                WorkButton(orbitText("Kopyala","Copy"),symbol:"doc.on.doc",iconOnly:true) {
                    workCopy(WorkMath.render(confirmed))
                }
            }
        }.frame(height:58)
    }

    private var pad:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:4),spacing:5) {
            ForEach(pads,id:\.self) {key in
                Button {press(key);listen()} label:{
                    let operation="÷×−+".contains(key)
                    let fill=key=="=" ? WorkInk.mint:operation ? WorkInk.ice.opacity(0.17):WorkInk.plate
                    let ink=key=="=" ? WorkInk.black:operation ? WorkInk.ice:WorkInk.white
                    Text(key).workType(18,ink,.semibold).monospacedDigit()
                        .frame(maxWidth:.infinity,minHeight:33)
                        .background(fill,in:RoundedRectangle(cornerRadius:12,style:.continuous))
                        .contentShape(Rectangle())
                }.accessibilityLabel(key=="⌫" ? orbitText("Son basamağı sil","Delete last character"):key=="AC" ? orbitText("Temizle","Clear"):key)
            }
        }
    }

    /// The field would mark its whole text when it gets the focus, and the next digit would replace it.
    @ViewBuilder private var listener:some View {
        if listening {
            Color.clear.focusable(true,interactions:.edit).focusEffectDisabled().focused($keys)
                .onKeyPress(phases:[.down,.repeat]) {stroke in
                    guard stroke.modifiers.isDisjoint(with:[.command,.control,.option]),let typed=stroke.characters.first,
                          let key=WorkMath.key(for:typed,decimal:decimalKey) else {return .ignored}
                    press(key)
                    return .handled
                }
                .onAppear {keys=true}.onChange(of:keys) {_,now in if !now {listening=false}}
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private func listen() {
        // A key that was pressed from the keyboard keeps the focus.
        guard !example,NSApp?.currentEvent?.type != .keyDown else {return}
        if listening {keys=true} else {listening=true}
    }

    private var history:some View {
        VStack {
            if tape.isEmpty {
                Spacer()
                Text(orbitText("Henüz işlem yok","No calculations yet")).workType(15,WorkInk.gray)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing:9) {
                        ForEach(tape) {entry in
                            HStack(spacing:8) {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(entry.expression ?? orbitText("Sütun toplamı","Column total"))
                                        .workType(13,WorkInk.gray).truncationMode(.middle)
                                    Text(WorkMath.render(entry.value)).workType(18,WorkInk.white,.semibold)
                                }
                                Spacer()
                                WorkButton(orbitText("Kopyala","Copy"),symbol:"doc.on.doc",iconOnly:true) {
                                    workCopy(WorkMath.render(entry.value))
                                }
                            }
                        }
                    }.padding(.trailing,6)
                }
                WorkButton(orbitText("Geçmişi sil","Clear history")) {tape.removeAll()}
            }
        }
    }

    private func change(_ value:String) {
        if input.isEmpty || confirmed != nil {editing = .current}
        input=value
        if value.isEmpty {editing=nil}
        error=nil
        confirmed=nil
    }

    private func readColumn() {
        // One explicit gesture. The immutable snapshot is the sole input to
        // review, even if another app later changes the system pasteboard.
        let board=NSPasteboard.general
        guard !WorkPrivatePasteboard.shouldSkip(board),let text=board.string(forType:.string) else{
            confirmed=nil;error = .invalid
            return
        }
        do {
            column=try WorkColumnDraft(text,format:.current)
            error=nil
        } catch {
            confirmed=nil
            self.error=(error as? WorkMath.MathError) ?? .invalid
        }
    }
    private func press(_ key:String) {
        if key=="=" {calculate();return}
        if key=="AC" {change("");return}
        if key=="⌫" {change(String(input.dropLast()));return}
        let next=confirmed.map{WorkMath.render($0,grouping:false)} ?? input
        if key=="±" {
            if !next.isEmpty {change("-("+next+")")}
            return
        }
        let fresh=confirmed != nil && (key.first?.isNumber==true || key==decimalKey)
        change((fresh ? "":next)+key)
    }
    private func calculate() {
        guard !input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{change("");return}
        do {
            let total=try WorkMath.result(input,format:active)
            record(total,expression:input)
        } catch {
            confirmed=nil
            self.error=(error as? WorkMath.MathError) ?? .invalid
        }
    }
    private func record(_ total:Decimal,expression:String?) {
        tape=Array(([MathRecord(expression:expression,value:total)]+tape).prefix(25))
        confirmed=total
        error=nil
    }
}

struct WorkColumnReview:View {
    @State private var draft:WorkColumnDraft
    @State private var rowID:Int?
    @State private var text=""
    let cancel:()->Void
    let finish:(Decimal)->Void
    init(initial:WorkColumnDraft,cancel:@escaping ()->Void,finish:@escaping (Decimal)->Void) {
        _draft=State(initialValue:initial)
        self.cancel=cancel
        self.finish=finish
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(orbitText("Sütun topla","Sum column")).workType(18,WorkInk.white,.semibold)
                Spacer()
                WorkButton(orbitText("Vazgeç","Cancel"),action:cancel)
            }
            Text(draft.summary).workType(14,draft.unresolved>0 ? WorkInk.ember:WorkInk.gray)
            if draft.blanks>0 {
                let en=draft.blanks==1 ? "1 blank row skipped":"\(draft.blanks) blank rows skipped"
                Text(orbitText("\(draft.blanks) boş satır atlandı",en)).workType(13,WorkInk.gray)
            }
            ScrollView {
                LazyVStack(spacing:6) {
                    ForEach(draft.rows) {row in line(row)}
                }.padding(.trailing,6)
            }
            if let total=draft.total,rowID==nil {
                HStack {
                    Text(WorkMath.render(total)).workType(26,WorkInk.mint,.semibold).monospacedDigit().workReading(total)
                    Spacer()
                    WorkButton(orbitText("Onayla","Confirm"),WorkInk.mint) {finish(total)}
                }
            } else if draft.remaining.isEmpty {
                Text(orbitText("Geçerli satır yok","No valid rows")).workType(14,WorkInk.gray)
            } else if draft.unresolved==0,rowID==nil {
                Text(WorkMath.MathError.range.title).workType(14,WorkInk.ember)
            }
        }
    }

    private func line(_ row:WorkColumnDraft.Row)->some View {
        HStack(spacing:5) {
            Text(String(row.id)).workType(13,WorkInk.gray).monospacedDigit()
                .frame(width:28,alignment:.leading)
            if rowID==row.id {
                TextField(orbitText("Değer","Value"),text:$text).textFieldStyle(.roundedBorder)
                    .widgetInput().onSubmit {save(row.id)}
                WorkButton(orbitText("Tamam","Done"),WorkInk.mint) {save(row.id)}
            } else {
                Text(row.text).strikethrough(row.excluded).workType(15,row.excluded ? WorkInk.gray:row.value==nil ? WorkInk.ember:WorkInk.white)
                    .truncationMode(.middle).monospacedDigit()
                Spacer(minLength:3)
                if row.excluded {
                    WorkButton(orbitText("Geri al","Undo")) {draft.exclude(row.id)}
                } else if row.value==nil {
                    WorkButton(orbitText("Düzenle","Edit")) {rowID=row.id;text=row.text}.disabled(rowID != nil)
                    WorkButton(orbitText("Hariç tut","Exclude")) {draft.exclude(row.id)}
                }
            }
        }.frame(height:32)
    }
    private func save(_ id:Int) {draft.edit(id,text:text);rowID=nil;text=""}
}
