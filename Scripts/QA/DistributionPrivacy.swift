import Foundation

// The DMG verifier compares the installed tree to this bundle byte-for-byte.
// No developer account or workspace data should ever be part of that tree.
enum Problem:Error { case missingBundle, unexpectedFile, embeddedPath, invalidBundle }
let files=FileManager.default
guard CommandLine.arguments.count==2 else{throw Problem.missingBundle}
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true).standardizedFileURL
let allowed:Set<String>=[
    "Contents/Info.plist", "Contents/MacOS/Orbit",
    "Contents/Resources/Orbit.icns", "Contents/Resources/Beni Oku.txt",
    "Contents/_CodeSignature/CodeResources"
]
let keys:[URLResourceKey]=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey]
guard let entries=files.enumerator(at:root,includingPropertiesForKeys:keys,options:[]) else{throw Problem.missingBundle}
let home=files.homeDirectoryForCurrentUser.path
let markers=[home,files.currentDirectoryPath,"/Users/","/private/var/folders/","/var/folders/"]
    .filter{$0.count>3}.flatMap{p in [Data(p.utf8),p.data(using:.utf16LittleEndian)!]}
var seen=Set<String>()
for case let url as URL in entries {
    let attr=try url.resourceValues(forKeys:Set(keys))
    guard attr.isSymbolicLink != true else{throw Problem.unexpectedFile}
    if attr.isDirectory==true {continue}
    let name=String(url.path.dropFirst(root.path.count+1))
    guard attr.isRegularFile==true,allowed.contains(name),seen.insert(name).inserted else{throw Problem.unexpectedFile}
    let payload=try Data(contentsOf:url,options:.mappedIfSafe)
    guard !markers.contains(where:{payload.range(of:$0) != nil}) else{throw Problem.embeddedPath}
}
guard allowed == seen else{throw Problem.invalidBundle}
print("✓ Uygulama paketi · yalnızca beş beklenen dosya · yerel kullanıcı ve çalışma dizini yolu yok")
