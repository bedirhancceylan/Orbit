import Foundation

// Run only while building. No credentials, paths, fragments or query strings
// enter the distributed Info.plist or the PlistBuddy command.
func origin(_ value: String) -> String? {
    let raw = value.hasSuffix("/") ? String(value.dropLast()) : value
    guard raw.hasPrefix("https://"),
          let url = URLComponents(string: raw),
          let host = url.host, host.utf8.count <= 253,
          !host.isEmpty, url.user == nil, url.password == nil,
          url.path.isEmpty, url.query == nil, url.fragment == nil else { return nil }
    for label in host.split(separator: ".", omittingEmptySubsequences: false) {
        guard (1...63).contains(label.utf8.count), label.first != "-", label.last != "-",
              label.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
    }
    var expected = "https://" + host
    if let port = url.port {
        guard (1...65535).contains(port) else { return nil }
        expected += ":\(port)"
    }
    return raw == expected ? expected : nil
}

guard let value = ProcessInfo.processInfo.environment["ORBIT_SERVICE_URL"], let validated = origin(value) else {
    FileHandle.standardError.write(Data("ORBIT_SERVICE_URL geçerli bir HTTPS sunucusu olmalı.\n".utf8))
    exit(1)
}
print(validated)
