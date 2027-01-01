import AppKit
import Carbon
import ImageIO
import SwiftUI
import XCTest
@testable import Desk

private enum PlaybackFixture {
    static let imageURL = URL(string:"https://i.scdn.co/image/" + String(repeating:"ab",count:20))!
    static func snapshot(_ source: PersonalMusicSource = .apple, id: String = "1", elapsed: Double = 12) -> PersonalMusicTrack {
        .init(source:source,title:"Test track",artist:"Artist",playing:false,elapsed:elapsed,
              duration:source == .spotify ? 200_000 : 200,id:id,album:"Album",artworkURL:imageURL)
    }
    static func image(_ side: Int) -> CGImage? {
        CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
                  space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
}

/// Synthetic data only. No events are sent, no network transport or player is used.
final class PlaybackTests: XCTestCase {
    @MainActor private func waitFor(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(2)
        while !predicate() && Date() < deadline { try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertTrue(predicate())
    }

    func testArtworkSpecifierAndSeekPositionEvent() throws {
        let spec = try PersonalMusicEvents.firstArtwork()
        XCTAssertEqual(spec.descriptorType, DescType(typeObjectSpecifier))
        let event = try PersonalMusicEvents.seekEvent(target:.currentProcess(),seconds:63.25)
        XCTAssertEqual(event.eventClass, AEEventClass(kAECoreSuite))
        XCTAssertEqual(event.eventID, AEEventID(kAESetData))
        XCTAssertEqual(event.paramDescriptor(forKeyword:AEKeyword(keyDirectObject))?.descriptorType, DescType(typeObjectSpecifier))
        XCTAssertEqual(event.paramDescriptor(forKeyword:AEKeyword(keyAEData))?.doubleValue,63.25)
        for n in [Double.nan, .infinity, -1, 1e10] {
            XCTAssertThrowsError(try PersonalMusicEvents.seekEvent(target:.currentProcess(),seconds:n))
        }
    }

    @MainActor func testSeekUnitsLimitsAndLabels() {
        for source in PersonalMusicSource.allCases {
            let track = PlaybackFixture.snapshot(source)
            XCTAssertEqual(track.target(fraction:0.25),50)
            XCTAssertEqual(track.target(fraction:1),199.75)
            XCTAssertEqual(track.target(fraction:-1),0)
            XCTAssertNil(track.target(fraction:.nan))
        }
        let stream = PersonalMusicTrack(source:.apple,title:"Live",artist:nil,playing:true,elapsed:10,duration:nil)
        XCTAssertNil(stream.target(fraction:0.5))
        XCTAssertEqual(PlaybackPosition.clock(65),"1:05")
        XCTAssertEqual(PlaybackPosition.clock(3661.4),"1:01:01")
        XCTAssertEqual(PlaybackPosition.clock(.infinity),"–:––")
        XCTAssertEqual(PlaybackKnob.fraction(x:55,width:110),0.5)
        XCTAssertEqual(PlaybackKnob.fraction(x:-30,width:110),0)
        XCTAssertEqual(PlaybackKnob.fraction(x:155,width:110),1)
    }

    func testOnlyCanonicalSpotifyCoverURLIsAllowed() {
        let valid = PlaybackFixture.imageURL.absoluteString
        XCTAssertEqual(PlaybackArtwork.spotifyURL(valid),PlaybackFixture.imageURL)
        for url in ["https://i.scdn.co/image/a",valid+"?query",valid+"#file",valid+"/more",
                    valid.replacingOccurrences(of:"https:",with:"http:"),
                    valid.replacingOccurrences(of:"i.scdn.co",with:"i.scdn.co.other.test"),
                    valid.replacingOccurrences(of:"i.scdn.co",with:"invalid@i.scdn.co"),
                    valid.replacingOccurrences(of:"image/",with:"image/../"),"file:///tmp/image"] {
            XCTAssertNil(PlaybackArtwork.spotifyURL(url))
        }
    }

    func testThumbnailBoundsAndInvalidBytes() throws {
        XCTAssertNil(PlaybackArtwork.thumbnail(Data()))
        XCTAssertNil(PlaybackArtwork.thumbnail(Data("<html></html>".utf8)))
        let bytes = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(bytes,"public.png" as CFString,1,nil))
        CGImageDestinationAddImage(writer,try XCTUnwrap(PlaybackFixture.image(800)),nil)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        let image = try XCTUnwrap(PlaybackArtwork.thumbnail(bytes as Data))
        XCTAssertEqual(image.width,440)
        XCTAssertEqual(image.height,440)
    }

