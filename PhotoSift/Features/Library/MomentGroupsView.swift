import SwiftUI

struct MomentGroupsView: View {
    @Environment(PhotoLibraryStore.self) private var library

    private var groups: [[PhotoBundle]] {
        library.momentGroups
            .filter { $0.count > 1 }
            .sorted(by: sortGroups(lhs:rhs:))
    }

    private var emptyStateTitle: String {
        if !library.hasActiveProject {
            return "还没有可折叠的相似组"
        }

        if library.bundles.isEmpty {
            return "继续扫描后再来看相似组"
        }

        return "这批照片里还没有形成相似组"
    }

    private var emptyStateMessage: String {
        if !library.hasActiveProject {
            return "导入连拍或同角度照片后，这里会把它们放在同一组里。"
        }

        if library.bundles.isEmpty {
            return "当前项目来源已经记住了。把照片继续扫出来后，这里才会把连拍和同角度内容折叠起来。"
        }

        return library.projectMode == .travel
            ? "当前更适合先回时间线按天粗看，遇到重复或连拍时再回来集中处理。"
            : "当前还没有两张以上的相似候选。可以先去时间线逐张看，或者手动把两张照片加入对比。"
    }

    private var emptyStateActionTitle: String {
        if !library.hasActiveProject {
            return "导入照片"
        }

        if library.bundles.isEmpty {
            return library.scanActionTitle
        }

        return "打开时间线"
    }

    private var emptyStateActionSystemImage: String {
        if !library.hasActiveProject {
            return "folder.badge.plus"
        }

        if library.bundles.isEmpty {
            return "arrow.clockwise"
        }

        return AppTab.timeline.systemImage
    }

    private func emptyStateAction() {
        if !library.hasActiveProject {
            library.presentFolderImporter()
            return
        }

        if library.bundles.isEmpty {
            library.rescanCurrentProject()
            return
        }

        library.navigateToTab(.timeline)
    }

    var body: some View {
        Group {
            if groups.isEmpty {
                EmptyLibraryView(
                    title: emptyStateTitle,
                    message: emptyStateMessage,
                    actionTitle: emptyStateActionTitle,
                    actionSystemImage: emptyStateActionSystemImage,
                    action: emptyStateAction
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        groupModeGuide

                        ForEach(groups, id: \.self) { group in
                            MomentGroupRow(group: group)
                        }
                    }
                    .padding(28)
                }
            }
        }
        .navigationTitle("同一瞬间")
    }

    private var groupModeGuide: some View {
        MomentModeGuideBanner(
            title: library.projectMode == .travel ? "这里适合补看重复和连拍" : "先处理最难选的那几组",
            message: library.projectMode == .travel
                ? "旅行模式下，这一页更像补刀位：把连拍、重复和角度很接近的照片集中看一遍。"
                : "摄影师模式下，候选更多、还没决定、问题提示更多的小组会优先排到前面。",
            detail: library.projectMode == .travel
                ? "如果只是想按天扫一遍，先回时间线会更顺。"
                : "当前共有 \(groups.count) 组可比较内容，其中 \(groups.filter { undecidedCount(in: $0) > 0 }.count) 组还没做决定。",
            primaryActionTitle: library.projectMode == .travel ? "打开时间线" : (library.canOpenArenaMeaningfully ? "直接进擂台" : "继续看相似组"),
            primaryAction: {
                library.navigateToTab(library.projectMode == .travel ? .timeline : (library.canOpenArenaMeaningfully ? .arena : .moments))
            },
            secondaryActionTitle: library.projectMode == .travel ? "打开删除篮" : "打开删除篮",
            secondaryAction: { library.navigateToTab(.trash) }
        )
    }

    private func sortGroups(lhs: [PhotoBundle], rhs: [PhotoBundle]) -> Bool {
        switch library.projectMode {
        case .travel:
            return (lhs.first?.capturedAt ?? .distantPast) > (rhs.first?.capturedAt ?? .distantPast)
        case .photographer:
            let lhsScore = photographerGroupScore(for: lhs)
            let rhsScore = photographerGroupScore(for: rhs)

            if lhsScore == rhsScore {
                return (lhs.first?.capturedAt ?? .distantPast) > (rhs.first?.capturedAt ?? .distantPast)
            }

            return lhsScore > rhsScore
        }
    }

    private func photographerGroupScore(for group: [PhotoBundle]) -> Int {
        let undecidedWeight = undecidedCount(in: group) * 100
        let issueWeight = visibleIssueCount(in: group) * 10
        let candidateWeight = group.count * 6
        let rawWeight = group.filter(\.hasRaw).count * 2
        return undecidedWeight + issueWeight + candidateWeight + rawWeight
    }

    private func undecidedCount(in group: [PhotoBundle]) -> Int {
        group.filter { $0.decision == .undecided }.count
    }

    private func visibleIssueCount(in group: [PhotoBundle]) -> Int {
        group.reduce(0) { $0 + library.visibleIssues(for: $1).count }
    }

    private func locationSummary(in group: [PhotoBundle]) -> String? {
        let knownLocations = Array(NSOrderedSet(array: group.filter(\.hasLocation).map(\.locationTitle))) as? [String] ?? []

        guard let first = knownLocations.first else {
            return nil
        }

        if knownLocations.count == 1 {
            return first
        }

        return "\(first) 等 \(knownLocations.count) 个位置"
    }
}

