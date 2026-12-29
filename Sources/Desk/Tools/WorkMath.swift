import SwiftUI

enum WorkMath {
    enum MathError: String, Error {
        case invalid = "Geçersiz işlem"
        case zero = "Sıfıra bölünemez"
        case range = "Sayı sınırı aşıldı"
    }

    static func evaluate(_ input: String) throws -> Double {
        guard input.utf8.count <= 4096 else { throw MathError.range }
        let lines = input.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else { throw MathError.invalid }
        let total = try lines.reduce(0.0) { total, line in
            var parser = Parser(chars: Array(line.replacingOccurrences(of: ",", with: ".")
                .replacingOccurrences(of: "×",with: "*").replacingOccurrences(of: "÷",with: "/")
                .replacingOccurrences(of: "−",with: "-").filter { !$0.isWhitespace }))
            let result = try parser.sum()
            guard parser.pos == parser.chars.count else { throw MathError.invalid }
            return total + result
        }
        guard total.isFinite else { throw MathError.range }
        return total
    }

    private struct Parser {
        var chars: [Character]
        var pos = 0
        var depth = 0
        var head: Character? { pos < chars.count ? chars[pos] : nil }

        mutating func match(_ c: Character) -> Bool {
            guard head == c else { return false }
            pos += 1
            return true
        }

        mutating func sum() throws -> Double {
            depth += 1
            guard depth <= 32 else { throw MathError.range }
            defer { depth -= 1 }
            var value = try product()
            while head == "+" || head == "-" {
                let sign = chars[pos]
                pos += 1
                let start = pos
                let term = try product()
                // Only a standalone percentage is relative to the running sum.
                // In 100 + 2 × 50%, the whole product remains 1.
                let relative = chars[pos-1] == "%" && !chars[start..<pos].contains(where:{ $0 == "*" || $0 == "/" })
                let rhs = relative ? value * term : term
                value += sign == "+" ? rhs : -rhs
            }
            return value
        }

        mutating func product() throws -> Double {
            var value = try atom()
            while head == "*" || head == "/" {
                let op = chars[pos]
                pos += 1
                let term = try atom()
                if op == "/" && term == 0 { throw MathError.zero }
                value = op == "*" ? value * term : value / term
            }
            return value
        }

        mutating func atom() throws -> Double {
            let negative = match("-")
            if !negative { _ = match("+") }
            var value: Double
            if match("(") {
                value = try sum()
                guard match(")") else { throw MathError.invalid }
            } else {
                let start = pos
                while let c = head, c.isNumber || c == "." { pos += 1 }
                if match("e") || match("E") {
                    if !match("-") { _ = match("+") }
                    while let c = head, c.isNumber { pos += 1 }
                }
                guard let number = Double(String(chars[start..<pos])) else { throw MathError.invalid }
                value = number
            }
            if match("%") { value /= 100 }
            return negative ? -value : value
        }
    }

    static func render(_ number:Decimal,format:OrbitFormat = .current,grouping:Bool=true)->String {
        guard !number.isNaN else{return "—"}
        let value=number.formatted(.number.locale(format.numberLocale).grouping(grouping ? .automatic:.never)
            .precision(.fractionLength(0...32)))
        if number != 0 && !value.contains(where:{$0.isNumber && $0.wholeNumberValue != 0}) {
            return NSDecimalNumber(decimal:number).stringValue.replacingOccurrences(of:".",with:format.numberLocale.decimalSeparator ?? ".")
        }
        return value
    }

    static func render(_ number: Double) -> String {
        String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), number)
    }
}

