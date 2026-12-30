import SwiftUI

struct SceneTextColors {
    let scheme: ColorScheme

    var title: Color { scheme == .light ? .rgb(0x151920) : .white }
    var secondary: Color { scheme == .light ? .rgb(0x455267) : .rgb(0xbcc7d7) }
    var mint: Color { scheme == .light ? .rgb(0x066c58) : .rgb(0x81f4d2) }
    var amber: Color { scheme == .light ? .rgb(0x884300) : .rgb(0xffbb6e) }
}
