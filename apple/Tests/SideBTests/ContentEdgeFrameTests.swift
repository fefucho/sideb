import Testing
import AppKit
import SwiftUI
@testable import SideB

@Suite("ContentEdgeFrame Tests")
struct ContentEdgeFrameTests {
    @Test func contentFrameKeepsOnlyTheVerticalPanelInset() {
        #expect(ShellLayout.contentFrameInset == ShellLayout.sidebarInset)
    }

    @Test func contentBorderStyleResolvesWithSubtleDefaultAndNeverDimsInHighContrast() {
        #expect(ContentBorderStyle.resolve(nil) == .none)
        #expect(ContentBorderStyle.resolve("garbage") == .none)
        #expect(ContentBorderStyle.resolve("none") == .none)
        #expect(ContentBorderStyle.none.strokeOpacity(highContrast: true) == 0)
        for style in [ContentBorderStyle.subtle, .strong] {
            #expect(style.strokeOpacity(highContrast: true) > style.strokeOpacity(highContrast: false))
        }
        #expect(ContentBorderStyle.strong.strokeOpacity(highContrast: false) > ContentBorderStyle.subtle.strokeOpacity(highContrast: false))
    }
}
