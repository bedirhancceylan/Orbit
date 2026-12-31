import Foundation

/// Preferences for one test, in the temporary folder. Under a plain name macOS keeps
/// an empty file in the Library of the person, even after the domain is removed.
func scratchSuite(_ name: String) -> String {
    FileManager.default.temporaryDirectory.appendingPathComponent(name + UUID().uuidString).path
}
