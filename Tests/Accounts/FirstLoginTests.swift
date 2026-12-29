import XCTest
@testable import Desk
final class FirstLoginTests:XCTestCase {
    func testPersonalFieldsAndSecrets() throws {
        let password="Synthetic password for unit test"
        let initial=try MacProfile.create(first:" Ada ",last:" Örnek ",email:"Ada@EXAMPLE.invalid ",password:password)
        XCTAssertEqual(initial.first,"Ada")
        XCTAssertEqual(initial.email,"ada@example.invalid")
        XCTAssertTrue(initial.verifies(password))
        XCTAssertFalse(initial.verifies(password+" "))
        XCTAssertFalse(initial.accepts(""))
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(initial),as:UTF8.self).contains(password))
        let other=try MacProfile.create(first:"Ada",last:"Örnek",email:initial.email,password:password)
        XCTAssertNotEqual(initial.salt,other.salt)
        XCTAssertNotEqual(initial.verifier,other.verifier)
        XCTAssertThrowsError(try MacProfile.create(first:"Ada",last:"",email:initial.email,password:password))
        XCTAssertThrowsError(try MacProfile.create(first:"Ada",last:"Tester",email:"bad",password:password))
        XCTAssertThrowsError(try MacProfile.create(first:"Ada",last:"Tester",email:initial.email,password:"short"))
    }
    func testDeviceFallbackOnlyForStoredRemoteAccount() {
        var p=MacProfile(first:"Ada",last:"Example",email:"example@example.invalid")
        func allowed(_ user:Bool=false,_ token:Bool=false,_ offline:Bool=false,_ busy:Bool=false)->Bool {
            p.allowsDeviceUnlock(hasUser:user,authenticated:token,offline:offline,busy:busy)
        }
        XCTAssertFalse(allowed())
        p.host=URL(string:"https://example.invalid")
        p.friendID="friend"
        XCTAssertTrue(allowed())
        XCTAssertTrue(allowed(false,true,true))
        XCTAssertFalse(allowed(false,true,false))
        XCTAssertFalse(allowed(false,false,true,true))
        XCTAssertFalse(allowed(true,true,true))
    }
    func testPersistAndFailClosed() throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        let file=folder.appendingPathComponent("account.json")
        let profile=MacProfile(first:"Ada",last:"Example",email:"test@example.invalid",salt:Data(repeating:12,count:16),verifier:Data(repeating:53,count:32))
        try profile.save(file)
        XCTAssertEqual(try MacProfile.read(file),profile)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath:file.path)[.posixPermissions] as? Int,0o600)
        try Data("{}".utf8).write(to:file)
        XCTAssertThrowsError(try MacProfile.read(file))
    }
}

extension FirstLoginTests {
    func testOnlyEmptyDirectoryOffersLocalStart() throws {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? fm.removeItem(at:root)}
        let file=LayoutFile(url:root.appendingPathComponent("layout.json"))
        XCTAssertEqual(OrbitAdmission.inspect(file),.fresh)
        XCTAssertFalse(fm.fileExists(atPath:root.path))
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        XCTAssertEqual(OrbitAdmission.inspect(file),.fresh)
        let account=root.appendingPathComponent("account.json")
        for artifact in [file.backup,file.legacy,file.beforeRetirement,file.staged,account,account.appendingPathExtension("bak"),file.url.appendingPathExtension("lock")] {
            try Data("{}".utf8).write(to:artifact)
            XCTAssertEqual(OrbitAdmission.inspect(file),.blocked)
            try fm.removeItem(at:artifact)
        }
        try fm.createSymbolicLink(at:account,withDestinationURL:root.appendingPathComponent("missing"))
        XCTAssertEqual(OrbitAdmission.inspect(file),.blocked)
        try fm.removeItem(at:account)
        try fm.createDirectory(at:account,withIntermediateDirectories:false)
        XCTAssertEqual(OrbitAdmission.inspect(file),.blocked)
        try fm.removeItem(at:account)
        try file.save([])
        XCTAssertEqual(OrbitAdmission.inspect(file),.legacy)
        let user=MacProfile(first:"Test",last:"User",email:"test@example.invalid",salt:Data(repeating:3,count:16),verifier:Data(repeating:2,count:32))
        try user.save(account)
        XCTAssertEqual(OrbitAdmission.inspect(file),.account(user))
        try Data("{}".utf8).write(to:account)
        XCTAssertEqual(OrbitAdmission.inspect(file),.blocked)
        try fm.removeItem(at:account)
        XCTAssertEqual(OrbitAdmission.inspect(file),.blocked)
    }

    @MainActor func testLocalEntryChecksAgainWhenStateChanges() throws {
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? fm.removeItem(at:folder)}
        let file=LayoutFile(url:folder.appendingPathComponent("layout.json"))
        let desk=Desktop(file:file)
        XCTAssertEqual(OrbitAdmission.inspect(file),.fresh)
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        try Data([0]).write(to:file.backup)
        XCTAssertFalse(desk.beginLocalWorkspace())
        XCTAssertFalse(desk.hasStarted)
        XCTAssertEqual(try Data(contentsOf:file.backup),Data([0]))
        XCTAssertFalse(fm.fileExists(atPath:desk.profileURL.path))
    }
}
