import SwiftUI
struct WorkUnit {
    let name: String
    let scale: Double
    let offset: Double
    init(_ name: String, _ scale: Double, _ offset: Double = 0) {
        self.name = name
        self.scale = scale
        self.offset = offset
    }
    func convert(_ amount: Double, to unit: WorkUnit) -> Double {
        (amount * scale + offset - unit.offset) / unit.scale
    }
    /// Subtracting 273.15 costs a small temperature its last digits. −20 °C
    /// must read −4 °F and not −3.999999999999998, also after a swap.
    /// What is left of a tiny negative number is a plain zero, never −0.
    static func degrees(_ value: Double) -> Double {
        abs(value) < 9000 ? (value * 1e12).rounded() / 1e12 + 0 : value
    }

    static let sets: [(String,[Self])] = [
        ("Uzunluk",[Self("m",1), Self("ft",0.3048), Self("inç",0.0254), Self("km",1000), Self("mil",1609.344), Self("cm",0.01), Self("mm",0.001)]),
        ("Kütle",[Self("kg",1), Self("lb",0.45359237), Self("g",0.001), Self("oz",0.028349523125), Self("ton",1000)]),
        ("Sıcaklık",[Self("°C",1), Self("°F",5/9,-32*5/9), Self("K",1,-273.15)]),
        ("Hız",[Self("m/s",1),Self("km/sa",1/3.6),Self("mph",0.44704),Self("knot",1852/3600)]),
        ("Alan",[Self("m²",1),Self("ft²",0.09290304),Self("ha",10000),Self("km²",1e6)]),
        ("Hacim",[Self("L",1),Self("mL",0.001),Self("gal (ABD)",3.785411784),Self("m³",1000)]),
        ("Zaman",[Self("s",1),Self("dk",60),Self("saat",3600),Self("gün",86400),Self("hafta",604800)]),
        ("Veri",[Self("MB",1e6),Self("MiB",1048576),Self("GB",1e9),Self("GiB",1073741824),Self("KB",1000),Self("B",1),Self("bit",0.125)]),
        ("Oran",[Self("%",0.01),Self("oran",1),Self("‰",0.001),Self("ppm",1e-6)])
    ]
}


extension WorkUnit {
    var title:String {
        let en=["inç":"in","mil":"mi","ton":"t","km/sa":"km/h","gal (ABD)":"US gal","dk":"min",
                "saat":"h","gün":"days","hafta":"weeks","oran":"ratio"]
        return orbitText(name,en[name] ?? name)
    }
    static func groupTitle(_ index:Int)->String {
        let en=["Length","Mass","Temperature","Speed","Area","Volume","Time","Data","Ratio"]
        return orbitText(sets[index].0,en[index])
    }
}

struct WorkConversion {
    let value:Double
    let full:String
    let short:String
    init?(_ value:Double,format:OrbitFormat = .current) {
        guard value.isFinite else{return nil}
        self.value=value
        let locale=format.numberLocale
        full=value.formatted(.number.locale(locale).grouping(.never).precision(.significantDigits(1...15)))
        let rounded=value.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...3)))
        // Only what leaves out a digit of the full result is about right.
        if abs(value)>0 && abs(value)<0.001 || abs(value)>1e12 {
            func power(_ digits:Int)->String {
                value.formatted(.number.locale(locale).notation(.scientific).precision(.significantDigits(1...digits)))
            }
            let text=power(6)
            short=(text==power(15) ? "":"≈ ")+text
        } else {short=(rounded==full ? "":"≈ ")+rounded}
    }
}

