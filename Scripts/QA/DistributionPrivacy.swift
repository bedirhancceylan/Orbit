import Foundation

// The DMG verifier compares the installed tree to this bundle byte-for-byte.
// No developer account or workspace data should ever be part of that tree.
enum Problem:Error { case missingBundle, unexpectedFile, embeddedPath, invalidBundle }
func verifyBundle(_ root:URL) throws {
    let files=FileManager.default
    guard try files.attributesOfItem(atPath:root.path)[.type] as? FileAttributeType == .typeDirectory else {
        throw Problem.invalidBundle
    }
    // Foundation can enumerate /var/... with /private/var/... URLs. Compare
    // components in the same representation after rejecting symbolic links.
    let scope=root.resolvingSymlinksInPath().pathComponents
    var allowed:Set<String>=[
        "Contents/Info.plist", "Contents/MacOS/Orbit",
        "Contents/Resources/Orbit.icns", "Contents/Resources/Beni Oku.txt",
        "Contents/Resources/en.lproj/InfoPlist.strings", "Contents/Resources/tr.lproj/InfoPlist.strings",
        "Contents/_CodeSignature/CodeResources"
    ]
    let data=try Data(contentsOf:root.appendingPathComponent("Contents/Info.plist"))
    guard let info=try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any]
        else {throw Problem.invalidBundle}
    if info["OrbitUpdatePublicKey"] != nil {
        guard let value=info["OrbitUpdatePublicKey"] as? String,let pin=Data(base64Encoded:value),
              pin.count==32,pin.base64EncodedString()==value,Set(pin).count>1,
              info["OrbitDeveloperHandoff"]==nil,info["OrbitDeveloperCommit"]==nil else {
            throw Problem.invalidBundle
        }
        allowed.formUnion(["Contents/Helpers/OrbitRelease","Contents/Helpers/OrbitBusy"])
    }
    // The widgets of macOS. A developer build has none.
    let widgets="Contents/PlugIns/OrbitWidgets.appex/Contents/"
    if files.fileExists(atPath:root.appendingPathComponent("Contents/PlugIns").path) {
        allowed.formUnion(["Info.plist","MacOS/OrbitWidgets","_CodeSignature/CodeResources",
                           "Resources/Metadata.appintents/extract.actionsdata","Resources/Metadata.appintents/version.json"].map{widgets+$0})
    }
    let keys:[URLResourceKey]=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey]
    var enumerationFailed=false
    guard let entries=files.enumerator(at:root,includingPropertiesForKeys:keys,options:[],errorHandler:{ _,_ in
        enumerationFailed=true
        return false
    }) else{throw Problem.missingBundle}
    let home=files.homeDirectoryForCurrentUser.path
    let markers=[home,files.currentDirectoryPath,"/Users/","/private/var/folders/","/var/folders/"]
        .filter{$0.count>3}.flatMap{p in [Data(p.utf8),p.data(using:.utf16LittleEndian)!]}
    var seen=Set<String>()
    for case let url as URL in entries {
        let attr=try url.resourceValues(forKeys:Set(keys))
        guard attr.isSymbolicLink != true else{throw Problem.unexpectedFile}
        if attr.isDirectory==true {continue}
        let components=url.resolvingSymlinksInPath().pathComponents
        guard components.starts(with:scope) else{throw Problem.unexpectedFile}
        let name=components.dropFirst(scope.count).joined(separator:"/")
        guard attr.isRegularFile==true,allowed.contains(name),seen.insert(name).inserted else{throw Problem.unexpectedFile}
        let payload=try Data(contentsOf:url,options:.mappedIfSafe)
        guard !markers.contains(where:{payload.range(of:$0) != nil}) else{throw Problem.embeddedPath}
    }
    guard !enumerationFailed,allowed == seen else{throw Problem.invalidBundle}
}

do {
    guard CommandLine.arguments.count==2 else{throw Problem.missingBundle}
    try verifyBundle(URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true))
    print("✓ Uygulama paketi · yalnızca beklenen dosyalar · yerel kullanıcı ve çalışma dizini yolu yok")
} catch {
    FileHandle.standardError.write(Data("Paket doğrulanamadı · \(error)\n".utf8))
    exit(1)
}
