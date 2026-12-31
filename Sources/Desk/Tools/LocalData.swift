import Foundation

enum LocalReadError:LocalizedError {
    case oversize,format,csv,values,table,badRow(Int)
    var errorDescription:String? {
        switch self {
        case .oversize:return orbitText("En fazla 32 MB büyüklüğünde bir dosya seç.","Choose a file up to 32 MB.")
        case .format:return orbitText("UTF-8 dosyası seç.","Choose a UTF-8 file.")
        case .csv:return orbitText("Satır 1 · Tutar sütunu eksik.","Line 1 · Missing amount column.")
        case .values:return orbitText("Geçerli tutar bulunamadı.","No valid amount found.")
        case .table:return orbitText("Tablo çok büyük. Daha küçük bir dosya seç.","Table too large. Choose a smaller file.")
        case .badRow(let line):return orbitText("Hatalı satır","Invalid line")+" \(line)"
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

    static func read(_ input:String, calendar:Calendar = .current) throws -> Self {
        let first = input.prefix(while:{ !$0.isNewline })
        let separator: Character = first.contains(";") ? ";" : ","
        let rows = try csvRows(input,separator:separator)
        guard let head = rows.first else { throw LocalReadError.csv }
        let fields = head.fields.map { $0.replacingOccurrences(of:"\u{feff}",with:"").trimmingCharacters(in:.whitespacesAndNewlines)
            .lowercased().replacingOccurrences(of:"_",with:" ") }
        guard let amount = fields.firstIndex(where:{ ["amount","tutar","total","gross","revenue"].contains($0) }) else {
            throw LocalReadError.csv
        }
        let currency = fields.firstIndex(where:{ ["currency","para birimi","döviz"].contains($0) })
        let date = fields.firstIndex(where:{ ["date","created","created (utc)","created at","timestamp","tarih"].contains($0) })
        var result = Self()
        let locale = Locale(identifier:"en_US_POSIX")
        let format = DateFormatter()
        format.locale = locale
        format.calendar = Calendar(identifier:.gregorian)
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy-MM-dd"
        let internet=ISO8601DateFormatter()
        let precise=ISO8601DateFormatter()
        precise.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        let timestamp=DateFormatter()
        timestamp.locale=locale
        timestamp.calendar=format.calendar
        // Only the chosen column can define the zone of an unqualified timestamp.
        let usesUTC=date.map {fields[$0]=="created (utc)"} ?? false
        timestamp.timeZone=usesUTC ? .gmt:calendar.timeZone
        timestamp.dateFormat="yyyy-MM-dd HH:mm:ss"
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
            let source = written.replacingOccurrences(of:",",with:".")
            let code = cell(currency).uppercased()
            let unclear = !proven && !thousandths.contains(code) && matches(written,"^[+-]?[1-9][0-9]{0,2}[\(sign)][0-9]{3}$")
            let rawDate=cell(date)
            let day=rawDate.isEmpty ? nil:internet.date(from:rawDate) ?? precise.date(from:rawDate)
                ?? (rawDate.count==10 ? format.date(from:rawDate):timestamp.date(from:rawDate))
            guard !unclear,rawDate.isEmpty || day != nil,row.count<=fields.count,source.range(of:#"^[+-]?[0-9]{1,18}(\.[0-9]{1,8})?$"#,options:.regularExpression) != nil,
                  code.isEmpty || code.range(of:#"^[A-Z]{3}$"#,options:.regularExpression) != nil,
                  let number = Decimal(string:source,locale:locale) else {
                if result.firstIssue==nil {result.firstIssue=record.line}
                result.skipped += 1
                continue
            }
            result.entries.append(Entry(date:day,currency:code.isEmpty ? "—" : code,amount:number))
        }
        guard !result.entries.isEmpty else {
            if let line=result.firstIssue {throw LocalReadError.badRow(line)}
            throw LocalReadError.values
        }
        return result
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
