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
    static func degrees(_ value: Double) -> Double {
        abs(value) < 9000 ? (value * 1e12).rounded() / 1e12 : value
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
        let approximate=abs(value*1000-(value*1000).rounded())>1e-9
        if abs(value)>0 && abs(value)<0.001 || abs(value)>1e12 {
            short="≈ "+value.formatted(.number.locale(locale).notation(.scientific).precision(.significantDigits(1...6)))
        } else {short=(approximate ? "≈ ":"")+rounded}
    }
}

// The endpoints are the adjacent whole numbers in the destination unit, not
// percentages. Values outside the readable range keep their exact text only.
private struct WorkUnitScale:View {
    let value:Double?
    var body:some View {
        if let value,value.isFinite,abs(value)<100_000 {
            let left=floor(value)
            let progress=value-left
            HStack(spacing:9) {
                Text(String(Int(left))).fixedSize()
                GeometryReader {space in
                    let track=max(0,space.size.width-6)
                    ForEach(0...20,id:\.self) {i in
                        Capsule().fill(i%5==0 ? WorkInk.gray:WorkInk.track)
                            .frame(width:2,height:i%5==0 ? 13:6)
                            .position(x:3+track*CGFloat(i)/20,y:13)
                    }
                    Capsule().fill(WorkInk.ice).frame(width:4,height:21)
                        .position(x:3+track*progress,y:13)
                        .workReading(progress,numeric:false)
                }.frame(height:26)
                Text(String(Int(left)+1)).fixedSize()
            }.workType(12,WorkInk.gray,.medium).monospacedDigit()
        }
    }
}

struct WorkConverter:View {
    @ObservedObject var tile:Tile
    @State private var text="1"
    @State private var editing:OrbitFormat?
    @State private var base:Double?
    @State private var details=false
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

    var body:some View {
        let output=converted(to)
        return VStack(spacing:8) {
            HStack {
                Text(orbitText("Birim çevirici","Unit converter")).workType(18,WorkInk.white,.semibold)
                Spacer()
                Picker("",selection:Binding(get:{group},set:{index in
                    preserveSource()
                    tile.options["group"]=String(index)
                })) {
                    ForEach(WorkUnit.sets.indices,id:\.self) {i in Text(WorkUnit.groupTitle(i)).tag(i)}
                }.fixedSize().labelsHidden().accessibilityLabel(orbitText("Ölçü","Measurement"))
            }
            block(from,source:true) {
                // A preview takes no typing, and a field that is switched off is dimmer than the one on the desktop.
                if tile.isPreview {
                    Text(verbatim:sourceText).font(.system(size:28,weight:.medium)).monospacedDigit().lineLimit(1)
                } else {
                    TextField(orbitText("Değer","Value"),text:number).textFieldStyle(.plain)
                        .font(.system(size:28,weight:.medium)).monospacedDigit().widgetInput()
                        .onSubmit {if let canonical {base=canonical;editing=nil}}
                }
            }
            HStack(spacing:14) {
                WorkButton(orbitText("Yönü değiştir","Swap units"),WorkInk.ice,symbol:"arrow.up.arrow.down",iconOnly:true) {
                    guard let canonical else{return}
                    let pair=(from.name,to.name)
                    var next=tile.options
                    next["\(group)from"]=pair.1
                    next["\(group)to"]=pair.0
                    base=canonical
                    editing=nil
                    tile.options=next
                }.disabled(output==nil)
                WorkUnitScale(value:output?.value).frame(maxWidth:.infinity).accessibilityHidden(true)
            }.frame(height:30)
            block(to,source:false) {
                Button {details.toggle()} label:{
                    Text(output?.short ?? "—").workType(28,WorkInk.ice,.semibold,minimum:0.52).monospacedDigit()
                }.buttonStyle(.plain).disabled(output==nil)
                .help(output?.full ?? "—")
                .popover(isPresented:$details) {
                    Text((output?.full ?? "—")+" "+to.title).textSelection(.enabled).padding(14).frame(maxWidth:340)
                }
            }
            WorkButton(orbitText("Kopyala","Copy"),WorkInk.ice,symbol:"doc.on.doc") {
                if let output {workCopy(output.full)}
            }.disabled(output==nil)
        }
    }
    private func block(_ unit:WorkUnit,source:Bool,@ViewBuilder content:()->some View)->some View {
        let title=source ? orbitText("Kaynak","From"):orbitText("Hedef","To")
        let key="\(group)"+(source ? "from":"to")
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(title).workType(13,WorkInk.gray)
                Spacer()
                Picker("",selection:Binding(get:{unit.name},set:{name in
                    if source {preserveSource()}
                    tile.options[key]=name
                })) {
                    ForEach(units,id:\.name) {item in Text(item.title).tag(item.name)}
                }.fixedSize().labelsHidden().accessibilityLabel(title)
            }
            content().frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,13).frame(height:82).background(WorkInk.plate,in:RoundedRectangle(cornerRadius:15))
    }
}
