import SwiftUI

/// Room inside a system widget. macOS decides the exact points of each family.
enum WidgetSpace: String, CaseIterable {
    case small, medium, large
}

enum WidgetInk {
    static let card = Color.rgb(0x090A0D)
    static let ice = Color.rgb(0x79CDFF), mint = Color.rgb(0x77EAD2), nova = Color.rgb(0x5FF0D2), rose = Color.rgb(0xFF8FA6), sand = Color.rgb(0xFFC98A)
    static let quiet = Color.white.opacity(0.66)
}
