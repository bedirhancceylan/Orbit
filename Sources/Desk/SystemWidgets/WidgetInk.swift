import SwiftUI

/// How a widget gives an order to Orbit: with buttons while Orbit runs, else with
/// links that open it. A small widget is one link as a whole.
enum WidgetWay {
    case buttons, links, whole
    static func of(_ feed: WidgetFeed, _ space: WidgetSpace) -> WidgetWay { feed.closed != true ? .buttons : space == .small ? .whole : .links }
}
private struct WidgetWayKey: EnvironmentKey { static let defaultValue = WidgetWay.buttons }
extension EnvironmentValues {
    var widgetWay: WidgetWay {
        get { self[WidgetWayKey.self] }
        set { self[WidgetWayKey.self] = newValue }
    }
}

enum WidgetInk {
    static let card = Color.rgb(0x090A0D)
    static let ice = Color.rgb(0x79CDFF), mint = Color.rgb(0x77EAD2), nova = Color.rgb(0x5FF0D2), rose = Color.rgb(0xFF8FA6), sand = Color.rgb(0xFFC98A)
    static let quiet = Color.white.opacity(0.66)
}
