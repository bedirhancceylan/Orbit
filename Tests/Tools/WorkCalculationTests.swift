import XCTest
@testable import Desk

final class WorkCalculationTests:XCTestCase {
    private let tr=OrbitFormat(choice:.turkish)
    private let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))

    func testTypedCharactersStandForTheKeysOfTheCard() throws {
        for (format,decimal) in [(tr,","),(en,".")] {
            let typed="12*3,5/2-4+1".map {WorkMath.key(for:$0,decimal:decimal)}
            XCTAssertEqual(typed.compactMap{$0}.joined(),"12×3\(decimal)5÷2−4+1")
            XCTAssertEqual(try WorkMath.evaluate(typed.compactMap{$0}.joined(),format:format),18,accuracy:1e-9)
        }
        XCTAssertEqual(["\r","\u{3}","=","\u{7F}"].map {WorkMath.key(for:$0,decimal:".")},["=","=","=","⌫"])
        for other in ["a"," ","\t","\u{1B}","\u{F702}"] as [Character] {XCTAssertNil(WorkMath.key(for:other,decimal:"."))}
    }

    func testPercentFollowsExpressionStructure() throws {
        let examples:[(String,Double)]=[
            ("200 + 10%",220),("200 − 10%",180),("200 × 10%",20),("200 ÷ 10%",2000),
            ("100 + 2 × 50%",101),("200 + 10% + 10%",242),("10%",0.1),
            ("200 + (5 + 5)%",220),("200 + (5 × 2)%",220),("200 - 5% × 2",199.9),
            ("100 - 50% + 10%",55),("200 + 10% / 2",200.05),("200 + (10%)",220)
        ]
        for format in [tr,en] {
            for (input,expected) in examples {
                XCTAssertEqual(try WorkMath.evaluate(input,format:format),expected,accuracy:1e-9,input)
            }
            for bad in ["10%%","(10%)%","3 ÷ 0","","2 +","1 2","NaN","inf","1e400","9 % %","2USD"] {
                XCTAssertThrowsError(try WorkMath.evaluate(bad,format:format),bad)
            }
        }
    }

    /// A result never loses a digit without saying so. Only one that is too long is cut, and its help says all of it.
    func testEveryDigitOfAResultIsSeen() {
        XCTAssertEqual(WorkCalculator.size("220"),28)
        for count in 1...25 {
            let size=WorkCalculator.size(String(repeating:"8",count:count)) ?? 0
            XCTAssertGreaterThanOrEqual(size,15)
            XCTAssertLessThanOrEqual(CGFloat(count)*size*0.64,240.001)
        }
        XCTAssertNil(WorkCalculator.size(String(repeating:"8",count:26)))
    }

    func testRegionalNumbersPreserveSeparators() throws {
        XCTAssertEqual(try WorkMath.number("1.234,50",format:tr),1234.5)
        XCTAssertEqual(try WorkMath.number("1,234.50",format:en),1234.5)
        XCTAssertEqual(try WorkMath.number("1.234",format:tr),1234)
        XCTAssertEqual(try WorkMath.number("1.234",format:en),1.234)
        XCTAssertEqual(try WorkMath.number("  −1.234.567,8  ",format:tr),-1234567.8)
        XCTAssertEqual(try WorkMath.number("+1,234,567.8",format:en),1234567.8)
        for value in ["1 2","12.34","1.234,","1234.567","1,23.000","1,234.50","₺12","10%","0.125","-0.250","00.500","007.500"] {
            XCTAssertThrowsError(try WorkMath.number(value,format:tr),value)
        }
        for value in ["12,34","1,234.","1,23,456","1,000,000,","1.2,00","1.234,50","$10","0,125","-0,250"] {
            XCTAssertThrowsError(try WorkMath.number(value,format:en),value)
        }
        let regional=OrbitFormat(choice:.system,languages:["en-US"],region:Locale(identifier:"tr_TR"))
        XCTAssertEqual(try WorkMath.number("1.234,50",format:regional),1234.5)
        XCTAssertEqual(WorkMath.render(1200,format:tr),"1.200")
        XCTAssertEqual(WorkMath.render(1200,format:en),"1,200")
        XCTAssertEqual(WorkMath.render(try WorkMath.result("0,1+0,2",format:tr),format:tr),"0,3")
    }

    /// A press on a key after = goes on from the result. What was rounded for the eye must not come along.
    func testACalculationGoesOnFromTheWholeResult() throws {
        for format in [tr,en] {
            func goes(_ first:String,_ then:String)throws->String {
                let result=try WorkMath.result(first,format:format)
                return WorkMath.render(try WorkMath.result(WorkMath.exact(result,format:format)+then,format:format),format:format,grouping:false)
            }
            for (first,then,expected) in [("1÷3","×3","1"),("2÷3","×3","2"),("10÷3","×3","10"),("100÷7","×7","100"),("-7÷3","×3","-7"),
                                          ("1000000000÷7","×7","1000000000"),("50000000÷3","×3","50000000"),("8÷2","+1","5")] {
                XCTAssertEqual(try goes(first,then),expected,first+then)
            }
            // A long integer part used to leave more digits than can be read again.
            for first in ["50000000÷3","1234567890÷7","3500000000÷12"] {
                XCTAssertNoThrow(try goes(first,"+1"),first)
            }
            XCTAssertEqual(WorkMath.render(try WorkMath.result("1000000000÷7×7",format:format),format:format,grouping:false),"1000000000")
        }
        XCTAssertEqual(WorkMath.exact(try WorkMath.result("1÷4",format:tr),format:tr),"0,25")
        XCTAssertEqual(WorkMath.exact(try WorkMath.result("1÷4",format:en),format:en),"0.25")
        let most="340282366920938463463374607431768211455"
        XCTAssertEqual(WorkMath.exact(try WorkMath.number(most,format:en),format:en),most)
        for long in ["340282366920938463463374607431768211456","1"+most] {XCTAssertThrowsError(try WorkMath.number(long,format:en),long)}
    }

    func testReviewUsesPhysicalRowsAndNeverTotalsUnresolvedInputs() throws {
        var draft=try WorkColumnDraft("10\n20\nhatalı\n30",format:tr)
        XCTAssertEqual(draft.unresolved,1)
        XCTAssertNil(draft.total)
        draft.exclude(3)
        XCTAssertEqual(draft.total,60)
        XCTAssertEqual(draft.remaining.count,3)
        draft.exclude(3)
        XCTAssertNil(draft.total)
        draft.edit(3,text:"5")
        XCTAssertEqual(draft.total,65)
        XCTAssertEqual(draft.rows.map(\.id),[1,2,3,4])
        let trDraft=try WorkColumnDraft("1.234,50\r\n \r\n−34,50\r\n",format:tr)
        XCTAssertEqual(trDraft.blanks,1)
        XCTAssertEqual(trDraft.rows.map(\.id),[1,3])
        XCTAssertEqual(trDraft.total,1200)
        XCTAssertEqual(try WorkColumnDraft("1,234.50\n-34.50",format:en).total,1200)
        XCTAssertNil(try WorkColumnDraft("1 2\n10+3",format:en).total)
        XCTAssertNil(try WorkColumnDraft("\n  \n",format:tr).total)
        XCTAssertEqual(try WorkColumnDraft("0.125\n2",format:tr).unresolved,1,"Asked about and not added as 125")
        var none=try WorkColumnDraft("hatalı",format:tr)
        none.exclude(1)
        XCTAssertNil(none.total)
        XCTAssertThrowsError(try WorkColumnDraft(String(repeating:"1\n",count:2001),format:tr))
    }

    func testConversionUsesRawMagnitude() throws {
        let units=WorkUnit.sets[0].1
        let original=Double(1)
        let feet=units[0].convert(original,to:units[1])
        XCTAssertEqual(WorkConversion(feet,format:tr)?.short,"≈ 3,281")
        XCTAssertEqual(WorkConversion(feet,format:en)?.short,"≈ 3.281")
        var value=original
        for _ in 0..<10 {
            value=units[1].convert(units[0].convert(value,to:units[1]),to:units[0])
        }
        XCTAssertEqual(value,original,accuracy:1e-14)
        // Celsius, Fahrenheit and Kelvin keep whole and typed values in both directions.
        let degrees=WorkUnit.sets[2].1
        func shown(_ value:Double,_ from:Int,_ to:Int)->String? {
            WorkConversion(WorkUnit.degrees(degrees[from].convert(value,to:degrees[to])),format:en)?.full
        }
        XCTAssertEqual(shown(0,0,1),"32")
        XCTAssertEqual(shown(32,1,0),"0")
        XCTAssertEqual(shown(-20,0,1),"-4")
        XCTAssertEqual(shown(200,0,1),"392")
        XCTAssertEqual(shown(0.1,2,2),"0.1")
        XCTAssertEqual(shown(-17.7777777777778,0,1),"0","A hair below zero is zero and has no sign")
        for value in stride(from:-100.0,through:400,by:1) {
            XCTAssertEqual(shown(value,1,1),WorkConversion(value,format:en)?.full)
        }
        XCTAssertNil(WorkConversion(.infinity,format:tr))
        XCTAssertEqual(WorkConversion(32,format:en)?.short,"32")
    }

    /// The sign says that digits are left out. A Double that is a hair off its whole number leaves out none.
    func testOnlyAResultWithMoreDigitsIsAboutRight() {
        func shown(_ value:Double,_ from:String,_ to:String)->String? {
            for (_,units) in WorkUnit.sets {
                if let a=units.first(where:{$0.name==from}),let b=units.first(where:{$0.name==to}) {
                    return WorkConversion(a.convert(value,to:b),format:en)?.short
                }
            }
            return nil
        }
        XCTAssertEqual(shown(1,"mil","inç"),"63360")
        XCTAssertEqual(shown(7,"mil","ft"),"36960")
        XCTAssertEqual(shown(7,"%","ppm"),"70000")
        XCTAssertEqual(shown(10,"%","ppm"),"100000")
        XCTAssertEqual(shown(1,"mm","km"),"1E-6")
        XCTAssertEqual(shown(1,"m","ft"),"≈ 3.281")
        XCTAssertEqual(shown(1,"m","mil"),"≈ 6.21371E-4")
        XCTAssertEqual(WorkConversion(1234567890123456,format:en)?.short,"≈ 1.23457E15")
        XCTAssertEqual(WorkConversion(2e13,format:en)?.short,"2E13")
    }

    /// The sentence carries every digit, and a number that cannot be read says what to do.
    @MainActor func testTheConverterSaysTheWholeResult() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let metre=WorkUnit.sets[0].1[0],foot=WorkUnit.sets[0].1[1],gallon=WorkUnit.sets[5].1
        OrbitLanguage.english=false
        XCTAssertEqual(WorkConverter.sentence("1",metre,WorkConversion(metre.convert(1,to:foot),format:tr),foot),"1 m = 3,28083989501312 ft")
        XCTAssertEqual(WorkConverter.sentence("12a",metre,nil,foot),"Geçerli bir sayı yaz.")
        XCTAssertEqual(WorkConverter.plate(WorkUnit.sets[0].1),84)
        XCTAssertEqual(WorkConverter.plate(gallon),118)
        OrbitLanguage.english=true
        XCTAssertEqual(WorkConverter.sentence("x",metre,nil,foot),"Enter a valid number.")
        // A short unit reads well after one and after many.
        let day=WorkUnit.sets[6].1[3],week=WorkUnit.sets[6].1[4]
        XCTAssertEqual(WorkConverter.sentence("7",day,WorkConversion(day.convert(7,to:week),format:en),week),"7 d = 1 wk")
    }

    func testALongNumberAsksForASmallerSizeAndStaysReadable() {
        for room in [CGFloat(160),194] {
            let sizes=(1...30).map {WorkConverter.size(String(repeating:"8",count:$0),room:room)}
            XCTAssertEqual(sizes,sizes.sorted(by:>))
            XCTAssertEqual(sizes[0],44)
            XCTAssertEqual(sizes[29],17)
            for (n,size) in sizes.enumerated() where size>17 {XCTAssertLessThanOrEqual(CGFloat(n+1)*size*0.62,room+0.001)}
        }
        XCTAssertEqual(WorkConverter.size("",room:194),44)
        // The number that is typed never outgrows the result.
        for count in 1...30 {
            let text=String(repeating:"8",count:count)
            XCTAssertLessThanOrEqual(WorkConverter.size(text,room:186,most:28),WorkConverter.size(text,room:186))
        }
    }

    /// Two lines that change places never jump, also when somebody swaps them again on the way.
    func testSwappedLinesGoAroundEachOther() {
        let way:CGFloat=94
        for line in [way,-way] {
            XCTAssertEqual(WorkTurn.offset(0,way:line).height,0,accuracy:1e-9)
            XCTAssertEqual(WorkTurn.offset(0,way:line).width,0,accuracy:1e-9)
            XCTAssertEqual(WorkTurn.offset(1,way:line).height,line,accuracy:1e-9,"It starts at the place of the other line")
        }
        for left in stride(from:0.0,through:1,by:0.1) {
            // The lower line becomes the upper one. Its place on the card stays the same.
            let before=WorkTurn.offset(left,way:-way),after=WorkTurn.offset(left+1,way:way)
            XCTAssertEqual(way+before.height,after.height,accuracy:1e-9)
            XCTAssertEqual(before.width,after.width,accuracy:1e-9)
        }
    }
}
