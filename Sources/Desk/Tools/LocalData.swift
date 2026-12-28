import Foundation

enum LocalReadError: String, LocalizedError {
    case oversize = "En fazla 32 MB büyüklüğünde bir dosya seç."
    case format = "Dosya UTF-8 olarak okunamıyor."
    case csv = "CSV’de amount veya tutar sütunu gerekli. Tarih ve para birimi isteğe bağlı."
    case values = "Geçerli tutar bulunamadı."
    case table = "Daha küçük bir tablo seç. En fazla 100.000 kayıt, 256 sütun ve bir milyon ayraç desteklenir."
    var errorDescription: String? { rawValue }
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
        var net: Decimal { sales - refunds }
    }
    struct Entry {
        let date: Date?
        let currency: String
        let amount: Decimal
    }
    var entries = [Entry]()
    var skipped = 0
    var currencies: [String] { Set(entries.map(\.currency)).sorted() }

    func group(_ currency:String, period:Calendar.Component? = nil, now:Date = .now, calendar:Calendar = .current) -> Group {
        let window = period.flatMap { calendar.dateInterval(of:$0,for:now) }
        var result = Group()
        for row in entries where row.currency == currency {
            if let window {
                guard let date = row.date,window.contains(date) else { continue }
            }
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
        let fields = head.map { $0.replacingOccurrences(of:"\u{feff}",with:"").trimmingCharacters(in:.whitespacesAndNewlines)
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
        let internet = ISO8601DateFormatter()
        for row in rows.dropFirst() {
            func cell(_ i:Int?) -> String {
                guard let i, row.indices.contains(i) else { return "" }
                return row[i].trimmingCharacters(in:.whitespacesAndNewlines)
            }
            let source = cell(amount).replacingOccurrences(of:",",with:".")
            let code = cell(currency).uppercased()
            guard source.range(of:#"^[+-]?[0-9]{1,18}(\.[0-9]{1,8})?$"#,options:.regularExpression) != nil,
                  code.isEmpty || code.range(of:#"^[A-Z]{3}$"#,options:.regularExpression) != nil,
                  let number = Decimal(string:source,locale:locale) else {
                result.skipped += 1
                continue
            }
            let rawDate = cell(date)
            let day = rawDate.isEmpty ? nil : (internet.date(from:rawDate) ?? format.date(from:String(rawDate.prefix(10))))
            result.entries.append(Entry(date:day,currency:code.isEmpty ? "—" : code,amount:number))
        }
        guard !result.entries.isEmpty else { throw LocalReadError.values }
        return result
    }

    private static func csvRows(_ text:String, separator:Character) throws -> [[String]] {
        var rows = [[String]](), row = [String](), field = ""
        var cells = 0
        var quoted = false
        var iterator = text.makeIterator()
        while let c = iterator.next() {
            if c == "\"" {
                if quoted {
                    var peek = iterator
                    if peek.next() == "\"" { field.append("\""); iterator = peek; continue }
                }
                quoted.toggle()
            } else if c == separator && !quoted {
                cells += 1
                guard cells <= 1_000_000, row.count < 255 else { throw LocalReadError.table }
                row.append(field)
                field = ""
            } else if c.isNewline && !quoted {
                row.append(field)
                if row.count > 1 || !field.isEmpty {
                    guard rows.count <= 100_000 else { throw LocalReadError.table }
                    rows.append(row)
                }
                row = []
                field = ""
            } else { field.append(c) }
        }
        if !row.isEmpty || !field.isEmpty {
            guard rows.count <= 100_000 else { throw LocalReadError.table }
            row.append(field)
            rows.append(row)
        }
        return quoted ? [] : rows
    }
}
