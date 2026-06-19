import SwiftUI

struct ArenaView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var groupIndex = 0
    @State private var pairIndex = 0

    private var automaticGroups: [[PhotoBundle]] {
        library.momentGroups.filter { $0.count > 1 }
    }

    private var manualComparePair: [PhotoBundle] {
        let bundles = library.compareSelectionBundles
        return bundles.count == 2 ? bundles : []
    }

    private var usesManualComparePair: Bool {
        manualComparePair.count == 2
    }

    private var activeAutomaticGroup: [PhotoBundle]? {
        guard !automaticGroups.isEmpty else { return nil }
        return automaticGroups[min(groupIndex, automaticGroups.count - 1)]
    }

    private var automaticPairCount: Int {
        guard let activeAutomaticGroup else { return 0 }
        return max(activeAutomaticGroup.count - 1, 1)
    }

    private var automaticPair: [PhotoBundle]? {
        guard let activeAutomaticGroup, activeAutomaticGroup.count >= 2 else { return nil }
        let clampedPairIndex = min(pairIndex, max(activeAutomaticGroup.count - 2, 0))
        return Array(activeAutomaticGroup[clampedPairIndex...clampedPairIndex + 1])
    }

    private var activePair: [PhotoBundle]? {
        if usesManualComparePair {
            return manualComparePair
        }

        return automaticPair
    }

    private var arenaSyncToken: String {
        if usesManualComparePair {
            return "manual|\(manualComparePair.map(\.id.uuidString).joined(separator: "|"))"
        }

        return "auto|\(groupIndex)|\(pairIndex)|\(automaticGroups.count)"
    }

    private var emptyStateTitle: String {
        if !library.hasActiveProject {
            return "还没有可对比的照片"
        }

        if library.bundles.isEmpty {
            return "继续扫描后再来擂台"
        }

        return "当前还没有成对候选"
    }

    private var emptyStateMessage: String {
        if !library.hasActiveProject {
            return "同一瞬间里至少需要两张照片，才能进入左右对比。"
        }

        if library.bundles.isEmpty {
            return "当前项目来源已经记住了。先把照片继续扫出来，擂台才有内容可比。"
        }

        return "先去时间线挑两张照片加入对比，或者先在同一瞬间里形成一组候选，再回来左右对比。"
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
            if let pair = activePair, pair.count >= 2 {
                arena(for: pair)
            } else {
                EmptyLibraryView(
                    title: emptyStateTitle,
                    message: emptyStateMessage,
                    actionTitle: emptyStateActionTitle,
                    actionSystemImage: emptyStateActionSystemImage,
                    action: emptyStateAction
                )
            }
        }
        .navigationTitle("擂台")
        .onAppear {
            library.setArenaActive(true)
        }
        .onDisappear {
            library.setArenaActive(false)
        }
        .task(id: library.arenaNavigationRequestID) {
            syncArenaTarget()
        }
        .onChange(of: groupIndex) {
            pairIndex = 0
        }
    }

    private func syncArenaTarget() {
        guard
            let targetGroupKey = library.arenaTargetGroupKey,
            let targetGroupIndex = automaticGroups.firstIndex(where: { $0.first?.groupKey == targetGroupKey })
        else {
            return
        }

        groupIndex = targetGroupIndex

        guard
            let preferredBundleID = library.arenaPreferredBundleID,
            let bundleIndex = automaticGroups[targetGroupIndex].firstIndex(where: { $0.id == preferredBundleID })
        else {
            pairIndex = 0
            return
        }

        pairIndex = min(bundleIndex, max(automaticGroups[targetGroupIndex].count - 2, 0))
    }

    private func arena(for group: [PhotoBundle]) -> some View {
        let left = group[0]
        let right = group[1]
        let contextGroup = usesManualComparePair ? group : (activeAutomaticGroup ?? group)
        let contextSummary = groupContextSummary(for: contextGroup)
        let recommendationSummary = usesManualComparePair ? nil : library.recommendedBestSummary(in: contextGroup)

        return GeometryReader { proxy in
            let usesVerticalLayout = proxy.size.width < 1380
            let candidateImageHeight = min(max(proxy.size.height * 0.48, 320), 560)
            let candidateMaxWidth = usesVerticalLayout
                ? max(proxy.size.width - 56, 320)
                : min((proxy.size.width - 74) / 2, 760)

            ScrollView {
                VStack(spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(usesManualComparePair ? "手动对比" : "快速比较")
                                .font(.title2.weight(.semibold))
                            Text(usesManualComparePair ? "这两张是你手动挑出来复看的。" : "先从这一组里选出更值得保留的一张。")
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if usesManualComparePair {
                            VStack(alignment: .trailing, spacing: 8) {
                                Text("手动对比 2/2")
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(.secondary)

                                Button("清空手动对比") {
                                    library.clearCompareSelection()
                                }
                                .buttonStyle(.bordered)
                            }
                        } else {
                            VStack(alignment: .trailing, spacing: 8) {
                                Stepper(
                                    "第 \(min(groupIndex + 1, automaticGroups.count)) / \(automaticGroups.count) 组",
                                    value: $groupIndex,
                                    in: 0...max(automaticGroups.count - 1, 0)
                                )
                                .frame(width: 190)

                                Text("这组当前在看第 \(min(pairIndex + 1, automaticPairCount)) / \(automaticPairCount) 对")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        ArenaSummaryBadge(title: usesManualComparePair ? "当前对比" : "当前小组", detail: contextSummary)
                        ArenaSummaryBadge(title: "快捷键", detail: "A / D 或方向键选左右，P / X / 1-5 直接打标")

                        if let recommendationSummary {
                            ArenaSummaryBadge(title: "推荐", detail: recommendationSummary)
                        }
                    }

                    Group {
                        if usesVerticalLayout {
                            VStack(spacing: 18) {
                                arenaCandidate(
                                    title: "A",
                                    bundle: left,
                                    otherBundleID: right.id,
                                    isSelected: library.selectedBundleID == left.id,
                                    candidateImageHeight: candidateImageHeight,
                                    candidateMaxWidth: candidateMaxWidth
                                )

                                arenaCandidate(
                                    title: "B",
                                    bundle: right,
                                    otherBundleID: left.id,
                                    isSelected: library.selectedBundleID == right.id,
                                    candidateImageHeight: candidateImageHeight,
                                    candidateMaxWidth: candidateMaxWidth
                                )
                            }
                        } else {
                            HStack(alignment: .top, spacing: 18) {
                                arenaCandidate(
                                    title: "A",
                                    bundle: left,
                                    otherBundleID: right.id,
                                    isSelected: library.selectedBundleID == left.id,
                                    candidateImageHeight: candidateImageHeight,
                                    candidateMaxWidth: candidateMaxWidth
                                )

                                arenaCandidate(
                                    title: "B",
                                    bundle: right,
                                    otherBundleID: left.id,
                                    isSelected: library.selectedBundleID == right.id,
                                    candidateImageHeight: candidateImageHeight,
                                    candidateMaxWidth: candidateMaxWidth
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }

                    HStack {
                        Button {
                            chooseWinner(winnerID: left.id, loserID: right.id)
                        } label: {
                            Label("选 A", systemImage: "a.square")
                        }
                        .keyboardShortcut(library.shortcutKeyEquivalent(for: .arenaPickLeft), modifiers: [])

                        Button {
                            chooseWinner(winnerID: right.id, loserID: left.id)
                        } label: {
                            Label("选 B", systemImage: "b.square")
                        }
                        .keyboardShortcut(library.shortcutKeyEquivalent(for: .arenaPickRight), modifiers: [])

                        Spacer()

                        if !usesManualComparePair {
                            Button {
                                pairIndex = max(pairIndex - 1, 0)
                            } label: {
                                Label("上一对", systemImage: "arrow.left")
                            }
                            .disabled(pairIndex == 0)

                            Button {
                                pairIndex = min(pairIndex + 1, max(automaticPairCount - 1, 0))
                            } label: {
                                Label("下一对", systemImage: "arrow.right")
                            }
                            .disabled(pairIndex >= automaticPairCount - 1)

                            Button {
                                groupIndex = max(groupIndex - 1, 0)
                            } label: {
                                Label("上一组", systemImage: "chevron.left")
                            }
                            .disabled(groupIndex == 0)

                            Button {
                                groupIndex = min(groupIndex + 1, max(automaticGroups.count - 1, 0))
                            } label: {
                                Label("下一组", systemImage: "chevron.right")
                            }
                            .disabled(groupIndex >= automaticGroups.count - 1)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(28)
            }
        }
        .task(id: arenaSyncToken) {
            syncSelection(for: group)
            library.updateArenaDisplayedPair(group.map(\.id))
        }
        .task(id: library.arenaWinnerRequestID) {
            handleRequestedArenaChoice(leftID: left.id, rightID: right.id)
        }
    }

    private func arenaCandidate(
        title: String,
        bundle: PhotoBundle,
        otherBundleID: PhotoBundle.ID,
        isSelected: Bool,
        candidateImageHeight: CGFloat,
        candidateMaxWidth: CGFloat
    ) -> some View {
        ArenaCandidateView(
            title: title,
            bundle: bundle,
            isSelected: isSelected,
            candidateImageHeight: candidateImageHeight,
            onSelect: { library.selectBundle(bundle.id) },
            keepAction: { chooseWinner(winnerID: bundle.id, loserID: otherBundleID) },
            rejectAction: {
                library.updateDecision(for: bundle.id, decision: .reject)
            }
        )
        .frame(maxWidth: candidateMaxWidth, alignment: .topLeading)
    }

    private func groupContextSummary(for group: [PhotoBundle]) -> String {
        let issueCount = visibleIssueCount(in: group)
        let parts: [String?] = [
            "\(group.count) 张候选",
            timeRangeTitle(for: group),
            deviceSummary(for: group),
            locationSummary(for: group),
            issueCount > 0 ? "\(issueCount) 条提示" : nil
        ]

        return parts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func deviceSummary(for group: [PhotoBundle]) -> String {
        let knownDevices = group.compactMap { bundle in
            bundle.cameraModel?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }

        let distinctDevices = Array(NSOrderedSet(array: knownDevices)) as? [String] ?? []

        guard let first = distinctDevices.first else {
            return "设备未识别"
        }

        if distinctDevices.count == 1 {
            return first
        }

        return "\(first) 等 \(distinctDevices.count) 台设备"
    }

    private func locationSummary(for group: [PhotoBundle]) -> String? {
        let knownLocations = Array(NSOrderedSet(array: group.filter(\.hasLocation).map(\.locationTitle))) as? [String] ?? []

        guard let first = knownLocations.first else {
            return nil
        }

        if knownLocations.count == 1 {
            return first
        }

        return "\(first) 等 \(knownLocations.count) 个位置"
    }

    private func timeRangeTitle(for group: [PhotoBundle]) -> String? {
        let times = group.compactMap(\.capturedAt).sorted()
        guard let first = times.first, let last = times.last else {
            return nil
        }

        let firstTitle = Self.timeFormatter.string(from: first)
        let lastTitle = Self.timeFormatter.string(from: last)

        if firstTitle == lastTitle {
            return firstTitle
        }

        return "\(firstTitle)-\(lastTitle)"
    }

    private func visibleIssueCount(in group: [PhotoBundle]) -> Int {
        group.reduce(0) { $0 + library.visibleIssues(for: $1).count }
    }

    private func chooseWinner(winnerID: PhotoBundle.ID, loserID: PhotoBundle.ID) {
        library.updateDecision(for: winnerID, decision: .keep)
        library.updateDecision(for: loserID, decision: .reject)
        library.selectBundle(winnerID)
        advanceAfterDecision()
    }

    private func handleRequestedArenaChoice(leftID: PhotoBundle.ID, rightID: PhotoBundle.ID) {
        guard let requestedIndex = library.consumeArenaDisplayedBundleChoice() else { return }

        switch requestedIndex {
        case 0:
            chooseWinner(winnerID: leftID, loserID: rightID)
        case 1:
            chooseWinner(winnerID: rightID, loserID: leftID)
        default:
            return
        }
    }

    private func advanceAfterDecision() {
        guard !usesManualComparePair else { return }

        if pairIndex < automaticPairCount - 1 {
            pairIndex += 1
            return
        }

        if groupIndex < automaticGroups.count - 1 {
            groupIndex += 1
        }
    }

    private func syncSelection(for group: [PhotoBundle]) {
        guard !group.isEmpty else { return }
        let ids = Set(group.map(\.id))

        if let selectedBundleID = library.selectedBundleID, ids.contains(selectedBundleID) {
            return
        }

        library.selectBundle(group[0].id)
    }
}

private struct ArenaCandidateView: View {
    @Environment(PhotoLibraryStore.self) private var library
    let title: String
    let bundle: PhotoBundle
    let isSelected: Bool
    let candidateImageHeight: CGFloat
    let onSelect: () -> Void
    let keepAction: () -> Void
    let rejectAction: () -> Void

    private var displayedIssues: [CullingIssue] {
        library.visibleIssues(for: bundle)
    }

    private var dismissedIssueKinds: [CullingIssue.Kind] {
        library.dismissedIssueKinds(for: bundle)
    }

    private var compareSelectionIndex: Int? {
        library.compareSelectionIndex(for: bundle.id)
    }

    private var colorLabelMenuTitle: String {
        bundle.colorLabel.map { "颜色标签：\($0.title)" } ?? "颜色标签"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.title.weight(.bold))
                DecisionBadge(decision: bundle.decision)

                if bundle.isFavorite {
                    FavoriteBadge()
                }

                if let colorLabel = bundle.colorLabel {
                    ColorLabelBadge(colorLabel: colorLabel)
                }

                if bundle.isProcessed {
                    ProcessedBadge()
                }

                if let compareSelectionIndex {
                    CompareSelectionBadge(index: compareSelectionIndex)
                }

                Spacer()
            }

            PhotoThumbnailView(
                url: bundle.previewURL,
                maxPixelSize: 2400,
                contentMode: .fit
            )
            .frame(maxWidth: .infinity)
            .frame(height: candidateImageHeight)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            FaceStripView(url: bundle.previewURL)

            VStack(alignment: .leading, spacing: 6) {
                Text(bundle.title)
                    .font(.headline)
                Text(bundle.fileSummary)
                    .foregroundStyle(.secondary)

                if bundle.cameraModel != nil || bundle.hasLocation {
                    VStack(alignment: .leading, spacing: 3) {
                        if bundle.cameraModel != nil {
                            CaptureDeviceLabel(title: bundle.deviceTitle)
                        }

                        if bundle.hasLocation {
                            LocationHintLabel(title: bundle.locationTitle)
                        }
                    }
                }

                if bundle.isLocked {
                    Label("已锁定", systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.10), in: Capsule())
                }
            }

            if !displayedIssues.isEmpty {
                ForEach(displayedIssues) { issue in
                    IssueBadge(issue: issue)
                }
            }

            HStack {
                Button(action: keepAction) {
                    Label("保留", systemImage: "checkmark.circle")
                }
                .buttonStyle(.borderedProminent)

                Button(action: rejectAction) {
                    Label("拒绝", systemImage: "xmark.circle")
                }
                .buttonStyle(.bordered)
                .disabled(bundle.isProtectedFromTrash)
                .help(bundle.trashProtectionSummary.map { "已\($0)保护，不能拒绝" } ?? "把这张照片放入删除篮")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .gesture(
            TapGesture(count: 2)
                .onEnded {
                    library.openPreview(for: bundle.id)
                }
                .exclusively(before: TapGesture().onEnded {
                    onSelect()
                })
        )
        .contextMenu {
            Button(bundle.isFavorite ? "取消收藏" : "加入收藏") {
                library.toggleFavorite(for: bundle.id)
            }

            Button(bundle.isProcessed ? "取消已处理" : "标记为已处理") {
                library.toggleProcessed(for: bundle.id)
            }

            Button(bundle.isLocked ? "取消锁定" : "锁定保护") {
                library.toggleLock(for: bundle.id)
            }

            Menu(colorLabelMenuTitle) {
                ForEach(PhotoColorLabel.allCases) { colorLabel in
                    Button(colorLabel.title) {
                        library.updateColorLabel(for: bundle.id, colorLabel: colorLabel)
                    }
                }

                if bundle.colorLabel != nil {
                    Divider()

                    Button("清除颜色标签") {
                        library.updateColorLabel(for: bundle.id, colorLabel: nil)
                    }
                }
            }

            if !displayedIssues.isEmpty || !dismissedIssueKinds.isEmpty {
                Divider()
            }

            ForEach(displayedIssues) { issue in
                Button("把“\(issue.summary)”标记为误判") {
                    library.markIssueAsFalsePositive(for: bundle.id, kind: issue.kind)
                }
            }

            ForEach(dismissedIssueKinds, id: \.self) { kind in
                Button("恢复“\(kind.title)”提示") {
                    library.restoreDismissedIssue(for: bundle.id, kind: kind)
                }
            }
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 2)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.separator.opacity(0.55), lineWidth: 1)
            }
        }
    }
}

#Preview {
    ArenaView()
        .environment(PhotoLibraryStore.preview)
}

private struct ArenaSummaryBadge: View {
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
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private extension ArenaView {
    static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
