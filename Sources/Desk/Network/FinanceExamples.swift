import Foundation

/// Fictional catalog values. These never become a saved quote, a query or a provider.
enum FinanceExamples {
    static let day="2026-12-18"
    static let midnight=SourceFormatting.day(day)!
    static let usd=1.1389, gbp=0.8552, chf=0.9284
    static let amount=2.50
    static let rates=["EUR":1.0,"USD":usd,"GBP":gbp,"CHF":chf]

    static var currency:Reading {
        Reading(headline:"1 EUR",sub:day,symbol:"eurosign.circle",rates:rates)
    }

    static func unitRate(_ format:OrbitFormat)->String {
        "1 EUR = "+format.number(usd,digits:4)+" USD"
    }

    static let stock=Series(code:"EX",previous:23,closeHour:16,minutes:30,
        prices:[22.90,23.14,23.09,23.50,23.30,23.96,nil,nil,23.62,23.85,23.56,24.02,24.20])
    static let crypto=Series(code:"EX-USD",previous:24,closeHour:18,minutes:60,
        prices:[24.00,23.96,24.15,24.22,23.83,24.02,24.44,24.35,24.72,24.97,24.85,24.74,
                24.48,24.62,24.82,24.97,24.71,24.66,25.08,25.75,25.63,25.47,25.91,26.11,26.40])

    struct Series {
        let code:String
        let previous:Double
        let ticks:[PriceSample]
        var price:Double {ticks.last!.price}
        var change:Double {(price/previous-1)*100}
        var close:Date {ticks.last!.date!}
        var isCrypto:Bool {code=="EX-USD"}

        fileprivate init(code:String,previous:Double,closeHour:Int,minutes:Int,prices:[Double?]) {
            self.code=code
            self.previous=previous
            let last=FinanceExamples.midnight.addingTimeInterval(Double(closeHour*3600))
            var segment=0
            ticks=prices.enumerated().compactMap {i,price in
                guard let price else {segment+=1;return nil}
                let date=last.addingTimeInterval(Double((i-prices.count+1)*minutes*60))
                return PriceSample(id:i,segment:segment,price:price,date:date)
            }
        }

        func personalPrice(_ format:OrbitFormat)->String {
            let number=format.number(price,digits:2)
            return format.english ? "USD "+number:number+" USD"
        }

        var reading:Reading {
            var result=Reading.localized("arrow.up.right") { format in
                let delta="+"+format.percent(change,digits:2)
                let period=isCrypto ? format.duration(minutes:1440):"USD"
                return SourceText(headline:format.number(price,digits:2),sub:code+" · "+period+" · "+delta)
            }
            result.ticks=ticks
            result.curve=ticks.map(\.price)
            result.marketChange=change
            result.marketZone = .gmt
            result.marketTime=close
            result.previousPrice=previous
            if isCrypto {result.comparisonTime=ticks.first?.date}
            return result
        }
    }
}
