import XCTest
import AppKit
@testable import Desk

/// No test sends Apple events, accesses a real file, or reads the sound device.
final class PersonalSourceTests:XCTestCase {
    @MainActor private func waitForRead(_ session:PersonalMusicSession) async throws {
        let deadline=Date().addingTimeInterval(3)
        while session.pending && Date()<deadline {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertFalse(session.pending)
    }

    @MainActor func testAudioStartsReadOnlyAndRespectsLegacyOptOut() {
        let actual=Tile(PanelID.audio.record())
        XCTAssertTrue(actual.outputLive)
        XCTAssertFalse(actual.outputSession.authorized)
        actual.setOutputLive(false)
        let restored=Tile(actual.record)
        XCTAssertFalse(restored.outputLive)
        restored.setOutputLive(true)
        XCTAssertTrue(restored.outputLive)
        XCTAssertFalse(restored.outputSession.authorized)
        let gallery=Tile(restored.record,preview:true)
        XCTAssertFalse(gallery.outputLive)
        gallery.setOutputLive(false)
        XCTAssertEqual(gallery.options,restored.options)
    }

    @MainActor func testFileShelfStartsEmptyAndIgnoresRemoteURLs() throws {
        let tile=Tile(PanelID.files.record())
        XCTAssertTrue(tile.personalPaths.isEmpty)
        let first=URL(fileURLWithPath:"/fixtures/local.pdf")
        let second=URL(fileURLWithPath:"/fixtures/other.pdf")
        let external=try XCTUnwrap(URL(string:"file://example.invalid/volume/test.pdf"))
        tile.parkPersonal([first,first,external,second])
        XCTAssertEqual(tile.personalPaths,[first.path,second.path])
        tile.personalPaths=[]
        XCTAssertTrue(Tile(tile.record).personalPaths.isEmpty)
    }

    @MainActor func testClipboardRevocationClearsHistoryAndStopsReading() {
        var blocked=false,version=0
        let tile=Tile(PanelID.clipboard.record())
        let session=ClipboardSession(tile:tile,input:.init(version:{version},
            types:{["public.utf8-plain-text"]},read:{"Transient"},blocked:{blocked}))
        session.attach(UUID())
        session.confirm()
        version=1
        session.receive()
        XCTAssertEqual(session.entries,["Transient"])
        blocked=true
        session.receive()
        XCTAssertFalse(session.active)
        XCTAssertTrue(session.entries.isEmpty)
        session.confirm()
        XCTAssertTrue(session.denied)
        XCTAssertFalse(tile.trackingClipboard)
    }

    func testAppleEventCodesAndTrackPropertyOnlyConstructDescriptors() throws {
        let track=try PersonalMusicEvents.property("pTrk")
        let title=try PersonalMusicEvents.property("pnam",of:track)
        XCTAssertEqual(title.descriptorType,DescType(typeObjectSpecifier))
        XCTAssertEqual(PersonalMusicEvents.command(.info,for:.apple).0,OSType(kAECoreSuite))
        XCTAssertEqual(PersonalMusicEvents.command(.info,for:.spotify).1,OSType(kAEGetData))
        XCTAssertEqual(PersonalMusicEvents.command(.play,for:.apple).0,PersonalMusicEvents.code("hook"))
        XCTAssertEqual(PersonalMusicEvents.command(.next,for:.spotify).0,PersonalMusicEvents.code("spfy"))
        XCTAssertEqual(PersonalMusicEvents.command(.back,for:.spotify).1,PersonalMusicEvents.code("Prev"))
        XCTAssertEqual(PersonalMusicEvents.error(-1743),.denied)
        XCTAssertEqual(PersonalMusicEvents.error(-1744),.needsPermission)
        XCTAssertEqual(PersonalMusicEvents.error(-600),.inactive)
    }

    func testPlayerElapsedTimeFormatsAndBounds() {
        let now=Date()
        let playing=PersonalMusicTrack(source:.spotify,title:"Title\npart",artist:" Artist ",playing:true,elapsed:95,duration:100000,sampled:now)
        XCTAssertEqual(playing.title,"Title part")
        XCTAssertEqual(playing.artist,"Artist")
        XCTAssertEqual(playing.duration,100)
        XCTAssertEqual(playing.fraction(at:now.addingTimeInterval(1)),0.96)
        XCTAssertEqual(playing.fraction(at:now.addingTimeInterval(15)),1)
        let paused=PersonalMusicTrack(source:.apple,title:nil,artist:nil,playing:false,elapsed:25,duration:100,sampled:now)
        XCTAssertEqual(paused.fraction(at:now.addingTimeInterval(100)),0.25)
        let missing=PersonalMusicTrack(source:.apple,title:nil,artist:nil,playing:false,elapsed:.nan,duration:.infinity)
        XCTAssertNil(missing.fraction(at:now))
    }

    @MainActor func testMusicPreviewDoesNotUseSavedSource() {
        var row=PanelID.music.record()
        row.options["pMusicSource"]="Music"
        let preview=Tile(row,preview:true)
        let session=PersonalMusicSession(tile:preview) { _,_,_ in
            XCTFail("Preview should never contact the player.")
            return .failure(.denied)
        }
        session.display(UUID(),visible:true)
        session.connect(.spotify)
        session.send(.play)
        XCTAssertNil(preview.musicSource)
        XCTAssertNil(session.track)
        XCTAssertFalse(session.pending)
        XCTAssertEqual(preview.options,row.options)
    }

    @MainActor func testOptInTransportAndDisconnectAcrossTwoVisibleHosts() async throws {
        let tile=Tile(PanelID.music.record())
        let session=PersonalMusicSession(tile:tile) { source,command,ask in
            XCTAssertEqual(source,.spotify)
            XCTAssertEqual(ask,command == .info)
            return .success(.init(source:source,title:"Transient",artist:"Private",playing:command == .play,elapsed:50,duration:200000))
        }
        let first=UUID(),second=UUID()
        session.display(first,visible:true)
        XCTAssertFalse(session.pending)
        session.connect(.spotify)
        try await waitForRead(session)
        XCTAssertEqual(session.track?.title,"Transient")
        XCTAssertEqual(tile.options,["pMusicSource":"Spotify"])
        session.display(second,visible:true)
        session.display(first,visible:false)
        session.send(.play)
        try await waitForRead(session)
        XCTAssertEqual(session.track?.playing,true)
        session.display(second,visible:false)
        XCTAssertEqual(session.link,.reconnecting)
        XCTAssertEqual(tile.musicSource,.spotify)
        session.disconnect()
        XCTAssertTrue(tile.options.isEmpty)
    }

    @MainActor func testRestoredConnectionDoesNotPromptAndReconnectCanAsk() async throws {
        var record=PanelID.music.record()
        record.options["pMusicSource"]="Music"
        let tile=Tile(record)
        let session=PersonalMusicSession(tile:tile) { source,command,ask in
            XCTAssertEqual(source,.apple)
            XCTAssertEqual(command,.info)
            return .failure(ask ? .denied:.needsPermission)
        }
        let id=UUID()
        session.display(id,visible:true)
        try await waitForRead(session)
        XCTAssertEqual(session.issue,.needsPermission)
        session.send(.play)
        XCTAssertFalse(session.pending)
        session.send(.info)
        try await waitForRead(session)
        XCTAssertEqual(session.issue,.denied)
        XCTAssertNil(session.track)
        session.display(id,visible:false)
    }
}
