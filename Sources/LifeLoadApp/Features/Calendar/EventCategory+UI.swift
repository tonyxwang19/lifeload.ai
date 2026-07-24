import LifeLoadCore

extension EventCategory {
    var label: String {
        switch self {
        case .training: "训练"
        case .work: "工作"
        case .meeting: "会议"
        case .travel: "通勤/旅行"
        case .recovery: "恢复"
        case .personal: "个人事务"
        case .unknown: "未分类"
        }
    }
}
