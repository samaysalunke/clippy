import Carbon.HIToolbox
import ClippyCore
import Foundation
import Testing

@Suite("HotKeySpec & AppPreferences")
@MainActor
struct HotKeySpecTests {
    @Test("Default shortcut is Option+P")
    func defaultShortcut() {
        #expect(HotKeySpec.default.isValid)
        #expect(HotKeySpec.default.displayString == "⌥P")
    }

    @Test("Formats modifiers in canonical macOS order ⌃⌥⇧⌘")
    func canonicalModifierOrder() {
        let spec = HotKeySpec(
            keyCode: UInt32(kVK_Space),
            carbonModifiers: HotKeySpec.cmdMask | HotKeySpec.shiftMask | HotKeySpec.optionMask | HotKeySpec.controlMask
        )
        #expect(spec.isValid)
        #expect(spec.displayString == "⌃⌥⇧⌘Space")
    }

    @Test("Rejects bare keys, Shift-only keys, and Escape/Return")
    func rejectsInvalidCombos() {
        let bareP = HotKeySpec(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: 0)
        #expect(!bareP.isValid)

        let shiftOnlyP = HotKeySpec(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: HotKeySpec.shiftMask)
        #expect(!shiftOnlyP.isValid)

        let optionEsc = HotKeySpec(keyCode: UInt32(kVK_Escape), carbonModifiers: HotKeySpec.optionMask)
        #expect(!optionEsc.isValid)

        let cmdReturn = HotKeySpec(keyCode: UInt32(kVK_Return), carbonModifiers: HotKeySpec.cmdMask)
        #expect(!cmdReturn.isValid)
    }

    @Test("Persists AppPreferences including visibility, avatar, theme, origin, and hotkey")
    func preferencesPersistenceRoundTrip() {
        let suiteName = "com.samaysalunke.clippy.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(CompanionStyle.allCases.count == 6)
        #expect(ClippyTheme.allCases.count == 7)

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.isCompanionVisible == true)
        #expect(prefs.companionStyle == .paperclip)
        #expect(prefs.theme == .cobalt)
        #expect(prefs.hotKey == .default)
        #expect(prefs.autoHideOnSubmit == true)

        let customKey = HotKeySpec(
            keyCode: UInt32(kVK_ANSI_T),
            carbonModifiers: HotKeySpec.controlMask | HotKeySpec.optionMask
        )
        prefs.isCompanionVisible = false
        prefs.companionStyle = .cat
        prefs.theme = .coral
        prefs.companionOrigin = CGPoint(x: 420, y: 180)
        prefs.hotKey = customKey
        prefs.autoHideOnSubmit = false
        prefs.isOverlayPinned = true

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.isCompanionVisible == false)
        #expect(reloaded.companionStyle == .cat)
        #expect(reloaded.theme == .coral)
        #expect(reloaded.companionOrigin == CGPoint(x: 420, y: 180))
        #expect(reloaded.hotKey == customKey)
        #expect(reloaded.autoHideOnSubmit == false)
        #expect(reloaded.isOverlayPinned == true)
    }
}
