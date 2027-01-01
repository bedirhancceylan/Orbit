import XCTest
@testable import Desk

final class RainScaleTests:XCTestCase {
    func testADrizzleStaysSmallAndAStormFillsTheColumn() {
        XCTAssertEqual(RainScale.blocks(nil),0)
        XCTAssertEqual(RainScale.blocks(0),0)
        XCTAssertEqual(RainScale.blocks(-1),0)
        XCTAssertEqual(RainScale.blocks(0.1),1,"Small rain stays visible")
        XCTAssertEqual(RainScale.blocks(62),RainScale.most)
        XCTAssertEqual(RainScale.blocks(1000),9)
    }

    func testThePartsBeginAtTheNamedAmounts() {
        for (mm,blocks,part) in [(2.4,3,RainScale.Strength.light),(2.5,4,.moderate),(5,5,.moderate),(7.5,6,.moderate),
                                 (9.9,6,.moderate),(10,7,.heavy),(30,8,.heavy),(49.9,9,.heavy),(50,9,.heavy)] {
            XCTAssertEqual(RainScale.blocks(mm),blocks,"\(mm)")
            XCTAssertEqual(RainScale.strength(mm),part,"\(mm)")
        }
        XCTAssertNil(RainScale.strength(0))
        XCTAssertNil(RainScale.strength(nil))
    }

    func testMoreRainIsNeverLowerAndTheRestOfTheDayDoesNotMatter() {
        let counts=(1...700).map {RainScale.blocks(Double($0)/10)}
        XCTAssertEqual(counts,counts.sorted())
        XCTAssertEqual(Set(counts),Set(1...9),"Every block has its amounts")
        XCTAssertEqual(ForecastExamples.weather.hourlyRain.map {RainScale.blocks($0.mm)},[0,0,0,1,2,3,4,3,2,1,1])
    }

    func testColumnsNamesAndLinesShareTheirPlaces() {
        for hours in [1,5,11] {
            for hour in 0..<hours {
                let low=RainScale.block(0,column:hour,of:hours),high=RainScale.block(8,column:hour,of:hours)
                XCTAssertEqual(low.midX,RainScale.center(hour,of:hours),accuracy:0.001)
                XCTAssertGreaterThanOrEqual(low.minX,RainScale.left)
                XCTAssertLessThan(low.maxX,RainScale.names)
                XCTAssertGreaterThanOrEqual(high.minY,58)
                XCTAssertLessThanOrEqual(low.maxY,126)
            }
        }
        for part in RainScale.Strength.allCases {
            let first=RainScale.block(part.rawValue*3,column:0,of:11),last=RainScale.block(part.rawValue*3+2,column:0,of:11)
            XCTAssertEqual(RainScale.middle(part),(first.maxY+last.minY)/2,accuracy:0.001)
            XCTAssertLessThan(RainScale.border(part),last.minY)
        }
    }

    func testTheNamesExistInBothLanguages() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.english=false
        XCTAssertEqual(RainScale.Strength.allCases.map(\.name),["Hafif","Orta","Kuvvetli"])
        OrbitLanguage.english=true
        XCTAssertEqual(RainScale.Strength.allCases.map(\.name),["Light","Moderate","Heavy"])
    }
}
