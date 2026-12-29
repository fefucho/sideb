import AppKit
import SwiftUI
import XCTest
@testable import SideB

/// FIX-435: Configuración es una hoja con fondo sólido, medida según la ventana, que se cierra al hacer clic afuera.
@MainActor final class SettingsPresentationTests: XCTestCase {
    func testPanelLeavesTheDimmedWindowVisibleAroundIt() {
        for window in [CGSize(width: 960, height: 640), CGSize(width: 1280, height: 800), CGSize(width: 1512, height: 944), CGSize(width: 2560, height: 1400)] {
            let size = SettingsPresentation.panelSize(window: window)
            XCTAssertLessThan(size.width, window.width - 60)
            XCTAssertLessThan(size.height, window.height - 60)
            XCTAssertGreaterThanOrEqual(size.width, SettingsPresentation.minimumSize.width)
            XCTAssertGreaterThanOrEqual(size.height, SettingsPresentation.minimumSize.height)
            XCTAssertLessThanOrEqual(size.width, SettingsPresentation.maximumSize.width)
            XCTAssertLessThanOrEqual(size.height, SettingsPresentation.maximumSize.height)
        }
    }

    func testSurfacesAreOpaque() throws {
        for color in [SettingsPresentation.sidebarSurface, SettingsPresentation.detailSurface] {
            XCTAssertEqual(try XCTUnwrap(NSColor(color).usingColorSpace(.deviceRGB)).alphaComponent, 1)
        }
    }

    /// El fondo se dibuja completo: nada de lo que hay detrás se ve por debajo del texto, en ningún lado del panel.
    func testRenderedPanelIsSolidAndFillsItsFrame() async throws {
        let geometry = SettingsWindowGeometry()
        geometry.window = CGSize(width: 1280, height: 800)
        let size = SettingsPresentation.panelSize(window: geometry.window)
        let host = NSHostingView(rootView: SettingsModalView(homeViewModel: HomeViewModel(), onClose: {})
            .modifier(SettingsPanelFrame(geometry: geometry)).preferredColorScheme(.dark).tint(.white))
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -3000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<15 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(15)) }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        // Todas las columnas: la línea entre la barra lateral y el detalle mide un punto.
        for x in 0..<bitmap.pixelsWide {
            for y in stride(from: 4, to: bitmap.pixelsHigh - 4, by: 211) {
                XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: x, y: y)).alphaComponent, 1, accuracy: 0.01, "\(x),\(y)")
            }
        }
        if let directory = ProcessInfo.processInfo.environment["SIDEB_LAYOUT_REVIEW_DIR"] {
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("settings.png"))
        }
    }

    func testOnlyClicksOnTheOwnerWindowContentClose() async throws {
        let parent = NSWindow(contentRect: NSRect(x: -4000, y: -3000, width: 1000, height: 700),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 520), styleMask: .titled, backing: .buffered, defer: false)
        let other = NSWindow(contentRect: NSRect(x: -4000, y: -3000, width: 200, height: 200), styleMask: .titled, backing: .buffered, defer: false)
        for window in [parent, sheet, other] { window.isReleasedWhenClosed = false }
        let view = SettingsOutsideClickView()
        sheet.contentView?.addSubview(view)
        let inside = NSPoint(x: 20, y: 20), titlebar = NSPoint(x: 20, y: parent.frame.height - 4)
        XCTAssertFalse(view.closesSettings(clickIn: parent, at: inside), "Sin hoja presentada no hay nada que cerrar")
        parent.orderFrontRegardless()
        parent.beginSheet(sheet, completionHandler: nil)
        for _ in 0..<100 where sheet.sheetParent == nil { try await Task.sleep(for: .milliseconds(10)) }
        defer { parent.endSheet(sheet); view.stop(); for window in [parent, sheet, other] { window.close() } }
        XCTAssertTrue(view.closesSettings(clickIn: parent, at: inside))
        XCTAssertFalse(view.closesSettings(clickIn: sheet, at: inside))
        XCTAssertFalse(view.closesSettings(clickIn: other, at: inside))
        XCTAssertFalse(view.closesSettings(clickIn: parent, at: titlebar), "La barra de título sigue moviendo y cerrando la ventana")
    }

    func testEscapeClosesWithoutAnyFocusedControl() async throws {
        var closed = 0
        let host = NSHostingView(rootView: SettingsModalView(homeViewModel: HomeViewModel(), onClose: { closed += 1 }))
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -3000, width: 900, height: 600), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.close() }
        for _ in 0..<10 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(15)) }
        window.makeFirstResponder(nil)
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        XCTAssertTrue(window.performKeyEquivalent(with: escape))
        for _ in 0..<5 where closed == 0 { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(closed, 1)
    }

    func testUpdateDialogHasOneOwnerAtATime() throws {
        let service = UpdateService(preferences: try XCTUnwrap(UserDefaults(suiteName: "settings-presentation-\(UUID().uuidString)")))
        let window = service.sheetBinding(inSettings: false), settings = service.sheetBinding(inSettings: true)
        service.isSheetPresented = true
        XCTAssertTrue(window.wrappedValue); XCTAssertFalse(settings.wrappedValue)
        service.isSettingsOpen = true
        XCTAssertFalse(window.wrappedValue); XCTAssertTrue(settings.wrappedValue)
        window.wrappedValue = false
        XCTAssertTrue(service.isSheetPresented, "La ventana no puede cerrar el diálogo que muestra Configuración")
        settings.wrappedValue = false
        XCTAssertFalse(service.isSheetPresented)
    }
}