    @MainActor func testScrubbingCommitsOnceAndRejectsStaleMouseUp() throws {
        let slider = PlaybackKnob(frame:CGRect(x:0,y:0,width:110,height:18))
        slider.minValue=0; slider.maxValue=1
        slider.identity=PlaybackFixture.snapshot().identity
        var values = [Double]()
        slider.commit = { fraction,_ in values.append(fraction) }
        func event(_ type:NSEvent.EventType,_ x:CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:8),modifierFlags:[],
                                             timestamp:0,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        }
        slider.mouseDown(with:try event(.leftMouseDown,5))
        slider.mouseDragged(with:try event(.leftMouseDragged,33))
        XCTAssertTrue(values.isEmpty)
        slider.mouseUp(with:try event(.leftMouseUp,55))
        XCTAssertEqual(values,[0.5])
        slider.mouseDown(with:try event(.leftMouseDown,80))
        slider.mouseUp(with:try event(.leftMouseUp,80))
        XCTAssertEqual(values,[0.5,0.75])
        slider.mouseDown(with:try event(.leftMouseDown,55))
        slider.identity=PlaybackFixture.snapshot(id:"2").identity
        slider.mouseUp(with:try event(.leftMouseUp,15))
        XCTAssertEqual(values,[0.5,0.75])
    }

    @MainActor func testSeekGuardsAndRemovalOfAllEphemeralState() async throws {
        let tile = Tile(PanelID.music.record())
        let player = PersonalMusicSession(tile:tile,seek:{ id, seconds in
            XCTAssertEqual(id,PlaybackFixture.snapshot().identity)
            XCTAssertEqual(seconds,50)
            return .success(PlaybackFixture.snapshot(elapsed:seconds))
        },artwork:{ _ in PlaybackFixture.image(20) }) { source,_,_ in .success(PlaybackFixture.snapshot(source)) }
        let host = UUID()
        player.display(host,visible:true)
        player.connect(.apple)
        try await waitFor { !player.pending && player.cover != nil }
        player.seek(0.5,identity:PlaybackFixture.snapshot(id:"old").identity)
        XCTAssertFalse(player.pending)
        player.seek(0.25,identity:PlaybackFixture.snapshot().identity)
        try await waitFor { !player.pending }
        XCTAssertEqual(player.track?.elapsed,50)
        XCTAssertEqual(tile.options,["pMusicSource":"Music"])
        player.display(host,visible:false)
        XCTAssertNotNil(player.track)
        player.interrupt(.session,paused:true)
        XCTAssertNil(player.track)
        XCTAssertNil(player.cover)
    }

    @MainActor func testMusicAsksForAnOnlineCoverOnlyAfterConsentAndWhenItHasNone() async throws {
        let tile = Tile(Record(kind:.music)), covers = PlaybackCovers()
        let online = expectation(description:"The catalog is asked once")
        let player = PersonalMusicSession(tile:tile,artwork:{ track in track.identity.id == "2" ? PlaybackFixture.image(12) : nil },
                                          catalog:{ _ in online.fulfill(); return PlaybackFixture.image(30) },covers:covers) { source,command,_ in
            .success(.init(source:source,title:"Song",artist:"Artist",playing:false,elapsed:1,duration:200,
                           id:command == .next ? "2" : "1",album:command == .next ? "Local" : "Online"))
        }
        player.display(UUID(),visible:true)
        player.connect(.apple)
        try await waitFor { player.offersCover }
        XCTAssertNil(player.cover)
        player.setOnlineCovers(true)
        try await waitFor { player.cover?.width == 30 }
        XCTAssertFalse(player.offersCover)
        XCTAssertEqual(tile.options["appleCovers"],"1")
        player.send(.next)
        try await waitFor { player.cover?.width == 12 }
        // The album is known now. Neither the player nor the internet is asked.
        player.send(.back)
        try await waitFor { player.cover?.width == 30 }
        await fulfillment(of:[online],timeout:1)
        XCTAssertEqual(covers.count,2)
        player.connect(.apple)
        XCTAssertTrue(player.onlineCovers)
        player.connect(.spotify)
        XCTAssertFalse(player.onlineCovers)
        player.disconnect()
        XCTAssertTrue(tile.options.isEmpty)
    }