/// One value above, the same amount in another unit below, like the card for currencies.
/// The sentence under them carries every digit, so nothing has to be opened to read it.
struct WorkConverter:View {
    @ObservedObject var tile:Tile
    @State private var text:String
    @State private var editing:OrbitFormat?
    @State private var base:Double?
    /// Each swap is half a circle.
    @State private var turns=0.0
    /// The number that was just copied. The button says so for a moment.
    @State private var copied:String?
    @FocusState private var typing:Bool
    @Environment(\.workStill) private var still
    init(tile:Tile,text:String="1") {
        self.tile=tile
        _text=State(initialValue:text)
    }
    private var group:Int {
        let index=Int(tile.options["group"] ?? "") ?? 0
        return WorkUnit.sets.indices.contains(index) ? index:0
    }
    private var units:[WorkUnit] {WorkUnit.sets[group].1}
    private func unit(_ key:String,_ fallback:Int)->WorkUnit {
        units.first{$0.name==tile.options["\(group)\(key)"]} ?? units[fallback]
    }
    private var from:WorkUnit {unit("from",0)}
    private var to:WorkUnit {unit("to",1)}
    private var canonical:Double? {
        if let base {return base}
        guard let decimal=try? WorkMath.number(text,format:editing ?? .current) else{return nil}
        let value=NSDecimalNumber(decimal:decimal).doubleValue*from.scale+from.offset
        return value.isFinite ? value:nil
    }
    private func converted(_ unit:WorkUnit)->WorkConversion? {
        guard let canonical else{return nil}
        let result=(canonical-unit.offset)/unit.scale
        return WorkConversion(group==2 ? WorkUnit.degrees(result):result)
    }
    private var sourceText:String {
        if base != nil {return converted(from)?.full ?? text}
        return text
    }
    private var number:Binding<String> {
        Binding(get:{sourceText},set:{value in
            if editing==nil || base != nil {editing = .current}
            base=nil
            text=value
            if text.isEmpty {editing=nil}
        })
    }
    private func preserveSource() {
        let raw=sourceText
        if base != nil {editing = .current}
        base=nil
        text=raw
    }

    /// The result is the number of the card and the one that is typed stands beside it. A field cannot shrink by itself,
    /// so a long number asks for a smaller size.
    static func size(_ text:String,room:CGFloat,most:CGFloat=44)->CGFloat {min(most,max(17,room/(CGFloat(max(1,text.count))*0.62)))}
    /// Both units of a group keep the same width, so the numbers begin in one place.
    static func plate(_ units:[WorkUnit])->CGFloat {
        let longest=units.map(\.title.count).max() ?? 0
        return longest>6 ? 118:longest>4 ? 96:84
    }
    /// Every digit in one line: 1 m = 3,28083989501312 ft.
    static func sentence(_ source:String,_ from:WorkUnit,_ output:WorkConversion?,_ to:WorkUnit)->String {
        guard let output else {return orbitText("Geçerli bir sayı yaz.","Enter a valid number.")}
        return source+" "+from.title+" = "+output.full+" "+to.title
    }

    /// From the middle of one line to the middle of the other: a line, the button between them and its distances.
    private static let way:CGFloat=94

