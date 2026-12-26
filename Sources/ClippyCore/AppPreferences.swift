import CoreGraphics
import Foundation
import Observation

public enum CompanionStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case paperclip
    case buddy
    case robot
    case cat
    case ghost
    case minimal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .paperclip: return "Clip"
        case .buddy: return "Pip"
        case .robot: return "Bot"
        case .cat: return "Cat"
        case .ghost: return "Ghost"
        case .minimal: return "Minimal"
        }
    }
}

/// Size of the floating character. The window is larger than the circle to leave room for its pills.
public enum CompanionSize: String, CaseIterable, Codable, Identifiable, Sendable {
    case small
    case medium
    case large

    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }

    public var diameter: CGFloat {
        switch self {
        case .small: return 40
        case .medium: return 50
        case .large: return 62
        }
    }

    public var windowSize: CGSize {
        switch self {
        case .small: return CGSize(width: 84, height: 80)
        case .medium: return CGSize(width: 90, height: 90)
        case .large: return CGSize(width: 96, height: 102)
        }
    }
}

public enum ClippyTheme: String, CaseIterable, Codable, Identifiable, Sendable {
    case cobalt
    case coral
    case amber
    case mint
    case violet
    case rose
    case graphite

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cobalt: return "Cobalt"
        case .coral: return "Coral"
        case .amber: return "Amber"
        case .mint: return "Mint"
        case .violet: return "Violet"
        case .rose: return "Rose"
        case .graphite: return "Graphite"
        }
    }
}

@MainActor
@Observable
public final class AppPreferences {
    private enum Keys {
        static let isCompanionVisible = "clippy.isCompanionVisible"
        static let companionStyle = "clippy.companionStyle"
        static let companionSize = "clippy.companionSize"
        static let theme = "clippy.theme"
        static let companionOriginX = "clippy.companionOriginX"
        static let companionOriginY = "clippy.companionOriginY"
        static let hasCompanionOrigin = "clippy.hasCompanionOrigin"
        static let hotKeyKeyCode = "clippy.hotKeyKeyCode"
        static let hotKeyModifiers = "clippy.hotKeyModifiers"
        static let hasHotKey = "clippy.hasHotKey"
        static let autoHideOnSubmit = "clippy.autoHideOnSubmit"
        static let isOverlayPinned = "clippy.isOverlayPinned"
        static let autoCheckUpdates = "clippy.autoCheckUpdates"
        static let customUpdateRepo = "clippy.customUpdateRepo"
        static let lastUpdateCheckTimestamp = "clippy.lastUpdateCheckTimestamp"
        static let soundEffectsEnabled = "clippy.soundEffectsEnabled"
        static let calendarWhispersEnabled = "clippy.calendarWhispersEnabled"
        static let calendarLeadMinutes = "clippy.calendarLeadMinutes"
        static let calendarReminderStages = "clippy.calendarReminderStages"
        static let useCustomAvatar = "clippy.useCustomAvatar"
        static let dailyWrapUpEnabled = "clippy.dailyWrapUpEnabled"
        static let dailyWrapUpHour = "clippy.dailyWrapUpHour"
        static let lastWrapUpDateKey = "clippy.lastWrapUpDateKey"
        static let morningKickoffEnabled = "clippy.morningKickoffEnabled"
        static let morningKickoffHour = "clippy.morningKickoffHour"
        static let lastMorningKickoffDateKey = "clippy.lastMorningKickoffDateKey"
        static let hasCompletedOnboarding = "clippy.hasCompletedOnboarding"
        static let nowTaskID = "clippy.nowTaskID"
        static let showsNowTaskLabel = "clippy.showsNowTaskLabel"
        static let nowCheckInsEnabled = "clippy.nowCheckInsEnabled"
        static let afterMeetingPromptEnabled = "clippy.afterMeetingPromptEnabled"
        static let dayPlan = "clippy.dayPlan"
        static let aiModeEnabled = "clippy.aiModeEnabled"
        static let aiProviderRawValue = "clippy.aiProviderRawValue"
        static let aiModelName = "clippy.aiModelName"
        static let aiCustomBaseURL = "clippy.aiCustomBaseURL"
    }

    private let defaults: UserDefaults

