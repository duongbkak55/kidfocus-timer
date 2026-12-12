// Port của domain/model/TimerSettings.kt

/// Cài đặt của ứng dụng. `pinHash` là SHA-256 hex của mã PIN phụ huynh (iOS lưu trong Keychain).
public struct TimerSettings: Sendable, Equatable {
    public var focusDurationMinutes: Int
    public var breakDurationMinutes: Int
    public var appTheme: AppTheme
    public var pinHash: String?
    public var onboardingCompleted: Bool
    public var soundEnabled: Bool
    public var vibrationEnabled: Bool
    public var dailyGoalMinutes: Int
    public var geminiApiKey: String?
    public var learningAgeBand: String
    public var calmModeEnabled: Bool
    public var keepScreenOnEnabled: Bool
    public var allowLockScreenChildLog: Bool
    public var allowChildExtendFocus: Bool
    public var maxExtraFocusMinutes: Int
    public var activeChildProfileId: String

    public init(
        focusDurationMinutes: Int = TimerSettings.defaultFocusMinutes,
        breakDurationMinutes: Int = TimerSettings.defaultBreakMinutes,
        appTheme: AppTheme = .ocean,
        pinHash: String? = nil,
        onboardingCompleted: Bool = false,
        soundEnabled: Bool = true,
        vibrationEnabled: Bool = true,
        dailyGoalMinutes: Int = TimerSettings.defaultDailyGoalMinutes,
        geminiApiKey: String? = nil,
        learningAgeBand: String = TimerSettings.defaultLearningAgeBand,
        calmModeEnabled: Bool = false,
        keepScreenOnEnabled: Bool = true,
        allowLockScreenChildLog: Bool = true,
        allowChildExtendFocus: Bool = true,
        maxExtraFocusMinutes: Int = TimerSettings.defaultMaxExtraFocusMinutes,
        activeChildProfileId: String = TimerSettings.defaultChildProfileId
    ) {
        self.focusDurationMinutes = focusDurationMinutes
        self.breakDurationMinutes = breakDurationMinutes
        self.appTheme = appTheme
        self.pinHash = pinHash
        self.onboardingCompleted = onboardingCompleted
        self.soundEnabled = soundEnabled
        self.vibrationEnabled = vibrationEnabled
        self.dailyGoalMinutes = dailyGoalMinutes
        self.geminiApiKey = geminiApiKey
        self.learningAgeBand = learningAgeBand
        self.calmModeEnabled = calmModeEnabled
        self.keepScreenOnEnabled = keepScreenOnEnabled
        self.allowLockScreenChildLog = allowLockScreenChildLog
        self.allowChildExtendFocus = allowChildExtendFocus
        self.maxExtraFocusMinutes = maxExtraFocusMinutes
        self.activeChildProfileId = activeChildProfileId
    }

    /// true nếu phụ huynh đã đặt PIN khóa cài đặt.
    public var hasPinSet: Bool { pinHash != nil }

    public var focusDurationSeconds: Int { focusDurationMinutes * 60 }
    public var breakDurationSeconds: Int { breakDurationMinutes * 60 }

    public static let defaultFocusMinutes = 25
    public static let defaultBreakMinutes = 5
    public static let minFocusMinutes = 5
    public static let maxFocusMinutes = 120
    public static let defaultMaxExtraFocusMinutes = 30
    public static let minBreakMinutes = 1
    public static let maxBreakMinutes = 30
    public static let defaultDailyGoalMinutes = 60
    public static let minDailyGoalMinutes = 30
    public static let maxDailyGoalMinutes = 240
    public static let defaultLearningAgeBand = AgeBand.defaultId
    public static let defaultChildProfileId = "default"
}