    var body:some View {
        let output=converted(to),plate=Self.plate(units),room=WidgetSize.width-2*CardLook.inset-plate-10
        let done=copied != nil && copied==output?.full
        return Arriving(ready:true) {run in
            VStack(spacing:0) {
                title
                source(plate,room).modifier(WorkTurn(turns:turns,goal:turns,way:Self.way))
                    .arrives(run,0,of:4).padding(.top,12)
                HStack(spacing:4) {
                    line
                    turn(output != nil)
                    line
                }.arrives(run,1,of:4).padding(.top,6)
                result(output,plate,room).modifier(WorkTurn(turns:turns,goal:turns,way:-Self.way))
                    .arrives(run,2,of:4).padding(.top,4)
                Text(verbatim:Self.sentence(sourceText,from,output,to)).font(CardLook.Role.label.font).foregroundStyle(WorkInk.gray)
                    .monospacedDigit().lineLimit(2).minimumScaleFactor(0.85).frame(maxWidth:.infinity,alignment:.leading)
                    .arrives(run,3,of:4).padding(.top,12)
                Spacer(minLength:0)
                HStack {
                    Spacer(minLength:0)
                    WorkButton(WorkSecret.copyTitle(done ? true:nil),WorkInk.ice,symbol:done ? "checkmark":"doc.on.doc",size:.regular) {
                        if let output {copied=workCopyConfirmed(output.full) ? output.full:nil}
                    }.disabled(output==nil)
                }
            }
            // The name on top begins four points below its box.
        }.padding([.horizontal,.bottom],CardLook.inset-WidgetSize.inset)
            .task(id:copied) {
                guard copied != nil else{return}
                do {try await Task.sleep(for:.seconds(1.7))} catch{return}
                copied=nil
            }
    }
    private var title:some View {
        WorkTitleMenu(title:WorkUnit.groupTitle(group),label:orbitText("Ölçü","Measurement"),detail:orbitText("Birim çevirici","Unit converter"),
                      commands:WorkUnit.sets.indices.map {index in
            WorkCommand(WorkUnit.groupTitle(index),checked:index==group) {
                preserveSource()
                tile.options["group"]=String(index)
            }
        })
    }
    private func source(_ plate:CGFloat,_ room:CGFloat)->some View {
        HStack(spacing:10) {
            choice(from,source:true,plate)
            field(room).frame(maxWidth:.infinity,alignment:.trailing)
        }.frame(height:52)
    }
    private func result(_ output:WorkConversion?,_ plate:CGFloat,_ room:CGFloat)->some View {
        HStack(spacing:10) {
            choice(to,source:false,plate)
            amount(output?.short ?? "–",output == nil ? WorkInk.gray:WorkInk.white,room)
                .frame(maxWidth:.infinity,alignment:.trailing).help(output?.full ?? "")
        }.frame(height:52)
    }
    /// Another unit lets the digits roll on. What somebody types is there at once, and a swap moves the whole line.
    @ViewBuilder private func amount(_ text:String,_ tint:Color,_ room:CGFloat)->some View {
        let size=Self.size(text,room:room)
        Group {
            if CGFloat(text.count)*size*0.62>room+1 {
                Text(verbatim:text).lineLimit(1).minimumScaleFactor(0.6)
            } else {
                RollingDigits(text:text,height:size,down:false,still:still || NSApp?.currentEvent?.type == .keyDown).fixedSize()
                    .id(turns).transition(.identity)
            }
        }.font(.system(size:size,weight:.medium)).tracking(size>26 ? -size*0.02:0).monospacedDigit().foregroundStyle(tint)
    }
    private func choice(_ unit:WorkUnit,source:Bool,_ width:CGFloat)->some View {
        let key="\(group)"+(source ? "from":"to")
        return MoneyChoice(source ? orbitText("Kaynak","From"):orbitText("Hedef","To"),code:unit.title,width:width,units.map {item in
            WorkCommand(item.title,checked:item.name==unit.name) {
                if source {preserveSource()}
                tile.options[key]=item.name
            }
        })
    }
    @ViewBuilder private func field(_ room:CGFloat)->some View {
        let size=Self.size(sourceText,room:room,most:28)
        // A preview takes no typing, and a field that is switched off is dimmer than the one on the desktop.
        if tile.isPreview {
            Text(verbatim:sourceText).clockType(size,WorkInk.white,.medium,minimum:1)
        } else {
            TextField(orbitText("Değer","Value"),text:number).textFieldStyle(.plain).multilineTextAlignment(.trailing)
                .clockType(size,WorkInk.white,.medium,minimum:1).disableAutocorrection(true).widgetInput().focused($typing)
                .overlay(alignment:.bottom) {Capsule().fill(WorkInk.ice).frame(height:2).opacity(typing ? 1:0).allowsHitTesting(false)}
                .onSubmit {if let canonical {base=canonical;editing=nil}}
        }
    }
    private var line:some View {Rectangle().fill(WorkInk.track).frame(height:1).accessibilityHidden(true)}
    private func turn(_ possible:Bool)->some View {
        Button {
            guard let canonical else{return}
            let pair=(from.name,to.name)
            var next=tile.options
            next["\(group)from"]=pair.1
            next["\(group)to"]=pair.0
            base=canonical
            editing=nil
            tile.options=next
            // The eye follows a click. A key changes both lines at once.
            withAnimation(CardLook.travel(reduced:still || NSApp?.currentEvent?.type == .keyDown)) {turns+=1}
        } label:{
            Image(systemName:"arrow.up.arrow.down").font(.system(size:WidgetSize.symbol,weight:.semibold)).foregroundStyle(WorkInk.white)
                .rotationEffect(.degrees(turns*180))
                .frame(width:WidgetSize.buttonHeight,height:WidgetSize.buttonHeight).background(WorkInk.plate,in:Circle()).contentShape(Circle())
        }.buttonStyle(CardPress()).disabled(!possible).opacity(possible ? 1:0.42)
            .accessibilityLabel(orbitText("Yönü değiştir","Swap units")).help(orbitText("Yönü değiştir","Swap units"))
    }
}
