import AppIntents
import SwiftData

enum PinkHousePage: String, AppEnum, Identifiable {
    // Raw values are persisted by Shortcuts. House is currently hidden in the shipping UI.
    case wardrobe, depositPlan, timeHall, me, petHome, petChat
    case magicSticker, outfitJournal, wealth, calendar, recycleBin
    case dailyCheckIn, wardrobeSettings, systemSettings, magicTasks, themeSkins, vip, backup

    var id: String { rawValue }

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pink House Page"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .wardrobe: "Wardrobe", .depositPlan: "Final Payments", .timeHall: "Time Hall",
        .me: "Profile", .petHome: "Pet Care", .petChat: "Pet Chat",
        .magicSticker: "DIY Outfits", .outfitJournal: "Outfit Journal",
        .wealth: "Savings", .calendar: "Dress Calendar", .recycleBin: "Recycle Bin",
        .dailyCheckIn: "Daily Check-In", .wardrobeSettings: "Wardrobe Settings",
        .systemSettings: "System Settings", .magicTasks: "Usage Guide",
        .themeSkins: "Theme Skins", .vip: "VIP", .backup: "Backup and Restore"
    ]

    var feature: AppFeatureID? { AppFeatureID(rawValue: rawValue) }

    @MainActor func checkAccess() throws {
        if let feature { try PinkHouseIntentAccess.require(feature) }
        if self == .backup, !FeatureUnlockManager.shared.canAccess(.dataBackup) {
            throw PinkHouseIntentError.featureUnavailable
        }
    }
}

enum PinkHouseIntentError: Error, CustomLocalizedStringResourceConvertible {
    case featureUnavailable, clothingUnavailable, emptySearch, storeUnavailable, finishEditing

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .featureUnavailable: "This feature is hidden or locked. Check its availability in Pink House."
        case .clothingUnavailable: "This garment is no longer available in your wardrobe."
        case .emptySearch: "Enter a garment or brand name to search."
        case .storeUnavailable: "Wardrobe data is temporarily unavailable. Try again in Pink House."
        case .finishEditing: "Finish the current clothing edit in Pink House first."
        }
    }
}

enum PinkHouseIntentAccess {
    @MainActor static func require(_ feature: AppFeatureID) throws {
        let descriptor = AppFeatureRegistry.descriptor(for: feature)
        guard descriptor.isAvailableInUI, descriptor.isUnlocked else {
            throw PinkHouseIntentError.featureUnavailable
        }
    }
}

struct OpenPinkHousePageIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Pink House Page"
    static let openAppWhenRun = true
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Page") var page: PinkHousePage

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$page)") }

    @MainActor func perform() async throws -> some IntentResult {
        try page.checkAccess()
        try PinkHouseIntentNavigation.shared.enqueue(.page(page))
        return .result()
    }
}

struct CreatePinkHouseClothingIntent: AppIntent {
    static let title: LocalizedStringResource = "Open New Garment Form"
    static let description = IntentDescription("Open the wardrobe editor to add a garment. Resume an unfinished draft if one exists.")
    static let openAppWhenRun = true
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @MainActor func perform() async throws -> some IntentResult {
        try PinkHouseIntentAccess.require(.wardrobe)
        try PinkHouseIntentNavigation.shared.enqueue(.wardrobe(.create))
        return .result()
    }
}

struct OpenPinkHouseClothingIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Garment"
    static let openAppWhenRun = true
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Garment") var target: PinkHouseClothingEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$target) in the wardrobe") }

    @MainActor func perform() async throws -> some IntentResult {
        try PinkHouseIntentAccess.require(.wardrobe)
        guard try PinkHouseClothingQuery().lookup([target.id]).first != nil else {
            throw PinkHouseIntentError.clothingUnavailable
        }
        try PinkHouseIntentNavigation.shared.enqueue(.wardrobe(.detail(target.id)))
        return .result()
    }
}

struct FindPinkHouseClothingIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Wardrobe"
    static let description = IntentDescription("Find up to 50 garments by garment or brand name. Returns garments for use in other shortcut actions.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Name or Brand") var term: String

    static var parameterSummary: some ParameterSummary { Summary("Search the wardrobe for \(\.$term)") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[PinkHouseClothingEntity]> & ProvidesDialog {
        let key = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw PinkHouseIntentError.emptySearch }
        let garments = try PinkHouseClothingQuery().search(key)
        if garments.isEmpty {
            return .result(value: garments, dialog: "No matching garments.")
        }
        return .result(value: garments, dialog: "Returned \(garments.count) matching garments.")
    }
}

struct CountPinkHouseClothingIntent: AppIntent {
    static let title: LocalizedStringResource = "Count Wardrobe Records"
    static let description = IntentDescription("Count non-deleted wardrobe records, including reservations. Each record counts once.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        try PinkHouseIntentAccess.require(.wardrobe)
        let context = try PinkHouseClothingQuery.readContext()
        let count = try context.fetchCount(FetchDescriptor<Clothing>(predicate: #Predicate { $0.deletedAt == nil }))
        return .result(value: count, dialog: "Your wardrobe has \(count) records.")
    }
}

struct GetPinkHouseUnpaidClothingIntent: AppIntent {
    static let title: LocalizedStringResource = "Find Garments with Unpaid Balances"
    static let description = IntentDescription("List garments with a remaining final payment. Does not make payments or return prices.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[PinkHouseClothingEntity]> & ProvidesDialog {
        try PinkHouseIntentAccess.require(.wardrobe)
        try PinkHouseIntentAccess.require(.depositPlan)
        let garments = try PinkHouseClothingQuery.unpaid(in: PinkHouseClothingQuery.readContext())
        return .result(value: garments, dialog: "\(garments.count) garments have an unpaid balance.")
    }
}

struct PinkHouseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenPinkHousePageIntent(),
            phrases: ["Open \(\.$page) in \(.applicationName)"],
            shortTitle: "Open Page",
            systemImageName: "rectangle.on.rectangle"
        )
        AppShortcut(
            intent: CreatePinkHouseClothingIntent(),
            phrases: ["Add a garment in \(.applicationName)"],
            shortTitle: "Add Garment",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: FindPinkHouseClothingIntent(),
            phrases: ["Search my wardrobe in \(.applicationName)"],
            shortTitle: "Search Wardrobe",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: CountPinkHouseClothingIntent(),
            phrases: ["Count wardrobe records in \(.applicationName)"],
            shortTitle: "Wardrobe Count",
            systemImageName: "cabinet"
        )
        AppShortcut(
            intent: GetPinkHouseUnpaidClothingIntent(),
            phrases: ["Check unpaid garments in \(.applicationName)"],
            shortTitle: "Unpaid Garments",
            systemImageName: "calendar.badge.exclamationmark"
        )
    }
}
