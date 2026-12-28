import XCTest
import Carbon
@testable import Desk

/// No running Finder, user files, consent prompts or IPC required.
final class FinderIconsTests: XCTestCase {
    private typealias D = NSAppleEventDescriptor

    private func list(_ values: D...) -> D {
        let d = D.list()
        for value in values { d.insert(value, at: 0) }
        return d
    }

    private func numbers(_ values: Int32...) -> D {
        let d = D.list()
        for value in values { d.insert(D(int32: value), at: 0) }
        return d
    }

    func testReadOnlyDesktopItemSpecifiers() throws {
        for (field, key) in [(FinderIcons.Field.bounds, UInt32(pBounds)), (.position, 0x64706F73)] {
            let event = try FinderIcons.event(for: field, target: .null())
            XCTAssertEqual(event.eventClass, AEEventClass(kAECoreSuite))
            XCTAssertEqual(event.eventID, AEEventID(kAEGetData))
            let property = try XCTUnwrap(event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)))
            XCTAssertEqual(property.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue, key)
            let all = try XCTUnwrap(property.forKeyword(AEKeyword(keyAEContainer)))
            XCTAssertEqual(all.forKeyword(AEKeyword(keyAEDesiredClass))?.typeCodeValue, UInt32(cObject))
            let ordinal = try XCTUnwrap(all.forKeyword(AEKeyword(keyAEKeyData)))
            XCTAssertEqual(ordinal.descriptorType, DescType(typeAbsoluteOrdinal))
            XCTAssertEqual(ordinal.data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }, UInt32(kAEAll))
            let desktop = try XCTUnwrap(all.forKeyword(AEKeyword(keyAEContainer)))
            XCTAssertEqual(desktop.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue, 0x6465736B)
        }
    }

    func testSignedQuickDrawAndListsUseOneGlobalTopLeftOrigin() throws {
        let rect = try XCTUnwrap(numbers(-400, -30, -300, 50).coerce(toDescriptorType: DescType(typeQDRectangle)))
        let values = list(rect, numbers(2000, 950, 2100, 1030))
        let boxes = try FinderIcons.snapshot(primaryTop: 900) { field in
            if field == .bounds { return values }
            return nil
        }
        XCTAssertEqual(boxes, [CGRect(x: -416, y: 808, width: 132, height: 122),
                               CGRect(x: 1984, y: -172, width: 132, height: 122)])
    }

    func testDesktopPositionFallbackHandlesIconSizeAndRightLabels() throws {
        let point = try XCTUnwrap(numbers(-120, 80).coerce(toDescriptorType: DescType(typeQDPoint)))
        let boxes = try FinderIcons.snapshot(primaryTop: 950) { field in
            switch field {
            case .bounds: return self.list(self.numbers(0, 0, 0, 0), .null())
            case .position: return self.list(point, self.numbers(300, 500))
            case .iconSize: return D(int32: 80)
            case .labelPosition: return D(enumCode: 0x6C726774)
            }
        }
        XCTAssertEqual(boxes, [CGRect(x: -160, y: 830, width: 224, height: 80),
                               CGRect(x: 260, y: 410, width: 224, height: 80)])
    }

    func testSquareBoundsReserveLabelBelowAndEmptyDesktopIsValid() throws {
        let boxes = try FinderIcons.snapshot(primaryTop: 800) {
            $0 == .bounds ? self.numbers(50, 100, 114, 164) : nil
        }
        XCTAssertEqual(boxes, [CGRect(x: 16, y: 594, width: 132, height: 106)])
        XCTAssertEqual(try FinderIcons.snapshot(primaryTop: 800) {
            XCTAssertTrue($0 == .bounds || $0 == .position)
            return D.list()
        }, [])
    }

    func testEmptyBoundsRecoverPositionsAndPartialDataSurvives() throws {
        let valid = try FinderIcons.geometry(primaryTop: 800) { field in
            if field == .bounds { return D.list() }
            if field == .position { return self.list(self.numbers(800, 200)) }
            throw FinderIcons.Issue.unavailable
        }
        XCTAssertFalse(valid.incomplete)
        XCTAssertTrue(valid.boxes.first?.contains(CGPoint(x:800,y:600)) == true)
        let partial = try FinderIcons.geometry(primaryTop: 800) { field in
            if field == .bounds { return self.list(self.numbers(30, 100, 110, 200), .null()) }
            if field == .position { return self.list(.null(), .null()) }
            throw FinderIcons.Issue.unavailable
        }
        XCTAssertTrue(partial.incomplete)
        XCTAssertEqual(partial.boxes,[CGRect(x:4,y:558,width:132,height:142)])
    }

    @MainActor func testDesktopDropUsesNewCoordinatesAndReservesLabelPerIcon() throws {
        let area=CGRect(x:0,y:95,width:3440,height:1315)
        let size=CGSize(width:352,height:352)
        let protection=IconProtection()
        protection.configureColumns(true,displays:[area])
        func move(_ x:Int32,_ y:Int32)throws {
            let snapshot=try FinderIcons.geometry(primaryTop:1440){field in
                switch field {
                case .position: return self.list(self.numbers(60,75),self.numbers(60,172),self.numbers(x,y))
                case .bounds: XCTFail("Eski görünüm sınırı istendi");return nil
                case .iconSize:return D(int32:64)
                case .labelPosition:return nil
                }
            }
            protection.accept(snapshot)
            XCTAssertTrue(protection.columns.isEmpty)
        }
        try move(57,291)
        let requested=CGPoint(x:142,y:1440-130-352)
        func allowed(_ p:CGPoint)throws -> CGPoint {
            try XCTUnwrap(FreePlacement(in:area,size:size,avoiding:protection.rects).nearest(to:p))
        }
        XCTAssertEqual(try allowed(requested),requested)
        try move(495,169)
        let corrected=try allowed(requested)
        let rectangle=CGRect(origin:corrected,size:size)
        XCTAssertEqual(rectangle.maxY,1440-169-32-42-16)
        XCTAssertEqual(rectangle.minX,requested.x)
        XCTAssertFalse(rectangle.intersects(protection.finderRects[2].insetBy(dx:-16,dy:-16)))
        XCTAssertEqual(try allowed(CGPoint(x:0,y:100)),CGPoint(x:0,y:100))
        try move(1100,700)
        XCTAssertEqual(try allowed(requested),requested)
        let over=CGPoint(x:950,y:600)
        XCTAssertNotEqual(try allowed(over),over)
    }

    func testMalformedRepliesAndErrorsNeverTurnIntoAnEmptyDesktop() throws {
        let broken = try XCTUnwrap(D(descriptorType: DescType(typeQDRectangle), data: Data([1,2])))
        XCTAssertThrowsError(try FinderIcons.snapshot(primaryTop: 900) { _ in broken })
        XCTAssertThrowsError(try FinderIcons.snapshot(primaryTop: 900) { _ in nil })
        XCTAssertThrowsError(try FinderIcons.snapshot(primaryTop: 900) { _ in
            self.list(D(double: .nan), D(int32: 1))
        })
        XCTAssertNil(try FinderIcons.value(errorCode: -1728, data: .null()))
        for (code, issue) in [(-1743, FinderIcons.Issue.denied), (-1744, .permission), (-1712, .unavailable)] {
            XCTAssertThrowsError(try FinderIcons.value(errorCode: code, data: .list())) {
                XCTAssertEqual($0 as? FinderIcons.Issue, issue)
            }
        }
    }
}
