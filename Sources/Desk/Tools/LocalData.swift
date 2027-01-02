import Foundation

enum LocalReadError:LocalizedError {
    case oversize,format,csv,values,table,badRow(Int),badDate(Int)
    /// The forms that read as one day only. With 3/12/2026 nobody knows which number is the month.
    static var dates:String {orbitText("Tarihi 2026-12-03 veya 3.12.2026 gibi yaz.","Write the date like 2026-12-03 or 3.12.2026.")}
    var errorDescription:String? {
        switch self {
        case .oversize:return orbitText("En fazla 32 MB büyüklüğünde bir dosya seç.","Choose a file up to 32 MB.")
        case .format:return orbitText("UTF-8 dosyası seç.","Choose a UTF-8 file.")
        case .csv:return orbitText("Satır 1 · Tutar sütunu eksik.","Line 1 · Missing amount column.")
        case .values:return orbitText("Geçerli tutar bulunamadı.","No valid amount found.")
        case .table:return orbitText("Tablo çok büyük. Daha küçük bir dosya seç.","Table too large. Choose a smaller file.")
        case .badRow(let line):return orbitText("Hatalı satır","Invalid line")+" \(line)"
        case .badDate(let line):return orbitText("Satır \(line) · Tarih okunamadı. ","Line \(line) · Couldn’t read the date. ")+Self.dates
        }
    }
}

/// Explicit, bounded import. Neither source paths nor parsed content are saved.
func localReadText(_ url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom:url)
    defer { try? handle.close() }
    let limit = 32 * 1024 * 1024
    let bytes = try handle.read(upToCount:limit + 1) ?? Data()
    guard bytes.count <= limit else { throw LocalReadError.oversize }
    guard let content = String(data:bytes,encoding:.utf8) else { throw LocalReadError.format }
    return content
}

struct LocalRevenue {
    struct Group: Equatable {
        var sales: Decimal = 0
        var refunds: Decimal = 0
        var payments = 0
        var reversals = 0
        var start:Date?
        var end:Date?
        var undated=0
        var net: Decimal { sales - refunds }
    }
    struct Entry {
        let date: Date?
        let currency: String
        let amount: Decimal
    }
    var entries = [Entry]()
    var skipped = 0
    var firstIssue:Int?
    /// The date is what nobody can read in that first line.
    var dateIssue=false
    var currencies: [String] { Set(entries.map(\.currency)).sorted() }

    func group(_ currency:String, period:Calendar.Component? = nil, now:Date = .now, calendar:Calendar = .current) -> Group {
        let window = period.flatMap { calendar.dateInterval(of:$0,for:now) }
        var result = Group()
        for row in entries where row.currency == currency {
            if let window {
                guard let date=row.date,date>=window.start,date<window.end else{continue}
            }
            if let date=row.date {
                result.start=min(result.start ?? date,date)
                result.end=max(result.end ?? date,date)
            } else {result.undated += 1}
            if row.amount >= 0 {
                result.sales += row.amount
                result.payments += 1
            } else {
                result.refunds -= row.amount
                result.reversals += 1
            }
        }
        return result
    }