private struct MomentGroupRow: View {
    @Environment(PhotoLibraryStore.self) private var library
    let group: [PhotoBundle]

    private var recommendedBundle: PhotoBundle? {
        library.recommendedBestBundle(in: group)
    }

    private var recommendationSummary: String? {
        library.recommendedBestSummary(in: group)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.first?.title ?? "相似组")
                        .font(.headline)
                    Text(groupSubtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    library.keepRecommendedBundle(in: group)
                } label: {
                    Label("保留推荐", systemImage: "checkmark.circle")
                }
                .buttonStyle(.bordered)
                .disabled(recommendedBundle == nil)

                Button {
                    if let first = group.first {
                        library.openArena(for: first.id)
                    }
                } label: {
                    Label("进擂台比较", systemImage: "arrow.left.and.right.square")
                }
                .buttonStyle(.borderedProminent)
            }

            if let recommendationSummary {
                Label(recommendationSummary, systemImage: "sparkles")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(group) { bundle in
                        VStack(alignment: .leading, spacing: 8) {
                            if recommendedBundle?.id == bundle.id {
                                Label("当前推荐保留", systemImage: "star.bubble")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            } else {
                                Color.clear
                                    .frame(height: 0)
                            }

                            PhotoBundleCard(
                                bundle: bundle,
                                isSelected: library.selectedBundleID == bundle.id,
                                onSelect: { library.selectBundle(bundle.id) },
                                onKeep: { library.updateDecision(for: bundle.id, decision: .keep) },
                                onReject: { library.updateDecision(for: bundle.id, decision: .reject) },
                                onRate: { library.updateRating(for: bundle.id, rating: $0) }
                            )
                        }
                        .frame(width: 220, alignment: .top)
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var groupSubtitle: String {
        let issueCount = group.reduce(0) { $0 + library.visibleIssues(for: $1).count }
        let undecidedCount = group.filter { $0.decision == .undecided }.count

        let parts = [
            "\(group.count) 张候选",
            "\(group.filter(\.hasRaw).count) 张含 RAW",
            locationSummary(in: group),
            undecidedCount > 0 ? "\(undecidedCount) 张未决定" : nil,
            issueCount > 0 ? "\(issueCount) 条提示" : nil
        ]

        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func locationSummary(in group: [PhotoBundle]) -> String? {
        let knownLocations = Array(NSOrderedSet(array: group.filter(\.hasLocation).map(\.locationTitle))) as? [String] ?? []

        guard let first = knownLocations.first else {
            return nil
        }

        if knownLocations.count == 1 {
            return first
        }

        return "\(first) 等 \(knownLocations.count) 个位置"
    }
}

private struct MomentModeGuideBanner: View {
    let title: String
    let message: String
    let detail: String
    let primaryActionTitle: String
    let primaryAction: () -> Void
    let secondaryActionTitle: String?
    let secondaryAction: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.title3.weight(.semibold))

                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                HStack(spacing: 10) {
                    Button(primaryActionTitle, action: primaryAction)
                        .buttonStyle(.borderedProminent)

                    if let secondaryActionTitle, let secondaryAction {
                        Button(secondaryActionTitle, action: secondaryAction)
                            .buttonStyle(.bordered)
                    }
                }
            }

            HStack(spacing: 8) {
                GuideBadge(title: "当前提示", detail: detail)
                GuideBadge(title: "右键照片", detail: "拆组、合组、标记误判")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#Preview {
    MomentGroupsView()
        .environment(PhotoLibraryStore.preview)
}

private struct GuideBadge: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