struct WorkCalculator: View {
    @State private var input = ""
    @State private var tape = [String]()
    @State private var error = ""
    @State private var finished = false
    @State private var showTape = false
    let keys = ["AC","⌫","%","÷","7","8","9","×","4","5","6","−","1","2","3","+","±","0",",","="]

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                WorkHeading("Hesap", "function")
                Spacer()
                if !showTape {
                    Button("Sütun topla") {
                        input = NSPasteboard.general.string(forType: .string) ?? ""
                        calculate()
                    }.help("Panodaki satırların toplamını al")
                }
                Button(showTape ? "Tuşlar" : "Geçmiş") { showTape.toggle() }
            }
            if showTape {
                ScrollView {
                    VStack(alignment: .trailing,spacing: 8) {
                        ForEach(Array(tape.enumerated()),id:\.offset) { _, line in
                            Text(line).monospacedDigit().textSelection(.enabled).widgetInput().frame(maxWidth: .infinity,alignment:.trailing)
                        }
                    }
                }
                Button("Geçmişi sil") { tape = [] }
            } else {
                TextField("0",text:$input).font(.title.monospacedDigit()).textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing).widgetInput().padding(8).workCard().onSubmit { calculate() }
                Text(error.isEmpty ? tape.first ?? " " : error).font(.caption).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth:.infinity,alignment:.trailing)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(),spacing: 5), count:4),spacing: 5) {
                    ForEach(keys,id:\.self) { key in
                        let colored = "÷×−+=".contains(key)
                        Button { press(key) } label: {
                            Text(key).font(.system(size:18,weight:.medium,design:.rounded))
                                .frame(maxWidth:.infinity,minHeight:35)
                                .workCard(colored ? .accentColor : .primary, colored ? 0.28 : 0.07)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    func press(_ key: String) {
        error = ""
        switch key {
        case "AC": input = ""
        case "⌫": if !input.isEmpty { input.removeLast() }
        case "±": if !input.isEmpty { input = "-(\(input))" }
        case "=": calculate(); return
        default:
            if finished && (key.first?.isNumber == true || key == ",") { input = "" }
            input += key
        }
        finished = false
    }

    func calculate() {
        do {
            let value = WorkMath.render(try WorkMath.evaluate(input))
            tape = Array((["\(input.replacingOccurrences(of: "\n", with: " + ")) = \(value)"] + tape).prefix(25))
            error = ""
            input = value
            finished = true
        } catch {
            self.error = (error as? WorkMath.MathError)?.rawValue ?? "Hatalı işlem"
            finished = false
        }
    }
}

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

struct WorkConverter: View {
    @ObservedObject var tile: Tile
    @State private var number = "1"
    var group: Int {
        let index = Int(tile.options["group"] ?? "") ?? 0
        return WorkUnit.sets.indices.contains(index) ? index : 0
    }
    var units: [WorkUnit] { WorkUnit.sets[group].1 }
    func unit(_ key: String, _ fallback: Int) -> WorkUnit {
        units.first { $0.name == tile.options["\(group)\(key)"] } ?? units[fallback]
    }
    var from: WorkUnit { unit("from",0) }
    var to: WorkUnit { unit("to",1) }
    var output: String {
        guard let amount = Double(number.replacingOccurrences(of:",",with:".")), amount.isFinite else { return "—" }
        let result = from.convert(amount,to:to)
        return result.isFinite ? WorkMath.render(abs(result) < 1e-12 && group == 2 ? 0 : result) : "—"
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack {
                WorkHeading("Birimler","arrow.left.arrow.right")
                Spacer()
                Picker("",selection:tile.workOption("group","0")) {
                    ForEach(WorkUnit.sets.indices,id:\.self) { i in Text(WorkUnit.sets[i].0).tag("\(i)") }
                }.fixedSize().labelsHidden()
            }
            VStack(alignment:.leading) {
                Picker("Kaynak",selection:tile.workOption("\(group)from",from.name)) {
                    ForEach(units,id:\.name) { Text($0.name) }
                }.fixedSize()
                TextField("Değer",text:$number).textFieldStyle(.plain).font(.title.monospacedDigit()).widgetInput()
            }.padding().workCard()
            Button("Değiştir",systemImage:"arrow.up.arrow.down.circle.fill") {
                let pair = (from.name,to.name)
                tile.options["\(group)from"] = pair.1
                tile.options["\(group)to"] = pair.0
            }
            VStack(alignment:.leading) {
                HStack {
                    Picker("Hedef",selection:tile.workOption("\(group)to",to.name)) {
                        ForEach(units,id:\.name) { Text($0.name) }
                    }.fixedSize()
                    Spacer()
                    Button("Kopyala") { workCopy(output) }.disabled(output == "—")
                }
                Text(output).font(.title.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.55)
            }.padding().workCard(tile.tint,0.16)
        }
    }
}
