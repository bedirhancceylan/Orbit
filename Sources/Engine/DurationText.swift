import Foundation

/// Bare numbers mean minutes. Two and three components mean mm:ss and h:mm:ss.
/// Parsing never edits the field. The draft may be empty while the user types.
public enum DurationText {
    public static let limit = 24 * 60 * 60
    public static func parse(_ input: String) -> Int? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.count <= 6 && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let nums = parts.compactMap { Int($0) }
        guard nums.count == parts.count, nums.dropFirst().allSatisfy({$0 < 60}) else { return nil }
        let seconds = nums.count == 1 ? nums[0]*60 : nums.reduce(0) { $0 * 60 + $1 }
        return (1...limit).contains(seconds) ? seconds : nil
    }
    public static func display(_ seconds: Int) -> String {
        seconds % 60 == 0 ? String(seconds/60) : String(format:"%d:%02d", seconds/60,seconds%60)
    }
}
