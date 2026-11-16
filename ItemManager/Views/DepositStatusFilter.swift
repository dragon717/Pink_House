import Foundation

enum DepositStatusFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "all"
    case owned = "owned"
    case fullPaymentReservation = "fullPaymentReservation"
    case depositPlan = "depositPlan"
    case sold = "sold"

    var id: String { rawValue }

    /// 筛选、后台快照和显示缓存共用状态判定；历史尾款金额不代表仍未付清。
    nonisolated func includes(_ kind: ClothingReservationKind) -> Bool {
        switch self {
        case .all: return true
        case .owned: return kind == .owned
        case .fullPaymentReservation: return kind == .fullPaymentReservation
        case .depositPlan: return kind == .depositPlan
        case .sold: return kind == .sold
        }
    }

    var displayName: String {
        switch self {
        case .all: return "全部".appLocalized
        case .owned: return "已拥有".appLocalized
        case .fullPaymentReservation: return "全款预约".appLocalized
        case .depositPlan: return "心愿尾款".appLocalized
        case .sold: return "已售出".appLocalized
        }
    }

    var iconName: String {
        switch self {
        case .all: return "heart"
        case .owned: return "checkmark.seal"
        case .fullPaymentReservation: return "creditcard"
        case .depositPlan: return "heart.fill"
        case .sold: return "tag.slash"
        }
    }
}
