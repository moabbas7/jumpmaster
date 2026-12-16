import CoreGraphics
import Foundation
import JumpmasterCore
import Testing

@Test func reconnectStartsAtOnceThenBacksOffThenStops() {
    var p = ReconnectPolicy()
    #expect(p.next() == 0)  // a dropped connection is retried immediately
    var waits: [TimeInterval] = []
    while let w = p.next() { waits.append(w) }
    #expect(waits == [1, 2, 4, 8])
    #expect(p.next() == nil)  // then the popover shows Retry
    p.reset()
    #expect(p.next() == 0)
}

@Test func theTalkKeyListensOnlyWithAnOpenMicrophone() {
    #expect(TalkStart.decide(.allowed) == .listen)
    #expect(TalkStart.decide(.undecided) == .ask)  // ask and wait; never "Listening" behind a dialog
    #expect(TalkStart.decide(.refused) == .off)
}

@Test func aSettingNoteIsShownBrieflyAndNeverEmpty() {
    #expect(SettingNote(nil) == nil)
    #expect(SettingNote("  ") == nil)
    let now = Date()
    let n = SettingNote("Pointer speed: Slow.", at: now)
    #expect(n?.text == "Pointer speed: Slow.")
    #expect(n?.visible(at: now.addingTimeInterval(1)) == true)
    #expect(n?.visible(at: now.addingTimeInterval(SettingNote.lifetime + 1)) == false)
}

/// Every setting changed by voice or text says so: no request that changes
/// (or refuses to change) a setting may come back without words.
@Test func everySettingRequestHasAConfirmation() {
    var requests: [PrefsSet] = []
    for word in ["slow", "normal", "fast", "slower", "faster"] { requests.append(PrefsSet(pointer_speed: word)) }
    requests.append(PrefsSet(overlay_text: "#FFFFFF", overlay_background: "#163240"))
    requests.append(PrefsSet(overlay_text: "#FFFFFF"))
    requests.append(PrefsSet(overlay_background: "#163240"))
    requests.append(PrefsSet(overlay_text: "#FFFFFF", overlay_background: "#FFFFFF"))  // refused: unreadable
    requests.append(PrefsSet(overlay_reset: true))
    for r in requests {
        for pace in PointerPace.allCases {
            let out = PrefsRequest.apply(r, pace: pace, colors: nil)
            #expect(SettingNote(out.message) != nil, "no confirmation for \(r)")
        }
    }
    #expect(PrefsRequest.apply(PrefsSet(pointer_speed: "slow"), pace: .normal, colors: nil).message == "Pointer speed: Slow.")
}

@Test func failureLinesFromTheBrainAreRecognised() {
    #expect(FailureText.matches("Task failed: no frames captured (Screen Recording permission?)"))
    #expect(FailureText.matches("Task failed"))
    #expect(!FailureText.matches("Stopped by you."))
    #expect(!FailureText.matches("Typed Ada and pressed Search."))
}

// MARK: - The command box is always on the visible screen

private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let icon = CGRect(x: 1100, y: 950, width: 28, height: 24)

@Test func aPopoverUnderTheIconIsAccepted() {
    let popover = CGRect(x: 934, y: 500, width: 360, height: 446)
    #expect(CommandBox.placedOnScreen(window: popover, anchor: icon, screens: [screen]))
}

@Test func aPopoverInTheCornerOfAFullScreenSpaceIsRejected() {
    // Seen live: menu bar hidden, the popover opened at the top-left corner.
    let corner = CGRect(x: 0, y: 982 - 446 - 4, width: 360, height: 446)
    #expect(!CommandBox.placedOnScreen(window: corner, anchor: icon, screens: [screen]))
    // The icon itself is off screen (above the top edge) when the menu bar is hidden.
    let hidden = icon.offsetBy(dx: 0, dy: 40)
    #expect(!CommandBox.placedOnScreen(window: CGRect(x: 934, y: 500, width: 360, height: 446), anchor: hidden, screens: [screen]))
    #expect(CommandBox.presentation(button: hidden, visible: true, screen: screen, notch: nil) == .floating)
    #expect(CommandBox.presentation(button: icon, visible: false, screen: screen, notch: nil) == .floating)
}

@Test func aPopoverHangingOffAnyEdgeOrWithNoAnchorIsRejected() {
    #expect(!CommandBox.placedOnScreen(window: CGRect(x: 1300, y: 500, width: 360, height: 446), anchor: icon, screens: [screen]))
    #expect(!CommandBox.placedOnScreen(window: CGRect(x: 934, y: -40, width: 360, height: 446), anchor: icon, screens: [screen]))
    #expect(!CommandBox.placedOnScreen(window: CGRect(x: 934, y: 500, width: 360, height: 446), anchor: nil, screens: [screen]))
    #expect(!CommandBox.placedOnScreen(window: .zero, anchor: icon, screens: [screen]))
    #expect(!CommandBox.placedOnScreen(window: CGRect(x: 934, y: 500, width: 360, height: 446), anchor: icon, screens: []))
}

@Test func theFloatingBoxIsAlwaysInsideTheVisibleFrame() {
    let size = CGSize(width: 360, height: 446)
    // Full screen with the menu bar hidden, a small screen, a second screen at an offset.
    let frames = [screen, CGRect(x: 0, y: 0, width: 1512, height: 944), CGRect(x: 0, y: 0, width: 800, height: 400),
                  CGRect(x: -1920, y: 200, width: 1920, height: 1080)]
    for v in frames {
        let o = CommandBox.clamped(origin: CommandBox.floatingOrigin(size: size, visibleFrame: v), size: size, visibleFrame: v)
        #expect(o.x >= v.minX && o.x + size.width <= v.maxX)
        #expect(o.y >= v.minY)
        if v.height >= size.height { #expect(o.y + size.height <= v.maxY) }
    }
    // A box left far off screen is brought back.
    let back = CommandBox.clamped(origin: CGPoint(x: -5000, y: 9000), size: size, visibleFrame: screen)
    #expect(screen.contains(CGRect(origin: back, size: size)))
}

@Test func theStopTapUsesAKindThePermissionsAllow() {
    // Accessibility alone (what the app asks for) must still give a working stop.
    #expect(StopTapPlan.order(inputMonitoring: false, accessibility: true) == [.passThrough])
    #expect(StopTapPlan.order(inputMonitoring: true, accessibility: false) == [.listenOnly])
    #expect(StopTapPlan.order(inputMonitoring: true, accessibility: true) == [.listenOnly, .passThrough])
    #expect(StopTapPlan.order(inputMonitoring: false, accessibility: false).isEmpty)
}