    @MainActor func testOnlyAFewCoversStayInMemory() {
        let covers = PlaybackCovers()
        func track(_ n: Int) -> PersonalMusicTrack { .init(source:.apple,title:"Song",artist:"Artist",playing:true,elapsed:1,duration:9,album:"Album \(n)") }
        for n in 0..<40 {
            covers[track(n)] = PlaybackFixture.image(n + 2)
            XCTAssertEqual(covers[track(0)]?.width,2,"A cover in use stays")
        }
        XCTAssertEqual(covers.count,PlaybackCovers.limit)
        XCTAssertNil(covers[track(1)])
        XCTAssertEqual(covers[track(39)]?.width,41)
        covers.removeAll()
        XCTAssertEqual(covers.count,0)
    }

    @MainActor func testOnlineCoverRequiresExplicitConsentAndIsClearedOnChange() async throws {
        let tile = Tile(PanelID.music.record())
        let player = PersonalMusicSession(tile:tile,artwork:{ track in
            PlaybackFixture.image(track.identity.id == "2" ? 24 : 15)
        }) { source,command,_ in .success(PlaybackFixture.snapshot(source,id:command == .next ? "2" : "1")) }
        player.display(UUID(),visible:true)
        player.connect(.spotify)
        try await waitFor { !player.pending }
        XCTAssertFalse(player.onlineCovers)
        XCTAssertNil(player.cover)
        player.setOnlineCovers(true)
        try await waitFor { player.cover?.width == 15 }
        player.send(.next)
        XCTAssertNil(player.cover)
        try await waitFor { player.cover?.width == 24 }
        player.setOnlineCovers(false)
        XCTAssertNil(player.cover)
        player.disconnect()
        XCTAssertTrue(tile.options.isEmpty)
    }

    @MainActor func testCassetteReadsOnlyTheCurrentAppleCoverAndDropsItForSomeoneElse() async throws {
        let tile=Tile(Record(kind:.music))
        XCTAssertTrue(tile.showsMusicArtwork)
        XCTAssertFalse(Tile(tile.record,preview:true).showsMusicArtwork)
        XCTAssertFalse(Tile(Record(kind:.concert)).showsMusicArtwork)
        let host=UUID()
        let first=expectation(description:"First cover in flight")
        let finished=expectation(description:"Delayed response")
        let player=PersonalMusicSession(tile:tile,artwork:{ track in
            if track.identity.id == "1" {
                first.fulfill()
                // A player may return a late response even when cancelled.
                await Task.detached {try? await Task.sleep(for:.milliseconds(120))}.value
                finished.fulfill()
                return PlaybackFixture.image(12)
            }
            return PlaybackFixture.image(27)
        }) {source,command,_ in
            .success(PlaybackFixture.snapshot(source,id:command == .next ? "2":"1"))
        }
        player.display(host,visible:true)
        player.connect(.apple)
        await fulfillment(of:[first],timeout:3)
        player.send(.next)
        try await waitFor {player.cover?.width==27}
        await fulfillment(of:[finished],timeout:3)
        XCTAssertEqual(player.track?.identity.id,"2")
        XCTAssertEqual(player.cover?.width,27)
        player.display(host,visible:false)
        XCTAssertEqual(player.cover?.width,27)
        player.interrupt(.session,paused:true)
        XCTAssertNil(player.cover)
        XCTAssertNil(player.track)
        XCTAssertEqual(tile.options,["pMusicSource":"Music"])
    }

