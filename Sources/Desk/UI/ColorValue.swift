import SwiftUI

extension Color {
    static func rgb(_ rgb: Int) -> Color {
        .init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let periwinkle = Color.rgb(0xb4a5ff)
}

extension ChargeTint.RGB {
    var color: Color { Color(red: red, green: green, blue: blue) }
}
