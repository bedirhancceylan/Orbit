import XCTest
@testable import Desk

final class WorkShelfTests:XCTestCase {
    private func temporary() throws ->URL {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock {try FileManager.default.removeItem(at:root)}
        return root.resolvingSymlinksInPath()
    }
    func testShallowListingIndependentReferencesAndRejectedApplication()throws {
        let root=try temporary()
        let folder=root.appendingPathComponent("folder")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        let a=root.appendingPathComponent("note.pdf"),b=folder.appendingPathComponent("note.pdf")
        let hidden=root.appendingPathComponent(".hidden.pdf")
        let fake=root.appendingPathComponent("fake.app")
        for file in [a,b,hidden,fake] {try Data("fixture".utf8).write(to:file)}
        let inserted=WorkFileIndex.inserting([a,b,a],into:[],apps:false)
        XCTAssertEqual(inserted,[a.path,b.path])
        XCTAssertEqual(inserted.filter{$0 != a.path},[b.path])
        XCTAssertEqual(try Data(contentsOf:a),try Data(contentsOf:b))
        XCTAssertTrue(WorkFileIndex.inserting([fake,a],into:[],apps:true).isEmpty)
        let listing=try WorkFileIndex.folder(root.path)
        XCTAssertEqual(Set(listing.map(\.path)),Set([a.path,folder.path,fake.path]))
        var state=WorkFileIndex.Snapshot()
        state.update(listing,source:root.path)
        XCTAssertTrue(state.newPaths.isEmpty)
        let image=root.appendingPathComponent("sample.png")
        try Data([0]).write(to:image)
        let other=try WorkFileIndex.folder(root.path)
        state.update(other,source:root.path)
        XCTAssertEqual(state.newPaths,[image.path])
        state.update(other,source:root.path)
        XCTAssertTrue(state.newPaths.isEmpty)
        XCTAssertEqual(try WorkFileIndex.photos(root.path),[image.path])
        XCTAssertNil(WorkFileIndex.thumbnail(image.path))
    }
    func testMotionRequiresAnExplicitIntervalAndTwoPhotos() {
        for (interval,count,visible,paused,reduced,allowed) in [
            (0,3,true,false,false,false),(10,1,true,false,false,false),(10,2,false,false,false,false),
            (10,2,true,true,false,false),(10,2,true,false,true,false),(10,2,true,false,false,true)
        ] {
            let mode=WorkPhotoMotion(interval:interval,count:count,visible:visible,paused:paused,reduced:reduced)
            XCTAssertEqual(mode.canAdvance,allowed)
        }
        // Another value begins the wait again, and a photo that somebody asked for is one.
        let before=WorkPhotoMotion(interval:10,count:3,visible:true,paused:false,reduced:false,turns:1)
        var after=before
        XCTAssertEqual(before,after)
        after.turns += 1
        XCTAssertNotEqual(before,after)
        XCTAssertTrue(after.canAdvance)
    }
    /// Somebody turns to the next photo with the first click after another app, and the click also reads the folder again.
    func testAListThatIsReadAgainKeepsThePhoto() {
        let files=["/a.jpg","/b.jpg","/c.jpg"]
        XCTAssertEqual(WorkFileIndex.place(of:"/b.jpg",in:files),1)
        XCTAssertEqual(WorkFileIndex.place(of:"/b.jpg",in:["/0.jpg"]+files),2)
        XCTAssertEqual(WorkFileIndex.place(of:"/gone.jpg",in:files),0)
        XCTAssertEqual(WorkFileIndex.place(of:nil,in:files),0)
        XCTAssertEqual(WorkFileIndex.place(of:"/b.jpg",in:[]),0)
    }
    func testReadUndoPreservesQueryAndPosition() throws {
        let links=["https://example.test/a?v=1","https://example.test/a?v=2","https://example.test/b"]
        let removed=WorkReadingQueue.Removal(url:links[1],index:1)
        let remaining=[links[0],links[2]]
        XCTAssertEqual(removed.restoring(remaining),links)
        XCTAssertEqual(removed.restoring(links),links)
        XCTAssertNotEqual(WorkReadingQueue.endpoint(links[0]),WorkReadingQueue.endpoint(links[1]))
        XCTAssertEqual(WorkReadingQueue.subtitle(links[1]),"/a?v=2")
        for invalid in ["javascript:alert()","file:///test","https://test@site/path","https://example.test:99999/"] {
            XCTAssertNil(WorkReadingQueue.endpoint(invalid))
        }
    }
    func testAutomationOnlyAcceptsAnUnambiguousExistingName() {
        let a=UUID(),b=UUID()
        let first="Focus (\(a.uuidString))"
        let second="Focus (\(b.uuidString))"
        XCTAssertEqual(WorkShortcut.identifier(for:"Focus",in:first),a)
        XCTAssertNil(WorkShortcut.identifier(for:"Focus",in:first+"\n"+second))
        XCTAssertNil(WorkShortcut.identifier(for:"Focus",in:"Missing"))
        XCTAssertNil(WorkShortcut.identifier(for:"Focus",in:"Other (\(a.uuidString))"))
        XCTAssertTrue(WorkShortcut.allowed("One",count:11,home:false))
        XCTAssertFalse(WorkShortcut.allowed("One",count:12,home:false))
        XCTAssertFalse(WorkShortcut.allowed("One",count:6,home:true))
        XCTAssertFalse(WorkShortcut.allowed(" ",count:0,home:false))
    }
}