    @MainActor func testCassetteSpotifyArtworkFollowsLocalChoice() async throws {
        let tile=Tile(Record(kind:.music))
        let session=PersonalMusicSession(tile:tile,artwork:{_ in PlaybackFixture.image(39)}) {
            source,_,_ in .success(PlaybackFixture.snapshot(source))
        }
        session.display(UUID(),visible:true)
        session.connect(.spotify,covers:false)
        try await waitFor {session.track != nil}
        XCTAssertNil(session.cover)
        session.setOnlineCovers(true)
        try await waitFor {session.cover?.width==39}
        session.setOnlineCovers(false)
        XCTAssertNil(session.cover)
        XCTAssertNotNil(session.track)
        session.disconnect()
        XCTAssertNil(session.track)
    }

    @MainActor func testCassetteLabelDoesNotOverlapReelsOrTape() {
        let deck=TapeGeometry(0.5), zoom=TapeLabelLayout.zoom, middle=WidgetSize.width/2
        let gap=(deck.right.center.x-deck.left.center.x)/2-TapeGeometry.rim-0.7
        XCTAssertGreaterThanOrEqual(gap*zoom-TapeLabelLayout.width/2,5)
        XCTAssertLessThanOrEqual(TapeLabelLayout.middle+TapeLabelLayout.side/2,TapeLabelLayout.height(TapeGeometry.rail)-10)
        // The metal of the reels ends at the inset of every card.
        XCTAssertEqual(middle-(gap+2*(TapeGeometry.rim+0.7))*zoom,CardLook.inset,accuracy:1e-9)
        XCTAssertEqual(TapeLabelLayout.middle-(TapeGeometry.rim+0.7)*zoom,CardLook.inset,accuracy:1e-9)
        XCTAssertEqual(TapeLabelLayout.lines("Bir Yaz Gecesi"),2)
        XCTAssertEqual(TapeLabelLayout.lines("Donaudampfschifffahrt"),1,"No word is torn apart")
    }

    /// Every side of the deck has the inset of all cards, with a song and without a player.
    @MainActor func testTheDeckKeepsTheInsetOfEveryCard() throws {
        try CardInk.check(PersonalPlayer(tile:Tile(Record(kind:.music),preview:true)).environment(\.colorScheme,.dark),"A song")
        try CardInk.check(PersonalPlayer(tile:Tile(Record(kind:.music))).environment(\.colorScheme,.dark),"No player")
    }

    /// A cover that is no square is cut at its sides. It is neither stretched nor framed by bars.
    @MainActor func testAWideCoverFillsItsPlace() throws {
        let space = CGColorSpaceCreateDeviceRGB(), wide = try XCTUnwrap(CGContext(data:nil,width:300,height:100,bitsPerComponent:8,bytesPerRow:1200,
            space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        for (x,color) in [(0,[1,0,0,1]),(100,[0,0,1,1]),(200,[1,0,0,1])] as [(Int,[CGFloat])] {
            wide.setFillColor(CGColor(colorSpace:space,components:color)!)
            wide.fill(CGRect(x:x,y:0,width:100,height:100))
        }
        let side = TapeLabelLayout.side
        let picture = try CardSheetTests.image(TapeSleeve(cover:wide.makeImage(),example:false),CGSize(width:side,height:side),scale:2,settle:0.5)
        for (x,y) in [(44,6),(44,82),(6,44),(82,44),(44,44)] {
            let pixel = try XCTUnwrap(picture.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB))
            XCTAssertGreaterThan(pixel.blueComponent,0.7,"\(x) \(y)")
            XCTAssertLessThan(pixel.redComponent,0.35,"\(x) \(y)")
        }
    }

    @MainActor func testFailedSeekKeepsTrackAndShowsFeedback() async throws {
        let tile = Tile(PanelID.music.record())
        let player = PersonalMusicSession(tile:tile,seek:{ _,_ in .failure(.seekRejected) }) {
            source,_,_ in .success(PlaybackFixture.snapshot(source))
        }
        player.display(UUID(),visible:true)
        player.connect(.apple)
        try await waitFor { !player.pending }
        player.seek(0.5,identity:PlaybackFixture.snapshot().identity)
        try await waitFor { !player.pending }
        XCTAssertTrue(player.seekRejected)
        XCTAssertNotNil(player.track)
        XCTAssertNil(player.issue)
        player.disconnect()
    }
}
