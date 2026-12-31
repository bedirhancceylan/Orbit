import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class SceneTextContrastTests:XCTestCase {
    @MainActor func testSceneTextContrastsWithBothCardFinishes() throws {
        // The card chooses its palette even if macOS is using the other appearance.
        @MainActor func luminance(_ value:Color) throws -> Double {
            let color=try XCTUnwrap(NSColor(value).usingColorSpace(.sRGB))
            func linear(_ channel:CGFloat)->Double {
                let n=Double(channel)
                return n<=0.04045 ? n/12.92 : pow((n+0.055)/1.055,2.4)
            }
            return 0.2126*linear(color.redComponent)+0.7152*linear(color.greenComponent)+0.0722*linear(color.blueComponent)
        }
        for scheme in [ColorScheme.light,.dark] {
            let colors=SceneTextColors(scheme:scheme)
            let background=try luminance(Color.rgb(scheme == .light ? 0xeff2f8:0x101318))
            for fg in [colors.title,colors.secondary,colors.mint,colors.amber] {
                let text=try luminance(fg)
                XCTAssertGreaterThanOrEqual((max(text,background)+0.05)/(min(text,background)+0.05),4.5)
            }
        }
    }
}
