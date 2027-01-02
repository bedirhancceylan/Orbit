import SwiftUI
import AppKit

enum WorkMath {
    enum MathError:Error,Equatable {
        case invalid,zero,range
        var title:String {
            switch self {
            case .invalid:return orbitText("Geçersiz işlem","Invalid expression")
            case .zero:return orbitText("Sıfıra bölünemez","Can’t divide by zero")
            case .range:return orbitText("Sayı sınırı aşıldı","Number out of range")
            }
        }
    }

    static func evaluate(_ input:String,format:OrbitFormat = .current)throws->Double {
        let decimal:Decimal
        if input.contains(where:\.isNewline) {
            guard let total=try WorkColumnDraft(input,format:format).total else{throw MathError.invalid}
            decimal=total
        } else {decimal=try result(input,format:format)}
        return NSDecimalNumber(decimal:decimal).doubleValue
    }

    static func result(_ input:String,format:OrbitFormat)throws->Decimal {
        guard input.utf8.count<=4096 else{throw MathError.range}
        var parser=Parser(input,format:format)
        let answer=try parser.sum()
        parser.skipSpaces()
        guard parser.head==nil else{throw MathError.invalid}
        return answer.value
    }

    static func number(_ input:String,format:OrbitFormat)throws->Decimal {
        guard input.utf8.count<=1024 else{throw MathError.range}
        var parser=Parser(input,format:format)
        parser.skipSpaces()
        let negative=parser.take("-")
        if !negative {_=parser.take("+")}
        let result=try parser.number()
        parser.skipSpaces()
        guard parser.head==nil else{throw MathError.invalid}
        return negative ? -result:result
    }

    static func render(_ number:Decimal,format:OrbitFormat = .current,grouping:Bool=true)->String {
        guard !number.isNaN else{return "—"}
        // A Decimal holds 38 digits and the last ones carry what its steps rounded away. 34 of them leave that out, so
        // seven times one seventh of a thousand million is a whole number again.
        var whole=Decimal(),source=number
        NSDecimalRound(&whole,&source,0,.down)
        let room=34-NSDecimalNumber(decimal:whole.magnitude).stringValue.count
        let value=number.formatted(.number.locale(format.numberLocale).grouping(grouping ? .automatic:.never)
            .precision(.fractionLength(0...min(32,max(0,room)))))
        if number != 0 && !value.contains(where:{$0.isNumber && $0.wholeNumberValue != 0}) {
            return NSDecimalNumber(decimal:number).stringValue.replacingOccurrences(of:".",with:format.numberLocale.decimalSeparator ?? ".")
        }
        return value
    }

    /// A result with every digit, for a calculation that goes on from it. Three times the rounded third that the card
    /// shows would not be one.
    static func exact(_ number:Decimal,format:OrbitFormat = .current)->String {
        NSDecimalNumber(decimal:number).stringValue.replacingOccurrences(of:".",with:format.numberLocale.decimalSeparator ?? ".")
    }

    /// The key of the card that a typed character stands for.
    static func key(for typed:Character,decimal:String)->String? {
        switch typed {
        case "0"..."9","+","%","±","÷","×","−","=":return String(typed)
        case "-":return "−"
        case "*","x","X":return "×"
        case "/",":":return "÷"
        case ".",",":return decimal
        // Return, Enter on the number pad, and the two codes of Delete.
        case "\r","\n","\u{3}":return "="
        case "\u{7F}","\u{8}":return "⌫"
        default:return nil
        }
    }

