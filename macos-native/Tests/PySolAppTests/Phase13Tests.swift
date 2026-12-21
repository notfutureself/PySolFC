import AppKit
import Testing
@testable import PySolApp

@Test func sidebarControlStaysShownInFullscreen() {
    #expect(SidebarTitlebarButton.showsControl(fullscreen: false))
    #expect(SidebarTitlebarButton.showsControl(fullscreen: true))
}

@Test func sidebarControlFollowsTrafficLightsOnlyInAWindow() {
    #expect(
        SidebarTitlebarButton.followsTrafficLights(
            fullscreen: false,
            lightsShareGameWindow: true,
            anchorMinY: 777,
            themeHeight: 800
        )
    )
    #expect(
        SidebarTitlebarButton.followsTrafficLights(
            fullscreen: true,
            lightsShareGameWindow: true,
            anchorMinY: 777,
            themeHeight: 1073
        ) == false
    )
    // Fullscreen lights live in another window. Converting that frame lands at the origin.
    #expect(
        SidebarTitlebarButton.followsTrafficLights(
            fullscreen: true,
            lightsShareGameWindow: false,
            anchorMinY: 0,
            themeHeight: 1073
        ) == false
    )
    #expect(
        SidebarTitlebarButton.followsTrafficLights(
            fullscreen: false,
            lightsShareGameWindow: false,
            anchorMinY: 0,
            themeHeight: 800
        ) == false
    )
}

@Test func fullscreenSidebarControlStaysOnScreenAtTheTop() {
    let windowed = SidebarTitlebarButton.controlFrame(
        fullscreen: false,
        lightsShareGameWindow: true,
        themeBounds: NSRect(x: 0, y: 0, width: 1200, height: 800),
        anchorInTheme: NSRect(x: 55, y: 777, width: 14, height: 14)
    )
    #expect(windowed == NSRect(x: 77, y: 772, width: 32, height: 24))

    let collapsedLights = NSRect(x: 0, y: 0, width: 14, height: 14)
    let fullscreen = SidebarTitlebarButton.controlFrame(
        fullscreen: true,
        lightsShareGameWindow: false,
        themeBounds: NSRect(x: 0, y: 0, width: 1710, height: 1073),
        anchorInTheme: collapsedLights
    )
    #expect(fullscreen.minX >= 0)
    #expect(fullscreen.minY >= 0)
    #expect(fullscreen.maxX <= 1710)
    #expect(fullscreen.maxY <= 1073)
    #expect(fullscreen.minY > 1073 * 0.5)
    #expect(fullscreen.maxY < 1073)
    #expect(fullscreen.width == SidebarTitlebarButton.buttonSize.width)
    #expect(fullscreen.height == SidebarTitlebarButton.buttonSize.height)
    // The collapsed traffic-light frame must not park the button on the bottom edge.
    #expect(fullscreen.minY > 40)
    #expect(fullscreen.origin != NSPoint(x: 22, y: -5))
}