    static func read(_ source:String, calendar:Calendar = .current) throws -> Self {
        // The mark of UTF-8 in front would stand before the quote of the first heading.
        let input=source.unicodeScalars.first=="\u{feff}" ? String(source.unicodeScalars.dropFirst()):source
        let first = input.prefix(while:{ !$0.isNewline })
        let separator: Character = first.contains(";") ? ";" : ","
        let rows = try csvRows(input,separator:separator)
        guard let head = rows.first else { throw LocalReadError.csv }
        // TARİH and PARA BİRİMİ are the same headings in capitals.
        let fields = head.fields.map { ShelfRules.ending($0.trimmingCharacters(in:.whitespacesAndNewlines)).replacingOccurrences(of:"_",with:" ") }
        guard let amount = fields.firstIndex(where:{ ["amount","tutar","total","gross","revenue"].contains($0) }) else {
            throw LocalReadError.csv
        }
        let currency = fields.firstIndex(where:{ ["currency","para birimi","döviz"].contains($0) })
        let date = fields.firstIndex(where:{ ["date","created","created (utc)","created at","timestamp","tarih"].contains($0) })
        var result = Self()
        let locale = Locale(identifier:"en_US_POSIX")
        let internet=ISO8601DateFormatter()
        let precise=ISO8601DateFormatter()
        precise.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        var local=Calendar(identifier:.gregorian)
        local.timeZone=calendar.timeZone
        // Only the chosen column can define the zone of an unqualified timestamp.
        var clock=local
        if let date,fields[date]=="created (utc)" {clock.timeZone = .gmt}
        // A program writes 0001-01-01 or 9999-12-31 where it has no date. Such a day would stretch the chart over hundreds of years.
        let real=(local.date(from:.init(year:1970)) ?? .distantPast)..<(local.date(from:.init(year:2101)) ?? .distantFuture)
        // 1,234 in this file can be 1234 or 1.234. Another amount such as 12,50
        // proves the sign, otherwise the line is reported and never guessed.
        let sign = separator == ";" ? "." : ","
        func matches(_ text:String,_ pattern:String)->Bool {text.range(of:pattern,options:.regularExpression) != nil}
        let proven = rows.dropFirst().contains {record in
            guard record.fields.indices.contains(amount) else{return false}
            return matches(record.fields[amount].trimmingCharacters(in:.whitespacesAndNewlines),
                           "^[+-]?(0|[0-9]{4,18})[\(sign)][0-9]{1,8}$|^[+-]?[0-9]{1,3}[\(sign)]([0-9]{1,2}|[0-9]{4,8})$")
        }
        let thousandths:Set<String> = ["BHD","IQD","JOD","KWD","LYD","OMR","TND"]
        for record in rows.dropFirst() {
            let row=record.fields
            func cell(_ i:Int?) -> String {
                guard let i, row.indices.contains(i) else { return "" }
                return row[i].trimmingCharacters(in:.whitespacesAndNewlines)
            }
            let written = cell(amount)
            let plain = written.replacingOccurrences(of:",",with:".")
            let code = cell(currency).uppercased()
            let unclear = !proven && !thousandths.contains(code) && matches(written,"^[+-]?[1-9][0-9]{0,2}[\(sign)][0-9]{3}$")
            let rawDate=cell(date)
            let day=rawDate.isEmpty ? nil:moment(rawDate,day:local,clock:clock) ?? internet.date(from:rawDate) ?? precise.date(from:rawDate)
            guard !unclear,rawDate.isEmpty || day != nil,row.count<=fields.count,plain.range(of:#"^[+-]?[0-9]{1,18}(\.[0-9]{1,8})?$"#,options:.regularExpression) != nil,
                  code.isEmpty || code.range(of:#"^[A-Z]{3}$"#,options:.regularExpression) != nil,
                  let number = Decimal(string:plain,locale:locale) else {
                if result.firstIssue==nil {
                    result.firstIssue=record.line
                    result.dateIssue = !rawDate.isEmpty && day==nil
                }
                result.skipped += 1
                continue
            }
            result.entries.append(Entry(date:day.flatMap{real.contains($0) ? $0:nil},currency:code.isEmpty ? "—" : code,amount:number))
        }
        guard !result.entries.isEmpty else {
            if let line=result.firstIssue {throw result.dateIssue ? LocalReadError.badDate(line):.badRow(line)}
            throw LocalReadError.values
        }
        return result
    }

    /// 2026-12-03 or 3.12.2026, alone or with 14:05 or 14:05:30 behind it. A day by itself is its first moment, which is
    /// one o’clock where the clocks change at midnight.
    private static func moment(_ text:String,day:Calendar,clock:Calendar)->Date? {
        func numbers(_ text:Substring,_ mark:Character)->[Int]? {
            let parts=text.split(separator:mark,omittingEmptySubsequences:false)
            guard parts.allSatisfy({(1...4).contains($0.count) && $0.allSatisfy{$0.isASCII && $0.isNumber}}) else{return nil}
            return parts.compactMap{Int($0)}
        }
        let halves=text.split(maxSplits:1,omittingEmptySubsequences:false) {$0==" " || $0=="T"}
        // The year has four digits and names its end, so 26-12-03 and 03.12.26 stay unread.
        let pointed=halves[0].contains("."),year=pointed ? halves[0].suffix(4):halves[0].prefix(4)
        guard year.allSatisfy(\.isNumber),var date=numbers(halves[0],pointed ? ".":"-"),date.count==3 else{return nil}
        if pointed {date.reverse()}
        var parts=DateComponents(year:date[0],month:date[1],day:date[2],hour:12),zone=day
        if halves.count==2 {
            guard let time=numbers(halves[1],":"),(2...3).contains(time.count),time[0]<24,time.dropFirst().allSatisfy({$0<60}) else{return nil}
            (parts.hour,parts.minute,parts.second)=(time[0],time[1],time.count==3 ? time[2]:0)
            zone=clock
        }
        guard let found=zone.date(from:parts) else{return nil}
        // 31 February would become a day in March. A time that the clocks leave out goes on with the next one of its day.
        let real=zone.dateComponents([.year,.month,.day],from:found)
        guard [real.year,real.month,real.day]==date else{return nil}
        return halves.count==2 ? found:zone.startOfDay(for:found)
    }

    private struct CSVRecord {
        var line:Int
        var fields:[String]
    }
    private static func csvRows(_ text:String,separator:Character)throws->[CSVRecord] {
        var rows=[CSVRecord](),row=[String](),field=""
        var line=1,start=1
        var closed=false
        var cells = 0
        var quoted = false
        var iterator = text.makeIterator()
        while let c=iterator.next() {
            if closed,c != separator,!c.isNewline {throw LocalReadError.badRow(start)}
            if c.isNewline {line += 1}
            if c == "\"" {
                if quoted {
                    var peek = iterator
                    if peek.next() == "\"" { field.append("\""); iterator = peek; continue }
                }
                if !quoted,!field.isEmpty {throw LocalReadError.badRow(start)}
                quoted.toggle()
                closed = !quoted
            } else if c == separator && !quoted {
                closed=false
                cells += 1
                guard cells <= 1_000_000, row.count < 255 else { throw LocalReadError.table }
                row.append(field)
                field = ""
            } else if c.isNewline && !quoted {
                row.append(field)
                if row.count > 1 || !field.isEmpty {
                    guard rows.count <= 100_000 else { throw LocalReadError.table }
                    rows.append(CSVRecord(line:start,fields:row))
                }
                closed=false
                start=line
                row = []
                field = ""
            } else { field.append(c) }
        }
        if !row.isEmpty || !field.isEmpty {
            guard rows.count <= 100_000 else { throw LocalReadError.table }
            row.append(field)
            rows.append(CSVRecord(line:start,fields:row))
        }
        if quoted {throw LocalReadError.badRow(start)}
        return rows
    }
}