    public var isCompanionVisible: Bool {
        didSet { defaults.set(isCompanionVisible, forKey: Keys.isCompanionVisible) }
    }

    public var companionStyle: CompanionStyle {
        didSet { defaults.set(companionStyle.rawValue, forKey: Keys.companionStyle) }
    }

    public var companionSize: CompanionSize {
        didSet { defaults.set(companionSize.rawValue, forKey: Keys.companionSize) }
    }

    public var theme: ClippyTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }

    public var companionOrigin: CGPoint? {
        didSet {
            if let origin = companionOrigin {
                defaults.set(Double(origin.x), forKey: Keys.companionOriginX)
                defaults.set(Double(origin.y), forKey: Keys.companionOriginY)
                defaults.set(true, forKey: Keys.hasCompanionOrigin)
            } else {
                defaults.set(false, forKey: Keys.hasCompanionOrigin)
            }
        }
    }

    public var hotKey: HotKeySpec {
        didSet {
            defaults.set(Int(hotKey.keyCode), forKey: Keys.hotKeyKeyCode)
            defaults.set(Int(hotKey.carbonModifiers), forKey: Keys.hotKeyModifiers)
            defaults.set(true, forKey: Keys.hasHotKey)
        }
    }

    public var autoHideOnSubmit: Bool {
        didSet { defaults.set(autoHideOnSubmit, forKey: Keys.autoHideOnSubmit) }
    }

    public var isOverlayPinned: Bool {
        didSet { defaults.set(isOverlayPinned, forKey: Keys.isOverlayPinned) }
    }

    public var autoCheckUpdates: Bool {
        didSet { defaults.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates) }
    }

    public var customUpdateRepo: String {
        didSet { defaults.set(customUpdateRepo, forKey: Keys.customUpdateRepo) }
    }

    public var lastUpdateCheckDate: Date? {
        didSet {
            if let date = lastUpdateCheckDate {
                defaults.set(date.timeIntervalSince1970, forKey: Keys.lastUpdateCheckTimestamp)
            } else {
                defaults.removeObject(forKey: Keys.lastUpdateCheckTimestamp)
            }
        }
    }

    public var soundEffectsEnabled: Bool {
        didSet { defaults.set(soundEffectsEnabled, forKey: Keys.soundEffectsEnabled) }
    }

    public var calendarWhispersEnabled: Bool {
        didSet { defaults.set(calendarWhispersEnabled, forKey: Keys.calendarWhispersEnabled) }
    }

    public var calendarLeadMinutes: Int {
        didSet { defaults.set(calendarLeadMinutes, forKey: Keys.calendarLeadMinutes) }
    }

    public var calendarReminderStages: [MeetingWhisperStage] {
        didSet {
            let normalized = Array(Set(calendarReminderStages)).sorted()
            let finalStages = normalized.isEmpty ? [.startingNow] : normalized
            if finalStages != calendarReminderStages {
                calendarReminderStages = finalStages
                return
            }
            defaults.set(finalStages.map(\.rawValue), forKey: Keys.calendarReminderStages)
        }
    }

    public func toggleCalendarReminderStage(_ stage: MeetingWhisperStage) {
        var current = Set(calendarReminderStages)
        if current.contains(stage) {
            guard current.count > 1 else { return }
            current.remove(stage)
        } else {
            current.insert(stage)
        }
        calendarReminderStages = current.sorted()
    }

    public var useCustomAvatar: Bool {
        didSet { defaults.set(useCustomAvatar, forKey: Keys.useCustomAvatar) }
    }

    public var dailyWrapUpEnabled: Bool {
        didSet { defaults.set(dailyWrapUpEnabled, forKey: Keys.dailyWrapUpEnabled) }
    }

    public var dailyWrapUpHour: Int {
        didSet {
            let clamped = min(max(dailyWrapUpHour, 12), 23)
            if clamped != dailyWrapUpHour {
                dailyWrapUpHour = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.dailyWrapUpHour)
        }
    }

    public var lastWrapUpDateKey: String {
        didSet { defaults.set(lastWrapUpDateKey, forKey: Keys.lastWrapUpDateKey) }
    }

    public var morningKickoffEnabled: Bool {
        didSet { defaults.set(morningKickoffEnabled, forKey: Keys.morningKickoffEnabled) }
    }

    public var morningKickoffHour: Int {
        didSet {
            let clamped = min(max(morningKickoffHour, 6), 11)
            if clamped != morningKickoffHour {
                morningKickoffHour = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.morningKickoffHour)
        }
    }

    public var lastMorningKickoffDateKey: String {
        didSet { defaults.set(lastMorningKickoffDateKey, forKey: Keys.lastMorningKickoffDateKey) }
    }

    public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    /// The one task the user said they're doing now.
    public var nowTaskID: UUID? {
        didSet { defaults.set(nowTaskID?.uuidString, forKey: Keys.nowTaskID) }
    }

    public var showsNowTaskLabel: Bool {
        didSet { defaults.set(showsNowTaskLabel, forKey: Keys.showsNowTaskLabel) }
    }

    public var nowCheckInsEnabled: Bool {
        didSet { defaults.set(nowCheckInsEnabled, forKey: Keys.nowCheckInsEnabled) }
    }

    public var afterMeetingPromptEnabled: Bool {
        didSet { defaults.set(afterMeetingPromptEnabled, forKey: Keys.afterMeetingPromptEnabled) }
    }

    public var dayPlan: DayPlan? {
        didSet { defaults.set(dayPlan.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.dayPlan) }
    }

    public var aiModeEnabled: Bool {
        didSet { defaults.set(aiModeEnabled, forKey: Keys.aiModeEnabled) }
    }

    public var aiProviderRawValue: String {
        didSet { defaults.set(aiProviderRawValue, forKey: Keys.aiProviderRawValue) }
    }

    public var aiModelName: String {
        didSet { defaults.set(aiModelName, forKey: Keys.aiModelName) }
    }

    public var aiCustomBaseURL: String {
        didSet { defaults.set(aiCustomBaseURL, forKey: Keys.aiCustomBaseURL) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.isCompanionVisible) != nil {
            self.isCompanionVisible = defaults.bool(forKey: Keys.isCompanionVisible)
        } else {
            self.isCompanionVisible = true
        }

        if let rawStyle = defaults.string(forKey: Keys.companionStyle),
           let parsedStyle = CompanionStyle(rawValue: rawStyle) {
            self.companionStyle = parsedStyle
        } else {
            self.companionStyle = .paperclip
        }

        self.companionSize = defaults.string(forKey: Keys.companionSize).flatMap(CompanionSize.init(rawValue:)) ?? .small

        if let rawTheme = defaults.string(forKey: Keys.theme),
           let parsedTheme = ClippyTheme(rawValue: rawTheme) {
            self.theme = parsedTheme
        } else {
            self.theme = .cobalt
        }

        if defaults.bool(forKey: Keys.hasCompanionOrigin) {
            let x = defaults.double(forKey: Keys.companionOriginX)
            let y = defaults.double(forKey: Keys.companionOriginY)
            self.companionOrigin = CGPoint(x: x, y: y)
        } else {
            self.companionOrigin = nil
        }

        if defaults.bool(forKey: Keys.hasHotKey) {
            let keyCode = UInt32(max(0, defaults.integer(forKey: Keys.hotKeyKeyCode)))
            let modifiers = UInt32(max(0, defaults.integer(forKey: Keys.hotKeyModifiers)))
            let spec = HotKeySpec(keyCode: keyCode, carbonModifiers: modifiers)
            self.hotKey = spec.isValid ? spec : .default
        } else {
            self.hotKey = .default
        }

        if defaults.object(forKey: Keys.autoHideOnSubmit) != nil {
            self.autoHideOnSubmit = defaults.bool(forKey: Keys.autoHideOnSubmit)
        } else {
            self.autoHideOnSubmit = true
        }

        if defaults.object(forKey: Keys.isOverlayPinned) != nil {
            self.isOverlayPinned = defaults.bool(forKey: Keys.isOverlayPinned)
        } else {
            self.isOverlayPinned = false
        }

        if defaults.object(forKey: Keys.autoCheckUpdates) != nil {
            self.autoCheckUpdates = defaults.bool(forKey: Keys.autoCheckUpdates)
        } else {
            self.autoCheckUpdates = true
        }

        self.customUpdateRepo = defaults.string(forKey: Keys.customUpdateRepo) ?? ""

        if defaults.object(forKey: Keys.lastUpdateCheckTimestamp) != nil {
            self.lastUpdateCheckDate = Date(
                timeIntervalSince1970: defaults.double(forKey: Keys.lastUpdateCheckTimestamp)
            )
        } else {
            self.lastUpdateCheckDate = nil
        }

        if defaults.object(forKey: Keys.soundEffectsEnabled) != nil {
            self.soundEffectsEnabled = defaults.bool(forKey: Keys.soundEffectsEnabled)
        } else {
            self.soundEffectsEnabled = true
        }

        if defaults.object(forKey: Keys.calendarWhispersEnabled) != nil {
            self.calendarWhispersEnabled = defaults.bool(forKey: Keys.calendarWhispersEnabled)
        } else {
            self.calendarWhispersEnabled = false
        }

        let storedLead = defaults.integer(forKey: Keys.calendarLeadMinutes)
        self.calendarLeadMinutes = (1...15).contains(storedLead) ? storedLead : 3

        if let rawStages = defaults.array(forKey: Keys.calendarReminderStages) as? [Int] {
            let parsed = Array(Set(rawStages.compactMap(MeetingWhisperStage.init(rawValue:)))).sorted()
            self.calendarReminderStages = parsed.isEmpty ? MeetingWhisperStage.defaultStages : parsed
        } else {
            self.calendarReminderStages = MeetingWhisperStage.defaultStages
        }

        if defaults.object(forKey: Keys.useCustomAvatar) != nil {
            self.useCustomAvatar = defaults.bool(forKey: Keys.useCustomAvatar)
        } else {
            self.useCustomAvatar = false
        }

        if defaults.object(forKey: Keys.dailyWrapUpEnabled) != nil {
            self.dailyWrapUpEnabled = defaults.bool(forKey: Keys.dailyWrapUpEnabled)
        } else {
            self.dailyWrapUpEnabled = true
        }

        let storedWrapUpHour = defaults.integer(forKey: Keys.dailyWrapUpHour)
        self.dailyWrapUpHour = (12...23).contains(storedWrapUpHour) ? storedWrapUpHour : 18

        self.lastWrapUpDateKey = defaults.string(forKey: Keys.lastWrapUpDateKey) ?? ""

        if defaults.object(forKey: Keys.morningKickoffEnabled) != nil {
            self.morningKickoffEnabled = defaults.bool(forKey: Keys.morningKickoffEnabled)
        } else {
            self.morningKickoffEnabled = true
        }

        let storedMorningHour = defaults.integer(forKey: Keys.morningKickoffHour)
        self.morningKickoffHour = (6...11).contains(storedMorningHour) ? storedMorningHour : 9

        self.lastMorningKickoffDateKey = defaults.string(forKey: Keys.lastMorningKickoffDateKey) ?? ""

        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        self.nowTaskID = defaults.string(forKey: Keys.nowTaskID).flatMap(UUID.init(uuidString:))
        self.showsNowTaskLabel = defaults.object(forKey: Keys.showsNowTaskLabel) as? Bool ?? true
        self.nowCheckInsEnabled = defaults.object(forKey: Keys.nowCheckInsEnabled) as? Bool ?? true
        self.afterMeetingPromptEnabled = defaults.object(forKey: Keys.afterMeetingPromptEnabled) as? Bool ?? true
        self.dayPlan = defaults.data(forKey: Keys.dayPlan)
            .flatMap { try? JSONDecoder().decode(DayPlan.self, from: $0) }

        if defaults.object(forKey: Keys.aiModeEnabled) != nil {
            self.aiModeEnabled = defaults.bool(forKey: Keys.aiModeEnabled)
        } else {
            self.aiModeEnabled = false
        }

        self.aiProviderRawValue = defaults.string(forKey: Keys.aiProviderRawValue) ?? "gemini"
        self.aiModelName = defaults.string(forKey: Keys.aiModelName) ?? ""
        self.aiCustomBaseURL = defaults.string(forKey: Keys.aiCustomBaseURL) ?? "http://localhost:11434"
    }
}
