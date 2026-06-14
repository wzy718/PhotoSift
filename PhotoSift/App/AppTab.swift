import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case project
    case timeline
    case moments
    case arena
    case trash
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .project:
            return "项目"
        case .timeline:
            return "时间线"
        case .moments:
            return "同一瞬间"
        case .arena:
            return "擂台"
        case .trash:
            return "删除篮"
        case .settings:
            return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .project:
            return "folder"
        case .timeline:
            return "calendar"
        case .moments:
            return "rectangle.stack"
        case .arena:
            return "arrow.left.and.right.square"
        case .trash:
            return "trash"
        case .settings:
            return "gearshape"
        }
    }

    @ViewBuilder
    func content() -> some View {
        switch self {
        case .project:
            ProjectDashboardView()
        case .timeline:
            TimelineView()
        case .moments:
            MomentGroupsView()
        case .arena:
            ArenaView()
        case .trash:
            ReviewTrashView()
        case .settings:
            SettingsView()
        }
    }
}