    /// Keep the syntactic role of a trailing percentage. Multiplication or
    /// division consumes that role; a bare percentage scales the subtotal.
    private struct Term {
        var value:Decimal
        var percentage=false
    }
    private struct Parser {
        let chars:[Character]
        let decimal:Character
        let group:Character?
        var pos=0,depth=0
        var head:Character? {pos<chars.count ? chars[pos]:nil}
        init(_ input:String,format:OrbitFormat) {
            chars=Array(input.replacingOccurrences(of:"×",with:"*")
                .replacingOccurrences(of:"÷",with:"/").replacingOccurrences(of:"−",with:"-"))
            decimal=format.numberLocale.decimalSeparator?.first ?? "."
            group=format.numberLocale.groupingSeparator?.first
        }
        mutating func skipSpaces() {while head?.isWhitespace==true {pos+=1}}
        mutating func take(_ ch:Character)->Bool {
            guard head==ch else{return false}
            pos+=1
            return true
        }
        mutating func digits()->String {
            let start=pos
            while let c=head,c.isASCII && c.isNumber {pos+=1}
            return String(chars[start..<pos])
        }
        mutating func number()throws->Decimal {
            var normalized=digits()
            if let group,head==group {
                let initial=normalized.count
                while head==group {
                    if group.isWhitespace && (pos+1==chars.count || !chars[pos+1].isNumber) {break}
                    // No grouped number begins with a zero. 0.125 was meant with the other decimal separator, not as 125.
                    guard (1...3).contains(initial),normalized.first != "0" else{throw MathError.invalid}
                    pos+=1
                    let part=digits()
                    guard part.count==3 else{throw MathError.invalid}
                    normalized+=part
                }
            }
            if take(decimal) {
                let fraction=digits()
                guard !fraction.isEmpty else{throw MathError.invalid}
                normalized=(normalized.isEmpty ? "0":normalized)+"."+fraction
            }
            guard !normalized.isEmpty else{throw MathError.invalid}
            // 128 bits hold every number of 38 digits, and those of 39 up to this one. A result can have 39.
            let held=String(normalized.filter(\.isNumber).drop{$0=="0"})
            guard held.count<39 || held.count==39 && held<="340282366920938463463374607431768211455" else{throw MathError.range}
            if take("e") || take("E") {
                let minus=take("-")
                if !minus {_=take("+")}
                let exponent=digits()
                guard let n=Int(exponent),n<=127 else{throw MathError.invalid}
                normalized+="e"+(minus ? "-":"")+exponent
            }
            guard let value=Decimal(string:normalized,locale:Locale(identifier:"en_US_POSIX")),!value.isNaN else{throw MathError.range}
            return value
        }
        mutating func atom()throws->Term {
            skipSpaces()
            let negative=take("-")
            if !negative {_=take("+")}
            skipSpaces()
            var term:Term
            if take("(") {
                term=try sum()
                skipSpaces()
                guard take(")") else{throw MathError.invalid}
            } else {term=Term(value:try number())}
            skipSpaces()
            if take("%") {
                guard !term.percentage else{throw MathError.invalid}
                term.value/=100
                term.percentage=true
            }
            if negative {term.value = -term.value}
            guard !term.value.isNaN else{throw MathError.range}
            skipSpaces()
            return term
        }
        mutating func product()throws->Term {
            var result=try atom()
            while head=="*" || head=="/" {
                let multiply=head=="*"
                pos+=1
                let next=try atom()
                if !multiply && next.value==0 {throw MathError.zero}
                let value=multiply ? result.value*next.value:result.value/next.value
                guard !value.isNaN else{throw MathError.range}
                result=Term(value:value)
            }
            return result
        }
        mutating func sum()throws->Term {
            depth+=1
            guard depth<=32 else{throw MathError.range}
            defer {depth-=1}
            var result=try product()
            while head=="+" || head=="-" {
                let add=head=="+"
                pos+=1
                let next=try product()
                let amount=next.percentage ? result.value*next.value:next.value
                let value=add ? result.value+amount:result.value-amount
                guard !value.isNaN else{throw MathError.range}
                result=Term(value:value)
            }
            return result
        }
    }
}

struct WorkColumnDraft {
    struct Row:Identifiable {
        let id:Int
        var text:String
        var value:Decimal?
        var excluded=false
    }
    let format:OrbitFormat
    let blanks:Int
    private(set) var rows:[Row]

    init(_ source:String,format:OrbitFormat)throws {
        guard source.utf8.count<=128*1024 else{throw WorkMath.MathError.range}
        self.format=format
        var rows=[Row](),blanks=0
        var lines=source.split(omittingEmptySubsequences:false,whereSeparator:\.isNewline)
        if lines.last?.isEmpty==true {lines.removeLast()}
        guard lines.count<=2000 else{throw WorkMath.MathError.range}
        for (offset,line) in lines.enumerated() {
            if line.allSatisfy(\.isWhitespace) {blanks+=1;continue}
            let text=String(line)
            let value=try? WorkMath.number(text,format:format)
            rows.append(Row(id:offset+1,text:text,value:value))
        }
        self.rows=rows
        self.blanks=blanks
    }

    var remaining:[Row] {rows.filter{!$0.excluded}}
    var unresolved:Int {remaining.filter{$0.value==nil}.count}
    var total:Decimal? {
        var sum=Decimal.zero,count=0
        for row in rows where !row.excluded {
            guard let amount=row.value else{return nil}
            var lhs=sum,rhs=amount
            guard NSDecimalAdd(&sum,&lhs,&rhs,.plain) == .noError else{return nil}
            count+=1
        }
        return count==0 ? nil:sum
    }
    mutating func edit(_ id:Int,text:String) {
        guard let index=rows.firstIndex(where:{$0.id==id}) else{return}
        rows[index].text=text
        rows[index].value=try? WorkMath.number(text,format:format)
        rows[index].excluded=false
    }
    mutating func exclude(_ id:Int) {
        guard let index=rows.firstIndex(where:{$0.id==id}) else{return}
        rows[index].excluded.toggle()
    }
    var summary:String {
        let active=remaining.count
        let excluded=rows.count-active
        let read=active-unresolved
        if unresolved>0 {
            return orbitText("\(active) satırdan \(read) satır okundu","\(read) of \(active) rows read")
        }
        let count=orbitText("\(active) satır",active==1 ? "1 row":"\(active) rows")
        if excluded>0 {return count+orbitText(" · \(excluded) hariç"," · \(excluded) excluded")}
        return count
    }
}
