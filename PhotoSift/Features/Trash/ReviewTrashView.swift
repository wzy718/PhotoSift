import SwiftUI

struct ReviewTrashView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var showsDeleteConfirmation = false

    private var plan: TrashPlan {
        library.trashPlan
    }

    private var deleteConfirmationMessage: String {
        var parts = [
            "这次会移入 \(plan.fileCountToTrash) 个文件，预计释放 \(ByteCountFormatter.string(fromByteCount: plan.totalBytesToTrash, countStyle: .file))。",
            "只会移入系统废纸篓，不会直接永久删除。"
        ]

        if plan.rawCountToTrash > 0 || plan.sidecarCountToTrash > 0 || plan.videoCountToTrash > 0 {
            parts.append("其中会联动 \(plan.rawCountToTrash) 个 RAW、\(plan.sidecarCountToTrash) 个 XMP、\(plan.videoCountToTrash) 个视频附件。")
        }

        if plan.protectedBundleCount > 0 {
            parts.append("另外有 \(plan.protectedBundleCount) 组受保护照片会保留。")
        }

        if library.savesTrashLog {
            parts.append("这次也会把删除清单记到本地日志里。")
        }

        return parts.joined(separator: " ")
    }

    private var sourceSummaryRows: [TrashOverviewRow] {
        Dictionary(grouping: plan.bundles) { bundlePlan in
            sourceFolderName(for: bundlePlan.bundle)
        }
        .map { folderName, bundlePlans in
            (
                filesToTrash: bundlePlans.reduce(0) { $0 + $1.filesToTrash.count },
                row: TrashOverviewRow(
                    title: folderName,
                    detail: "\(bundlePlans.count) 组 · \(bundlePlans.reduce(0) { $0 + $1.filesToTrash.count }) 个待删文件"
                )
            )
        }
        .sorted { lhs, rhs in
            lhs.filesToTrash > rhs.filesToTrash
        }
        .map(\.row)
    }

    private var reasonSummaryRows: [TrashOverviewRow] {
        Dictionary(grouping: plan.bundles, by: \.reason)
            .map { reason, bundlePlans in
                (
                    bundleCount: bundlePlans.count,
                    row: TrashOverviewRow(
                        title: reason,
                        detail: "\(bundlePlans.count) 组照片"
                    )
                )
            }
            .sorted { lhs, rhs in
                lhs.bundleCount > rhs.bundleCount
            }
            .map(\.row)
    }

    private var fileTypeSummaryRows: [TrashOverviewRow] {
        Dictionary(grouping: plan.bundles.flatMap(\.filesToTrash), by: \.kind)
            .map { kind, files in
                let totalBytes = files.reduce(0) { $0 + $1.byteSize }
                return (
                    fileCount: files.count,
                    row: TrashOverviewRow(
                        title: kind.title,
                        detail: "\(files.count) 个文件 · \(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))"
                    )
                )
            }
            .sorted { lhs, rhs in
                lhs.fileCount > rhs.fileCount
            }
            .map(\.row)
    }

    private var recentTrashItems: ArraySlice<TrashOperationItem> {
        library.lastTrashOperation?.items.prefix(6) ?? []
    }

    private var emptyStateTitle: String {
        if !library.hasActiveProject {
            return "删除篮是空的"
        }

        if library.bundles.isEmpty {
            return library.hasPausedScan ? "继续扫描后再回来核对" : "重新扫描后再回来核对"
        }

        return "删除篮还是空的"
    }

    private var emptyStateMessage: String {
        if !library.hasActiveProject {
            return "先把不要的照片标记成拒绝，再回来核对会影响哪些文件。"
        }

        if library.bundles.isEmpty {
            return "当前项目来源已经记住了。先把照片扫出来，这里才会列出会联动的 RAW、XMP 和视频。"
        }

        return library.projectMode == .travel
            ? "先去时间线把明显不要的内容标成拒绝，再回来统一核对会影响哪些文件。"
            : "先去同一瞬间或时间线挑一轮，把不要的照片标成拒绝，再回来统一核对。"
    }

    private var emptyStateActionTitle: String {
        if !library.hasActiveProject {
            return "去导入照片"
        }

        if library.bundles.isEmpty {
            return library.scanActionTitle
        }

        return library.projectMode == .travel ? "去时间线筛一轮" : "去同一瞬间挑一轮"
    }

    private var emptyStateActionSystemImage: String {
        if !library.hasActiveProject {
            return "folder.badge.plus"
        }

        if library.bundles.isEmpty {
            return "arrow.clockwise"
        }

        return library.recommendedLandingTab.systemImage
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

        library.openRecommendedLandingTab()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let feedback = library.actionFeedback {
                    ActionFeedbackCard(
                        feedback: feedback,
                        canUndo: library.canUndoLastTrashOperation,
                        onAction: library.performFeedbackAction,
                        onUndo: library.undoLastTrashOperation,
                        onDismiss: library.dismissFeedback
                    )
                }

                if let failureSnapshot = library.lastTrashFailureSnapshot {
                    FailureInspectionCard(snapshot: failureSnapshot, tint: .orange)
                }

                if library.rejectedBundles.isEmpty {
                    EmptyLibraryView(
                        title: emptyStateTitle,
                        message: emptyStateMessage,
                        actionTitle: emptyStateActionTitle,
                        actionSystemImage: emptyStateActionSystemImage,
                        action: emptyStateAction
                    )
                    .frame(minHeight: 420)
                } else {
                    summary

                    if let lastTrashOperation = library.lastTrashOperation {
                        RecentTrashOperationCard(
                            operation: lastTrashOperation,
                            visibleItems: Array(recentTrashItems),
                            canRevealLog: library.canRevealCurrentProjectTrashLog,
                            onRevealLog: library.revealTrashLogFile
                        )
                    }

                    overviewPanels

                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(plan.bundles) { item in
                            TrashPlanRow(bundlePlan: item)
                        }
                    }
                }
            }
            .padding(28)
        }
        .navigationTitle("删除篮")
        .alert("确认移入废纸篓？", isPresented: $showsDeleteConfirmation) {
            Button("移入废纸篓", role: .destructive) {
                library.moveRejectedToTrash()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(deleteConfirmationMessage)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("删除前核对")
                        .font(.title2.weight(.semibold))
                    Text(summarySubtitle)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 10) {
                    Button {
                        showsDeleteConfirmation = true
                    } label: {
                        Label("移入废纸篓", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!plan.hasDeletableFiles)

                    if library.canUndoLastTrashOperation {
                        Button(action: library.undoLastTrashOperation) {
                            Label("撤销上一次", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            HStack(spacing: 12) {
                ImpactTile(title: "拒绝照片单元", value: "\(library.rejectedBundles.count)", systemImage: "xmark.circle")
                ImpactTile(title: "会删显示图", value: "\(plan.displayCountToTrash)", systemImage: "photo")
                ImpactTile(title: "会联动 RAW", value: "\(plan.rawCountToTrash)", systemImage: "r.square")
                ImpactTile(title: "会联动 XMP", value: "\(plan.sidecarCountToTrash)", systemImage: "doc.text")
                ImpactTile(title: "会联动视频", value: "\(plan.videoCountToTrash)", systemImage: "video")
                ImpactTile(title: "会保留 RAW", value: "\(plan.protectedRawCount)", systemImage: "shield")
                ImpactTile(title: "受保护照片", value: "\(plan.protectedBundleCount)", systemImage: "heart.circle")
            }

            trashModeGuide

            HStack {
                Text("预计移入 \(ByteCountFormatter.string(fromByteCount: plan.totalBytesToTrash, countStyle: .file))")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if library.savesTrashLog, let logURL = library.trashLogFileURL {
                    Spacer()
                    Text("日志文件：\(logURL.lastPathComponent)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if plan.protectedBundleCount > 0 {
                Text("这次删除篮里有 \(plan.protectedBundleCount) 组照片带保护：收藏 \(plan.protectedFavoriteCount) 组、五星 \(plan.protectedFiveStarCount) 组、锁定 \(plan.protectedLockedCount) 组。带保护的照片会先保留。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if library.savesTrashLog {
                Text("当前会额外保存日志文件，方便事后回看这次到底移走了哪些文件。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("当前已经关闭外部删除日志。删完后不会继续累计日志文件，但 App 仍会记住最近一次清理，方便继续撤销和回看。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if !plan.hasDeletableFiles {
                Text("当前策略下，这些拒绝项暂时不会删任何文件。你可以先调整 RAW 策略，再回来确认。")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var summarySubtitle: String {
        if library.projectMode == .travel {
            return library.savesTrashLog
                ? "旅行模式下，这里更偏向安全清理：先核对来源、体积和联动文件，再移入系统废纸篓并记下日志。"
                : "旅行模式下，这里更偏向安全清理：先核对来源、体积和联动文件，再移入系统废纸篓。"
        }

        return library.savesTrashLog
            ? "摄影师模式下，这里更像最后一道安全门：RAW 默认保护，删前把误选和重复候选再看一遍。"
            : "摄影师模式下，这里更像最后一道安全门：RAW 默认保护，删前把误选和重复候选再看一遍。"
    }

    private var trashModeGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(library.projectMode == .travel ? "当前更适合的删除策略" : "当前更稳妥的删除策略")
                .font(.headline)

            Text("这里直接对比 4 种删图方式。先看会不会联动 RAW/XMP，再决定这次用哪一条。")
                .font(.callout)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(RawDeletionPolicy.allCases) { policy in
                    TrashPolicyOptionCard(
                        policy: policy,
                        plan: library.trashPlan(for: policy),
                        isCurrent: library.rawDeletionPolicy == policy,
                        isRecommended: library.recommendedRawDeletionPolicy == policy,
                        onSelect: { library.updateRawDeletionPolicy(policy) }
                    )
                }
            }

            if library.projectMode == .photographer {
                Button("去导出结果") {
                    library.presentExportSheet()
                }
                .buttonStyle(.bordered)
            }

            Text("当前策略：\(library.rawDeletionPolicy.title) · \(library.rawDeletionPolicy.detail)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }

    private var overviewPanels: some View {
        let columns = [GridItem(.adaptive(minimum: 220), spacing: 12)]

        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            TrashOverviewCard(
                title: "主要来源",
                rows: Array(sourceSummaryRows.prefix(4)),
                emptyText: "当前没有待删除来源。"
            )

            TrashOverviewCard(
                title: "文件类型",
                rows: Array(fileTypeSummaryRows.prefix(4)),
                emptyText: "当前没有待删除文件。"
            )

            TrashOverviewCard(
                title: "删除原因",
                rows: Array(reasonSummaryRows.prefix(4)),
                emptyText: "当前没有可归纳的删除原因。"
            )
        }
    }

    private func sourceFolderName(for bundle: PhotoBundle) -> String {
        let baseURL = bundle.previewURL ?? bundle.files.first?.url
        return baseURL?.deletingLastPathComponent().lastPathComponent ?? "未知来源"
    }
}

private struct TrashPolicyOptionCard: View {
    let policy: RawDeletionPolicy
    let plan: TrashPlan
    let isCurrent: Bool
    let isRecommended: Bool
    let onSelect: () -> Void

    private var bytesTitle: String {
        ByteCountFormatter.string(fromByteCount: plan.totalBytesToTrash, countStyle: .file)
    }

    private var borderColor: Color {
        isCurrent ? Color.accentColor.opacity(0.55) : Color(nsColor: .separatorColor).opacity(0.4)
    }

    private var fullyTrashedBundleCount: Int {
        plan.bundles.filter { !$0.filesToTrash.isEmpty && $0.filesToKeep.isEmpty }.count
    }

    private var partiallyTrashedBundleCount: Int {
        plan.bundles.filter { !$0.filesToTrash.isEmpty && !$0.filesToKeep.isEmpty }.count
    }

    private var fullyProtectedBundleCount: Int {
        plan.bundles.filter { $0.filesToTrash.isEmpty }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(policy.title)
                            .font(.callout.weight(.semibold))

                        if isCurrent {
                            PolicyBadge(title: "当前", tint: .accentColor)
                        }

                        if isRecommended {
                            PolicyBadge(title: "推荐", tint: .green)
                        }
                    }

                    Text(policy.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isCurrent {
                    Text("正在使用")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Button("改用这条") {
                        onSelect()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            HStack(spacing: 12) {
                policyMetric("显示图", "\(plan.displayCountToTrash)")
                policyMetric("RAW", "\(plan.rawCountToTrash)")
                policyMetric("XMP", "\(plan.sidecarCountToTrash)")
                policyMetric("会保留 RAW", "\(plan.protectedRawCount)")
                policyMetric("预计体积", bytesTitle)
            }

            Text(plan.hasDeletableFiles
                ? "按这条策略，这次会移入 \(plan.fileCountToTrash) 个文件：整组移走 \(fullyTrashedBundleCount) 组，部分保留 \(partiallyTrashedBundleCount) 组，完全保留 \(fullyProtectedBundleCount) 组。"
                : "按这条策略，这次不会移入任何文件；\(fullyProtectedBundleCount) 组都会先保留。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(borderColor, lineWidth: isCurrent ? 2 : 1)
        }
    }

    private func policyMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private struct PolicyBadge: View {
    let title: String
    let tint: Color

    var body: some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

private struct ActionFeedbackCard: View {
    let feedback: ActionFeedback
    let canUndo: Bool
    let onAction: (ActionFeedbackAction) -> Void
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(feedback.title, systemImage: iconName)
                        .font(.headline)
                        .foregroundStyle(color)

                    ForEach(feedback.details, id: \.self) { detail in
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    if let action = feedback.action {
                        Button(action.title) {
                            onAction(action)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if canUndo {
                        Button(action: onUndo) {
                            Label("撤销", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(.bordered)
                    }

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(16)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(color.opacity(0.22), lineWidth: 1)
        }
    }

    private var color: Color {
        switch feedback.tone {
        case .success:
            return .green
        case .warning:
            return .orange
        case .error:
            return .red
        }
    }

    private var iconName: String {
        switch feedback.tone {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.octagon.fill"
        }
    }
}

private struct ImpactTile: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
            Text(value)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct TrashOverviewRow: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let detail: String
}

private struct TrashOverviewCard: View {
    let title: String
    let rows: [TrashOverviewRow]
    let emptyText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            if rows.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.title)
                            .font(.callout.weight(.medium))
                        Text(row.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct TrashPlanRow: View {
    @Environment(PhotoLibraryStore.self) private var library
    let bundlePlan: TrashPlanBundle

    private var isSelected: Bool {
        library.selectedBundleID == bundlePlan.bundle.id
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            PhotoThumbnailView(url: bundlePlan.bundle.previewURL)
                .frame(width: 112, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bundlePlan.bundle.title)
                            .font(.headline)
                        Text(bundlePlan.bundle.fileSummary)
                            .foregroundStyle(.secondary)
                        Text(bundlePlan.reason)
                            .font(.callout)
                    }

                    Spacer()

                    Button {
                        library.updateDecision(for: bundlePlan.bundle.id, decision: .undecided)
                    } label: {
                        Label("移出删除篮", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                }

                Text(bundlePlan.note)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if let protectionSummary = bundlePlan.protectionSummary {
                    Label("已保护：\(protectionSummary)", systemImage: "shield.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                if !bundlePlan.filesToTrash.isEmpty {
                    TrashFileSection(
                        title: "会移入废纸篓",
                        files: bundlePlan.filesToTrash,
                        tint: .red,
                        explanationTitle: "删除原因",
                        explanation: bundlePlan.reason
                    )
                }

                if !bundlePlan.filesToKeep.isEmpty {
                    TrashFileSection(
                        title: "会保留",
                        files: bundlePlan.filesToKeep,
                        tint: .green,
                        explanationTitle: bundlePlan.protectionSummary == nil ? nil : "保留原因",
                        explanation: bundlePlan.protectionSummary
                    )
                }
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture {
            library.selectBundle(bundlePlan.bundle.id)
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

private struct RecentTrashOperationCard: View {
    let operation: TrashOperationLog
    let visibleItems: [TrashOperationItem]
    let canRevealLog: Bool
    let onRevealLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("最近一次移入记录")
                        .font(.headline)
                    Text("\(Self.timestampFormatter.string(from: operation.createdAt)) · \(operation.items.count) 个文件 · \(operation.bundles.count) 组照片")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if canRevealLog {
                    Button("打开日志文件") {
                        onRevealLog()
                    }
                    .buttonStyle(.bordered)
                }
            }

            ForEach(visibleItems) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.originalURL.lastPathComponent)
                            .font(.callout.weight(.medium))
                        Spacer()
                        Text("\(item.kind.title) · \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(item.bundleTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(item.originalURL.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .padding(10)
                .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if operation.items.count > visibleItems.count {
                Text(
                    canRevealLog
                        ? "这里只先展示前 \(visibleItems.count) 个文件，完整记录可以从日志里查看。"
                        : "这里只先展示前 \(visibleItems.count) 个文件，剩余内容也已经跟着当前项目一起记住了。"
                )
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()
}

private struct TrashFileSection: View {
    let title: String
    let files: [PhotoFile]
    let tint: Color
    let explanationTitle: String?
    let explanation: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: "circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)

            ForEach(files) { file in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(file.fileName)
                            .font(.callout.weight(.medium))
                        Spacer()
                        Text("\(file.kind.title) · \(file.byteSizeTitle)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(file.url.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    if let explanationTitle, let explanation {
                        Text("\(explanationTitle)：\(explanation)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}

#Preview {
    ReviewTrashView()
        .environment(PhotoLibraryStore.preview)
}
