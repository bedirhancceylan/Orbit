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
    /// Each press on = lets its own result come up. What a key did is there at once.
    @State private var turn=0
    @State private var rolls=false
    /// Where the keys and the history come from.
    @State private var way=PageWay()
    /// The result that was just copied. Its button says so for a moment.
    @State private var copied:Decimal?
    @FocusState private var keys:Bool
    @Environment(\.cardExample) private var example
    @Environment(\.workStill) private var still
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
                VStack(spacing:4) {
                    HStack(spacing:8) {
                        Text(orbitText("Hesap","Calculate")).cardText(.title,WorkInk.white).allowsHitTesting(false)
                        Spacer(minLength:0)
                        if !showTape {
                            WorkButton(orbitText("Sütun topla","Sum column"),action:readColumn)
                        }
                        WorkButton(showTape ? orbitText("Tuşlar","Keys"):orbitText("Geçmiş","History"),action:changePage)
                    }.frame(height:30)
                    // The field goes at once, so it never travels with what somebody typed.
                    ZStack(alignment:.top) {
                        if !showTape {display.transition(.identity)}
                        if showTape {history.transition(PagePassage(way:way))}
                        else {pad.background {listener}.padding(.top,62).transition(PagePassage(way:way))}
                    }.frame(maxHeight:.infinity,alignment:.top)
                }.padding(CardLook.inset-WidgetSize.inset)
                    .background {if !example {Color.clear.contentShape(Rectangle()).onTapGesture(perform:listen)}}
            }
        }.buttonStyle(CardPress(dims: true)).takesKeys(!example)
            .workHideSensitive {column=nil;input="";editing=nil;confirmed=nil;copied=nil;error=nil;showTape=false;tape.removeAll()}
            .onDisappear {column=nil}
            .task(id:copied) {
                guard copied != nil else{return}
                do {try await Task.sleep(for:.seconds(1.7))} catch{return}
                copied=nil
            }
    }

    /// What was typed, and below it the number that matters. Both end at the same edge.
    private var display:some View {
        VStack(spacing:0) {
            Group {
                // A field that is switched off is dimmer than the one on the desktop.
                if example {
                    Text(verbatim:input).font(.system(size:17,weight:.medium)).monospacedDigit()
                        .foregroundStyle(WorkInk.gray).lineLimit(1).frame(maxWidth:.infinity,alignment:.trailing)
                } else {
                    TextField(orbitText("İşlem","Expression"),text:Binding(get:{input},set:change))
                        .textFieldStyle(.plain).multilineTextAlignment(.trailing)
                        .font(.system(size:17,weight:.medium)).monospacedDigit()
                        .foregroundStyle(WorkInk.gray).widgetInput().onSubmit {calculate()}
                }
            }.frame(height:22)
            HStack(spacing:8) {
                if let confirmed {
                    let done=copied==confirmed
                    WorkButton(WorkSecret.copyTitle(done ? true:nil),symbol:done ? "checkmark":"doc.on.doc",iconOnly:true) {
                        copied=workCopyConfirmed(WorkMath.render(confirmed)) ? confirmed:nil
                    }
                    Spacer(minLength:0)
                    answer(WorkMath.render(confirmed)).onTapGesture(perform:listen)
                } else {
                    Spacer(minLength:0)
                    if let error {Text(error.title).cardText(.title,WorkInk.ember).onTapGesture(perform:listen)}
                    else {Text("—").cardText(.figure,WorkInk.gray).accessibilityHidden(true).allowsHitTesting(false)}
                }
            }.frame(height:34)
        }.frame(height:56)
    }
    /// The size at which every digit of a result is seen. Nothing for a longer one. Its end is cut then, and the help says all of it.
    nonisolated static func size(_ text:String)->CGFloat? {
        let size=min(28,240/(CGFloat(max(1,text.count))*0.64))
        return size<15 ? nil:size
    }
    @ViewBuilder private func answer(_ text:String)->some View {
        if let size=Self.size(text) {
            // Keep a single static text node for the result, including during the digit roll.
            Text(verbatim:text).font(.system(size:size,weight:.medium)).tracking(-0.4).monospacedDigit()
                .foregroundStyle(rolls ? Color.clear : WorkInk.white).lineLimit(1).fixedSize()
                .overlay {
                    if rolls {
                        Arriving(ready:true) {run in MathDigits(run:run,text:text,size:size)}.id(turn)
                            .accessibilityHidden(true).allowsHitTesting(false)
                    }
                }.help(text)
        } else {
            Text(text).font(.system(size:20,weight:.medium)).monospacedDigit().foregroundStyle(WorkInk.white)
                .lineLimit(1).minimumScaleFactor(0.75).help(text)
        }
    }

    private var pad:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:6) {
            ForEach(pads,id:\.self) {key in MathKey(key:key) {press(key);listen()}}
        }
    }
    /// The keys and the history are two pages of one card.
    private func changePage() {
        way.side=showTape ? -1:1
        // A result that has come up already is simply there when the keys come back.
        rolls=false
        withTransaction(PagePassage.change(still:still,after:NSApp?.currentEvent?.type)) {showTape.toggle()}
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
        VStack(spacing:8) {
            if tape.isEmpty {
                Spacer()
                Text(orbitText("Henüz işlem yok","No calculations yet")).cardText(.label,WorkInk.gray)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing:8) {
                        ForEach(tape) {entry in
                            HStack(spacing:8) {
                                VStack(alignment:.leading,spacing:4) {
                                    Text(entry.expression ?? orbitText("Sütun toplamı","Column total"))
                                        .cardText(.label,WorkInk.gray).truncationMode(.middle)
                                    Text(WorkMath.render(entry.value)).cardText(.title,WorkInk.white)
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
        rolls = !still && NSApp?.currentEvent?.type != .keyDown
        turn+=1
        tape=Array(([MathRecord(expression:expression,value:total)]+tape).prefix(25))
        confirmed=total
        error=nil
    }
}

/// The digits of a result. After a click on = they come up one after the other, like those of a counter.
private struct MathDigits:View,Animatable {
    var run:Double
    let text:String
    let size:CGFloat
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    var body:some View {
        let digits=Array(text)
        HStack(spacing:0) {
            ForEach(digits.indices,id:\.self) {place in
                let share=CardArrival.share(run,place,of:digits.count),below=CGFloat(1-share)*0.45*size
                Text(String(digits[place])).offset(y:below).opacity(share)
            }
        }.font(.system(size:size,weight:.medium)).tracking(-0.4).monospacedDigit().foregroundStyle(WorkInk.white).lineLimit(1).fixedSize()
    }
}

/// One key. A press answers at once, and the pointer raises it by one step. Only = is the accent of the card.
private struct MathKey:View {
    let key:String
    let action:()->Void
    @State private var over=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var ink:Color {
        if key=="=" {return WorkInk.black}
        return ["AC","⌫","%","±"].contains(key) ? WorkInk.gray:WorkInk.white
    }
    private var fill:Color {
        if key=="=" {return WorkInk.mint}
        return ["÷","×","−","+"].contains(key) ? WorkInk.track:WorkInk.plate
    }
    private var spoken:String {
        switch key {
        case "⌫":return orbitText("Son basamağı sil","Delete last character")
        case "AC":return orbitText("Temizle","Clear")
        default:return key
        }
    }
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:10,style:.continuous)
        Button(action:action) {
            Text(key).font(.system(size:17,weight:.medium)).monospacedDigit().foregroundStyle(ink)
                .frame(maxWidth:.infinity).frame(height:32).background(fill,in:shape)
                .overlay {shape.fill(WorkInk.white.opacity(over ? 0.08:0))}
                .contentShape(Rectangle())
                .animation(CardLook.motion(.press,reduced:reduced),value:over)
        }.buttonStyle(CardPress()).onHover {over=$0}.accessibilityLabel(spoken)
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
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(orbitText("Sütun topla","Sum column")).cardText(.title,WorkInk.white)
                Spacer()
                WorkButton(orbitText("Vazgeç","Cancel"),action:cancel)
            }
            Text(draft.summary).cardText(.label,draft.unresolved>0 ? WorkInk.ember:WorkInk.gray)
            if draft.blanks>0 {
                let en=draft.blanks==1 ? "1 blank row skipped":"\(draft.blanks) blank rows skipped"
                Text(orbitText("\(draft.blanks) boş satır atlandı",en)).cardText(.label,WorkInk.gray)
            }
            ScrollView {
                LazyVStack(spacing:4) {
                    ForEach(draft.rows) {row in line(row)}
                }.padding(.trailing,6)
            }
            if let total=draft.total,rowID==nil {
                HStack {
                    Text(WorkMath.render(total)).cardText(.figure,WorkInk.white,minimum:0.6).workReading(total)
                    Spacer()
                    WorkButton(orbitText("Onayla","Confirm"),WorkInk.mint) {finish(total)}
                }
            } else if draft.remaining.isEmpty {
                Text(orbitText("Geçerli satır yok","No valid rows")).cardText(.label,WorkInk.gray)
            } else if draft.unresolved==0,rowID==nil {
                Text(WorkMath.MathError.range.title).cardText(.label,WorkInk.ember)
            }
        }.padding(CardLook.inset-WidgetSize.inset)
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
