import XCTest
import Carbon
import Combine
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

    @MainActor func testStabilityUsesGeometryNotEnumerationOrderOrFallbackColumns() {
        let model=IconProtection()
        let left=CGRect(x:-1670.5,y:410,width:132,height:106)
        let right=CGRect(x:970,y:-240.5,width:132,height:106)
        let cells=[left,left,right] // Two items in a Finder stack.
        let protected=cells.map{$0.insetBy(dx:-10,dy:-10)}
        model.configureColumns(true,displays:[CGRect(x:0,y:0,width:1500,height:960)])
        XCTAssertFalse(model.columns.isEmpty)
        XCTAssertNil(model.stableRects)
        model.accept(.init(boxes:[right,left,left],incomplete:false),at:0)
        XCTAssertEqual(model.rects,protected)
        XCTAssertNil(model.stableRects)
        var publishes=0
        let subscription=model.$rects.dropFirst().sink{_ in publishes+=1}
        defer {subscription.cancel()}
        // A second request begun immediately, but delivered late, is not proof.
        model.receive(.success(.init(boxes:cells,incomplete:false)),
                      from:model.observation(at:0.01),at:0.6)
        XCTAssertNil(model.stableRects)
        model.accept(.init(boxes:[left,right,left],incomplete:false),at:1.2)
        XCTAssertEqual(model.stableRects,protected)
        for i in 2...100 {
            model.accept(.init(boxes:i.isMultiple(of:2) ? cells:[right,left,left],incomplete:false),at:Double(i))
        }
        XCTAssertEqual(publishes,0)
        XCTAssertEqual(model.stableRects,protected)
        model.accept(.init(boxes:[left],incomplete:true),at:101)
        XCTAssertTrue(model.rects.contains(protected[0]))
        XCTAssertFalse(model.columns.isEmpty)
        XCTAssertNil(model.stableRects)
        model.accept(.init(boxes:cells,incomplete:false),at:102)
        XCTAssertNil(model.stableRects)
        model.accept(.init(boxes:cells,incomplete:false),at:103)
        XCTAssertEqual(model.stableRects,protected)
    }

    @MainActor func testDropInvalidatesInFlightReadAndRequiresConsecutivePostReleaseSamples() {
        let model=IconProtection()
        let a=FinderIcons.Snapshot(boxes:[CGRect(x:20,y:20,width:132,height:106)],incomplete:false)
        let b=FinderIcons.Snapshot(boxes:[CGRect(x:300,y:20,width:132,height:106)],incomplete:false)
        model.accept(a,at:0)
        let before=model.observation(at:1)
        model.finderDrop()
        model.accept(b,at:2)
        model.receive(.success(a),from:before,at:2.5)
        XCTAssertEqual(model.finderRects,b.boxes)
        XCTAssertNil(model.stableRects)
        model.receive(.success(b),from:model.observation(at:3,stationary:false),at:3.1)
        XCTAssertNil(model.stableRects)
        model.accept(b,at:4)
        XCTAssertNil(model.stableRects)
        model.receive(.success(b),from:model.observation(at:5),at:5.1,stationary:false)
        XCTAssertNil(model.stableRects)
        for i in 6...55 {
            model.accept(i.isMultiple(of:2) ? a:b,at:Double(i))
            XCTAssertNil(model.stableRects)
        }
        model.accept(b,at:56)
        XCTAssertEqual(model.stableRects,model.rects)
        let oldScreen=model.observation(at:57)
        model.displayChanged()
        model.receive(.success(a),from:oldScreen,at:57.5)
        XCTAssertNil(model.stableRects)
        model.accept(b,at:58)
        XCTAssertNil(model.stableRects)
        model.receive(.success(b),from:model.observation(at:59),at:62)
        XCTAssertNil(model.stableRects)
    }

    @MainActor func testEmptyRequiresAdditionalConfirmationAndErrorsBreakTheSequence() {
        let model=IconProtection()
        let empty=FinderIcons.Snapshot(boxes:[],incomplete:false)
        let one=FinderIcons.Snapshot(boxes:[CGRect(x:0,y:0,width:132,height:106)],incomplete:false)
        model.accept(one,at:0)
        model.accept(one,at:1)
        XCTAssertNotNil(model.stableRects)
        model.accept(empty,at:2)
        model.accept(empty,at:3)
        XCTAssertNil(model.stableRects)
        model.receive(.failure(.unavailable),from:model.observation(at:4),at:4.1)
        model.accept(empty,at:5)
        model.accept(empty,at:6)
        XCTAssertNil(model.stableRects)
        model.accept(empty,at:7)
        XCTAssertEqual(model.stableRects,[])
        model.accept(one,at:8)
        model.receive(.failure(.unavailable),from:model.observation(at:9),at:9.1)
        XCTAssertEqual(model.finderRects,one.boxes)
        XCTAssertNil(model.stableRects)
        model.accept(one,at:10)
        XCTAssertNil(model.stableRects)
        let pending=model.observation(at:11)
        model.receive(.failure(.denied),from:model.observation(at:11.1),at:11.2)
        model.receive(.success(one),from:pending,at:11.5)
        XCTAssertEqual(model.state,.failed(.denied))
        XCTAssertTrue(model.finderRects.isEmpty)
        XCTAssertNil(model.stableRects)
    }

    @MainActor func testUncertainFinderPropertiesCannotAuthorizeMovement() throws {
        let model=IconProtection()
        func sample(size:Int32,label:UInt32) throws -> FinderIcons.Snapshot {
            try FinderIcons.geometry(primaryTop:900) { field in
                switch field {
                case .position:return self.numbers(320,140)
                case .bounds:return nil
                case .iconSize:return D(int32:size)
                case .labelPosition:return D(enumCode:label)
                }
            }
        }
        let small=try sample(size:64,label:0x6c626f74)
        let large=try sample(size:128,label:0x6c726774)
        XCTAssertFalse(small.estimated)
        XCTAssertFalse(large.estimated)
        model.accept(small,at:0)
        model.accept(large,at:1)
        XCTAssertNil(model.stableRects)
        model.accept(large,at:2)
        XCTAssertEqual(model.stableRects,[CGRect(x:246,y:686,width:292,height:148)])
        let fallback=try FinderIcons.geometry(primaryTop:900) { field in
            field == .bounds ? self.numbers(100,100,164,164):nil
        }
        let uncertainEmpty=try FinderIcons.geometry(primaryTop:900) {field in
            field == .position ? D.list():nil
        }
        for snapshot in [fallback,uncertainEmpty,try sample(size:0,label:0x6c626f74),try sample(size:64,label:0)] {
            XCTAssertTrue(snapshot.estimated)
            model.resetStability()
            for i in 0...3 {model.accept(snapshot,at:Double(i))}
            XCTAssertNil(model.stableRects)
        }
        XCTAssertThrowsError(try FinderIcons.geometry(primaryTop:900){field in
            if field == .position {return self.numbers(100,100)}
            throw FinderIcons.Issue.denied
        }) {XCTAssertEqual($0 as? FinderIcons.Issue,.denied)}
    }

    @MainActor func testHiddenDisabledAndRevokedFinderCannotMoveOrRestoreOldConflicts() {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:url))
        let model=desk.iconProtection
        model.start(desk,observeFinder:false)
        defer {model.stop()}
        desk.preferences.autoMoveWidgets=true
        let snapshot=FinderIcons.Snapshot(boxes:[CGRect(x:20,y:20,width:132,height:106)],incomplete:false)
        model.accept(snapshot,at:0)
        let beforeHide=model.observation(at:1)
        desk.toggleVisibility()
        model.receive(.success(snapshot),from:beforeHide,at:1.2)
        model.accept(snapshot,at:2)
        model.accept(snapshot,at:3)
        XCTAssertNil(model.stableRects)
        desk.toggleVisibility()
        model.accept(snapshot,at:4)
        XCTAssertNil(model.stableRects)
        model.accept(snapshot,at:5)
        XCTAssertNotNil(model.stableRects)
        desk.iconConflicts=[UUID()]
        model.receive(.failure(.denied),from:model.observation(at:6),at:6.1)
        XCTAssertTrue(desk.iconConflicts.isEmpty)
        XCTAssertNil(model.stableRects)
        model.enable()
        model.accept(snapshot,at:7)
        XCTAssertNil(model.stableRects)
        model.accept(snapshot,at:8)
        XCTAssertNotNil(model.stableRects)
        let beforeDisable=model.observation(at:9)
        desk.iconConflicts=[UUID()]
        model.disable()
        model.receive(.success(snapshot),from:beforeDisable,at:9.1)
        XCTAssertEqual(model.state,.disabled)
        XCTAssertTrue(desk.iconConflicts.isEmpty)
        XCTAssertNil(model.stableRects)
        XCTAssertTrue(model.finderRects.isEmpty)
        XCTAssertEqual(desk.preferences.autoMoveWidgets,true)
        XCTAssertEqual(desk.sequence,0)
    }
}
