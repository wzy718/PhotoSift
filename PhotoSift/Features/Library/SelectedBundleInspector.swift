import SwiftUI

struct SelectedBundleInspector: View {
    @Environment(PhotoLibraryStore.self) private var library

    var body: some View {
        ScrollView {
            if let bundle = library.selectedBundle {
                BundleInspectorContent(
                    bundle: bundle,
                    relatedBundles: library.relatedBundles(for: bundle.id),
                    showsPreviewButton: true
                )
                .padding(16)
            } else {
                InspectorEmptyState()
                    .padding(16)
            }
        }
        .scrollIndicators(.hidden)
        .frame(minWidth: 300, idealWidth: 340, maxWidth: 380, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .underPageBackgroundColor))
    }
}

struct BundlePreviewSheet: View {
    @Environment(PhotoLibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    let target: BundlePreviewTarget

    private var bundle: PhotoBundle? {
        library.bundle(for: target.id)
    }

    var body: some View {
        Group {
            if let bundle {
                previewLayout(for: bundle)
            } else {
                InspectorMissingState(onClose: closePreview)
            }
        }
        .frame(minWidth: 1080, idealWidth: 1360, minHeight: 720, idealHeight: 860)
    }

    private func previewLayout(for bundle: PhotoBundle) -> some View {
        let relatedBundles = library.relatedBundles(for: bundle.id)
        let filmstripBundles = previewFilmstripBundles(for: bundle, relatedBundles: relatedBundles)

        return ZStack {
            PreviewPalette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                PreviewTopBar(
                    bundle: bundle,
                    canSelectPrevious: library.canSelectPreviousBundle,
                    canSelectNext: library.canSelectNextBundle,
                    onPrevious: showPreviousPreview,
                    onNext: showNextPreview,
                    onClose: closePreview
                )

                Divider()
                    .overlay(PreviewPalette.hairline)

                GeometryReader { proxy in
                    let railWidth = min(max(proxy.size.width * 0.28, 360), 430)

                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            ZStack(alignment: .bottomLeading) {
                                ZoomablePhotoCanvas(
                                    url: bundle.previewURL,
                                    maxPixelSize: 4096
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                PreviewCanvasHUD(bundle: bundle)
                                    .padding(18)
                            }
                            .padding(.leading, 20)
                            .padding(.top, 18)
                            .padding(.trailing, 18)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            PreviewRelatedFilmstrip(
                                items: filmstripBundles,
                                selectedID: bundle.id,
                                title: relatedBundles.count > 1 ? "同组候选" : "附近照片"
                            )
                        }

                        Divider()
                            .overlay(PreviewPalette.hairline)

                        PreviewInspectorRail(
                            bundle: bundle,
                            relatedBundles: relatedBundles
                        )
                        .frame(width: railWidth)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func showPreviousPreview() {
        library.selectPreviousBundle()
        library.openSelectedPreview()
    }

    private func showNextPreview() {
        library.selectNextBundle()
        library.openSelectedPreview()
    }

    private func closePreview() {
        library.dismissPreview()
        dismiss()
    }

    private func previewFilmstripBundles(for bundle: PhotoBundle, relatedBundles: [PhotoBundle]) -> [PhotoBundle] {
        if relatedBundles.count > 1 {
            return relatedBundles
        }

        guard let index = library.bundles.firstIndex(where: { $0.id == bundle.id }) else {
            return [bundle]
        }

        let start = max(0, index - 4)
        let end = min(library.bundles.count - 1, index + 4)
        return Array(library.bundles[start...end])
    }
}

private enum PreviewPalette {
    static let background = Color(red: 0.055, green: 0.06, blue: 0.068)
    static let surface = Color.white.opacity(0.055)
    static let elevatedSurface = Color.white.opacity(0.085)
    static let hairline = Color.white.opacity(0.12)
    static let mutedText = Color.white.opacity(0.62)
}

private struct PreviewTopBar: View {
    let bundle: PhotoBundle
    let canSelectPrevious: Bool
    let canSelectNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.72))
                .frame(width: 30, height: 30)
                .background(PreviewPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(bundle.title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .textSelection(.enabled)

                Text(bundle.capturedAtTitle)
                    .font(.caption)
                    .foregroundStyle(PreviewPalette.mutedText)
                    .lineLimit(1)
            }

            Spacer(minLength: 16)

            HStack(spacing: 8) {
                Button(action: onPrevious) {
                    Image(systemName: "chevron.left")
                        .frame(width: 28, height: 24)
                }
                .disabled(!canSelectPrevious)
                .help("上一张")

                Button(action: onNext) {
                    Image(systemName: "chevron.right")
                        .frame(width: 28, height: 24)
                }
                .disabled(!canSelectNext)
                .help("下一张")

                Divider()
                    .frame(height: 22)
                    .overlay(PreviewPalette.hairline)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .frame(width: 28, height: 24)
                }
                .keyboardShortcut(.escape, modifiers: [])
                .help("关闭")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .frame(height: 62)
        .background(PreviewPalette.background)
    }
}

private struct PreviewCanvasHUD: View {
    let bundle: PhotoBundle

    var body: some View {
        HStack(spacing: 10) {
            DecisionBadge(decision: bundle.decision)

            VStack(alignment: .leading, spacing: 3) {
                Text(bundle.fileSummary)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(statusSummary)
                    .font(.caption)
                    .foregroundStyle(PreviewPalette.mutedText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.black.opacity(0.44), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(PreviewPalette.hairline, lineWidth: 1)
        }
    }

    private var statusSummary: String {
        var parts: [String] = []

        if bundle.rating > 0 {
            parts.append("\(bundle.rating) 星")
        }

        if bundle.isFavorite {
            parts.append("收藏")
        }

        if bundle.isLocked {
            parts.append("锁定")
        }

        if bundle.isProcessed {
            parts.append("已处理")
        }

        return parts.isEmpty ? "未标记" : parts.joined(separator: " · ")
    }
}

private struct PreviewRelatedFilmstrip: View {
    @Environment(PhotoLibraryStore.self) private var library

    let items: [PhotoBundle]
    let selectedID: PhotoBundle.ID
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PreviewPalette.mutedText)
                Spacer()
                Text("\(items.count) 张")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(PreviewPalette.mutedText)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { item in
                        Button {
                            library.openPreview(for: item.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PhotoThumbnailView(
                                    url: item.previewURL,
                                    maxPixelSize: 420,
                                    contentMode: .fill
                                )
                                .frame(width: 92, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(item.id == selectedID ? Color.accentColor : PreviewPalette.hairline, lineWidth: item.id == selectedID ? 2 : 1)
                                }

                                Text(item.title)
                                    .font(.caption2)
                                    .foregroundStyle(item.id == selectedID ? Color.white : PreviewPalette.mutedText)
                                    .lineLimit(1)
                                    .frame(width: 92, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(height: 122)
        .background(Color.black.opacity(0.16))
        .overlay(alignment: .top) {
            Divider().overlay(PreviewPalette.hairline)
        }
    }
}

private struct PreviewInspectorRail: View {
    @Environment(PhotoLibraryStore.self) private var library

    let bundle: PhotoBundle
    let relatedBundles: [PhotoBundle]

    private var displayedIssues: [CullingIssue] {
        library.visibleIssues(for: bundle)
    }

    private var siblingBundles: [PhotoBundle] {
        relatedBundles.filter { $0.id != bundle.id }
    }

    private var sortedFiles: [PhotoFile] {
        bundle.files.sorted { lhs, rhs in
            if lhs.kind.sortOrder == rhs.kind.sortOrder {
                return lhs.fileName < rhs.fileName
            }
            return lhs.kind.sortOrder < rhs.kind.sortOrder
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                decisionPanel

                if !siblingBundles.isEmpty {
                    siblingPanel
                }

                issuePanel
                filePanel
                metadataPanel
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
        .background(Color.black.opacity(0.18))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(bundle.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .textSelection(.enabled)

            Text(bundle.capturedAtTitle)
                .font(.callout)
                .foregroundStyle(PreviewPalette.mutedText)

            if bundle.cameraModel != nil {
                CaptureDeviceLabel(title: bundle.deviceTitle)
            }

            statusChips
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusChips: some View {
        let chips = statusChipTitles

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(chips, id: \.self) { title in
                PreviewChip(title: title)
            }
        }
        .padding(.top, 4)
    }

    private var statusChipTitles: [String] {
        var titles = [bundle.decision.title]

        if bundle.rating > 0 {
            titles.append("\(bundle.rating) 星")
        }

        if bundle.isFavorite {
            titles.append("收藏")
        }

        if let colorLabel = bundle.colorLabel {
            titles.append(colorLabel.title)
        }

        if bundle.isLocked {
            titles.append("锁定")
        }

        if bundle.isProcessed {
            titles.append("已处理")
        }

        if bundle.isManuallyGrouped {
            titles.append("手动分组")
        }

        return titles
    }

    private var decisionPanel: some View {
        PreviewRailSection(title: "处理") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Button {
                        library.updateDecision(for: bundle.id, decision: .keep)
                    } label: {
                        Label("保留", systemImage: "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        library.updateDecision(for: bundle.id, decision: .reject)
                    } label: {
                        Label("拒绝", systemImage: "xmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(bundle.isProtectedFromTrash)
                    .help(bundle.trashProtectionSummary.map { "已\($0)保护，不能拒绝" } ?? "把这张照片放入删除篮")
                }

                StarRatingView(rating: bundle.rating) { value in
                    library.updateRating(for: bundle.id, rating: value)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    Button(bundle.isFavorite ? "取消收藏" : "收藏") {
                        library.toggleFavorite(for: bundle.id)
                    }
                    .buttonStyle(.bordered)

                    Button(bundle.isProcessed ? "取消已处理" : "已处理") {
                        library.toggleProcessed(for: bundle.id)
                    }
                    .buttonStyle(.bordered)

                    Button(bundle.isLocked ? "取消锁定" : "锁定") {
                        library.toggleLock(for: bundle.id)
                    }
                    .buttonStyle(.bordered)

                    Button("未决定") {
                        library.updateDecision(for: bundle.id, decision: .undecided)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.small)
            }
        }
    }

    private var siblingPanel: some View {
        PreviewRailSection(title: "同组候选") {
            VStack(spacing: 8) {
                ForEach(siblingBundles.prefix(4)) { candidate in
                    Button {
                        library.openPreview(for: candidate.id)
                    } label: {
                        HStack(spacing: 10) {
                            PhotoThumbnailView(
                                url: candidate.previewURL,
                                maxPixelSize: 360,
                                contentMode: .fill
                            )
                            .frame(width: 56, height: 42)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(candidate.title)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(candidate.fileSummary)
                                    .font(.caption)
                                    .foregroundStyle(PreviewPalette.mutedText)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 6)
                            DecisionBadge(decision: candidate.decision)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var issuePanel: some View {
        PreviewRailSection(title: "提醒") {
            VStack(alignment: .leading, spacing: 10) {
                if displayedIssues.isEmpty {
                    Text("当前没有明显风险。")
                        .font(.callout)
                        .foregroundStyle(PreviewPalette.mutedText)
                } else {
                    ForEach(displayedIssues) { issue in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(issue.summary, systemImage: "exclamationmark.triangle")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.orange)

                            Text(issue.detail)
                                .font(.caption)
                                .foregroundStyle(PreviewPalette.mutedText)

                            Button("标记为误判") {
                                library.markIssueAsFalsePositive(for: bundle.id, kind: issue.kind)
                            }
                            .buttonStyle(.link)
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
    }

    private var filePanel: some View {
        PreviewRailSection(title: "文件关系") {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 8)], alignment: .leading, spacing: 8) {
                    PreviewMetricPill(title: "显示图", value: "\(bundle.displayCount)")
                    PreviewMetricPill(title: "RAW", value: "\(bundle.rawCount)")
                    PreviewMetricPill(title: "XMP", value: "\(bundle.sidecarCount)")
                    PreviewMetricPill(title: "视频", value: "\(bundle.videoCount)")
                }

                ForEach(sortedFiles.prefix(4)) { file in
                    PreviewFactRow(title: file.kind.title, value: file.fileName)
                }
            }
        }
    }

    private var metadataPanel: some View {
        PreviewRailSection(title: "元数据") {
            VStack(alignment: .leading, spacing: 10) {
                PreviewFactRow(title: "尺寸", value: bundle.preferredDisplayFile?.pixelSizeTitle ?? "尺寸未识别")
                PreviewFactRow(title: "大小", value: bundle.totalByteSizeTitle)
                PreviewFactRow(title: "地点", value: bundle.locationTitle)
                PreviewFactRow(title: "设备", value: bundle.deviceTitle)
            }
        }
    }
}

private struct PreviewRailSection<Content: View>: View {
    let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PreviewPalette.mutedText)
                .textCase(.uppercase)

            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PreviewPalette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(PreviewPalette.hairline, lineWidth: 1)
        }
    }
}

private struct PreviewChip: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(.white.opacity(0.86))
            .background(PreviewPalette.elevatedSurface, in: Capsule())
    }
}

private struct PreviewMetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2)
                .foregroundStyle(PreviewPalette.mutedText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PreviewPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct PreviewFactRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PreviewPalette.mutedText)
                .frame(width: 58, alignment: .leading)

            Text(value)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }
}

private struct BundleInspectorContent: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var showsBasicInfo = false
    @State private var showsGroupingTools = false
    @State private var showsFileDetails = false

    let bundle: PhotoBundle
    let relatedBundles: [PhotoBundle]
    let showsPreviewButton: Bool

    private var siblingBundles: [PhotoBundle] {
        relatedBundles.filter { $0.id != bundle.id }
    }

    private var displayedIssues: [CullingIssue] {
        library.visibleIssues(for: bundle)
    }

    private var dismissedKinds: [CullingIssue.Kind] {
        library.dismissedIssueKinds(for: bundle)
    }

    private var hiddenKindsBySettings: [CullingIssue.Kind] {
        let activeKinds = Set(library.enabledIssueKinds)
        return Array(Set(bundle.issues.map(\.kind)).subtracting(activeKinds)).sorted { $0.rawValue < $1.rawValue }
    }

    private var pendingMergeSource: PhotoBundle? {
        library.pendingGroupMergeSource
    }

    private var isPendingMergeSource: Bool {
        pendingMergeSource?.id == bundle.id
    }

    private var canMergePendingIntoCurrent: Bool {
        guard let pendingMergeSource else { return false }
        return pendingMergeSource.id != bundle.id
    }

    private var canSplitFromGroup: Bool {
        relatedBundles.count > 1
    }

    private var relationSummary: String {
        let parts = [
            bundle.displayCount > 0 ? "\(bundle.displayCount) 张显示图" : nil,
            bundle.rawCount > 0 ? "\(bundle.rawCount) 个 RAW" : nil,
            bundle.sidecarCount > 0 ? "\(bundle.sidecarCount) 个 XMP" : nil,
            bundle.videoCount > 0 ? "\(bundle.videoCount) 个视频" : nil
        ].compactMap { $0 }

        return parts.isEmpty ? "\(bundle.files.count) 个文件" : parts.joined(separator: " · ")
    }

    private var primaryFileName: String {
        bundle.preferredDisplayFile?.fileName ?? sortedFiles.first?.fileName ?? "未识别文件"
    }

    private var primaryFormatSummary: String {
        let extensions = sortedFiles
            .map { file in
                let ext = file.url.pathExtension.uppercased()
                return ext.isEmpty ? file.kind.title : ext
            }

        var seen = Set<String>()
        let ordered = extensions.filter { seen.insert($0).inserted }
        return ordered.joined(separator: " · ")
    }

    private var primarySizeSummary: String {
        bundle.preferredDisplayFile?.pixelSizeTitle
            ?? sortedFiles.compactMap(\.pixelSizeTitle).first
            ?? "尺寸未识别"
    }

    private var folderName: String {
        let baseURL = bundle.previewURL ?? bundle.files.first?.url
        return baseURL?.deletingLastPathComponent().lastPathComponent ?? "未知来源"
    }

    private var groupingStateTitle: String {
        bundle.isManuallyGrouped ? "已手动调整" : "自动分组"
    }

    private var groupingDescription: String {
        if bundle.isManuallyGrouped {
            return "这张照片的相似关系已经被你手动改过，后续重扫会保留这次调整。"
        }

        return "当前相似关系来自自动识别。你可以把它拆出当前组，也可以和别的照片重新合组。"
    }

    private var pendingMergeHint: String? {
        guard let pendingMergeSource else { return nil }

        if pendingMergeSource.id == bundle.id {
            return "这张已经设为待合并照片，去另一张照片里点“和待合并照片放到同一组”即可。"
        }

        return "待合并照片：\(pendingMergeSource.title)。如果这张也属于同一组，点下方按钮就会把两边合到一起。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            InspectorCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("当前照片")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    Button {
                        library.openPreview(for: bundle.id)
                    } label: {
                        PhotoThumbnailView(
                            url: bundle.previewURL,
                            maxPixelSize: 1400,
                            contentMode: .fit
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 208)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            HStack(spacing: 6) {
                                DecisionBadge(decision: bundle.decision)

                                if bundle.isLocked {
                                    Image(systemName: "lock.fill")
                                        .font(.caption.weight(.semibold))
                                        .padding(6)
                                        .background(.regularMaterial, in: Circle())
                                }
                            }
                            .padding(10)
                        }
                    }
                    .buttonStyle(.plain)

                    FaceStripView(url: bundle.previewURL, maxFaces: 8)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(bundle.title)
                            .font(.title3.weight(.semibold))
                            .textSelection(.enabled)
                        Text(bundle.capturedAtTitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        if bundle.cameraModel != nil {
                            CaptureDeviceLabel(title: bundle.deviceTitle)
                        }

                        if bundle.colorLabel != nil || bundle.isProcessed {
                            BundleMetaStatusRow(bundle: bundle)
                        }
                    }
                }
            }

            InspectorCard {
                VStack(alignment: .leading, spacing: 12) {
                    InspectorSectionTitle("当前状态")

                    HStack(spacing: 8) {
                        DecisionBadge(decision: bundle.decision)

                        if bundle.rating > 0 {
                            InspectorStatusChip(title: "\(bundle.rating) 星")
                        }

                        if bundle.isFavorite {
                            FavoriteBadge()
                        }

                        if let colorLabel = bundle.colorLabel {
                            ColorLabelBadge(colorLabel: colorLabel)
                        }

                        if bundle.isLocked {
                            InspectorStatusChip(title: "已锁定")
                        }

                        if bundle.isProcessed {
                            ProcessedBadge()
                        }

                        if bundle.isManuallyGrouped {
                            InspectorStatusChip(title: "手动分组")
                        }

                    }

                    HStack(spacing: 8) {
                        Button("保留") {
                            library.updateDecision(for: bundle.id, decision: .keep)
                        }
                        .buttonStyle(.borderedProminent)

                        Button("拒绝") {
                            library.updateDecision(for: bundle.id, decision: .reject)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bundle.isProtectedFromTrash)
                        .help(bundle.trashProtectionSummary.map { "已\($0)保护，不能拒绝" } ?? "把这张照片放入删除篮")
                    }

                    HStack(spacing: 8) {
                        if showsPreviewButton {
                            Button("Space 放大预览") {
                                library.openPreview(for: bundle.id)
                            }
                            .buttonStyle(.bordered)
                        }

                        Button(bundle.isProcessed ? "取消已处理" : "标记为已处理") {
                            library.toggleProcessed(for: bundle.id)
                        }
                        .buttonStyle(.bordered)

                        Button(bundle.isFavorite ? "取消收藏" : "加入收藏") {
                            library.toggleFavorite(for: bundle.id)
                        }
                        .buttonStyle(.bordered)

                        Button(bundle.isLocked ? "取消锁定" : "锁定保护") {
                            library.toggleLock(for: bundle.id)
                        }
                        .buttonStyle(.bordered)

                    }

                    StarRatingView(rating: bundle.rating) { value in
                        library.updateRating(for: bundle.id, rating: value)
                    }

                    DisclosureGroup("更多操作") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("颜色标签")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                                ForEach(PhotoColorLabel.allCases) { colorLabel in
                                    ColorLabelChoiceButton(
                                        colorLabel: colorLabel,
                                        isSelected: bundle.colorLabel == colorLabel
                                    ) {
                                        library.updateColorLabel(for: bundle.id, colorLabel: colorLabel)
                                    }
                                }
                            }

                            if bundle.colorLabel != nil {
                                Button("清除颜色标签") {
                                    library.updateColorLabel(for: bundle.id, colorLabel: nil)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.top, 8)
                    }
                }
            }

            if !siblingBundles.isEmpty {
                InspectorCard {
                    VStack(alignment: .leading, spacing: 12) {
                        InspectorSectionTitle("同组候选")

                        ForEach(siblingBundles) { candidate in
                            Button {
                                library.selectBundle(candidate.id)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(candidate.title)
                                            .font(.callout.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(candidate.fileSummary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)

                                        if candidate.cameraModel != nil {
                                            CaptureDeviceLabel(title: candidate.deviceTitle)
                                        }

                                        if candidate.colorLabel != nil || candidate.isProcessed {
                                            BundleMetaStatusRow(bundle: candidate)
                                        }
                                    }

                                    Spacer()

                                    if candidate.rating > 0 {
                                        Text("\(candidate.rating) 星")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    DecisionBadge(decision: candidate.decision)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            InspectorCard {
                VStack(alignment: .leading, spacing: 12) {
                    InspectorSectionTitle("提醒")

                    if displayedIssues.isEmpty {
                        Text(emptyIssueMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(displayedIssues) { issue in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(issue.summary)
                                    .font(.callout.weight(.semibold))

                                Text(issue.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Button("标记为误判") {
                                    library.markIssueAsFalsePositive(for: bundle.id, kind: issue.kind)
                                }
                                .buttonStyle(.link)
                            }
                            .padding(10)
                            .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }

                    if !dismissedKinds.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("已标记为误判")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(dismissedKinds, id: \.self) { kind in
                                HStack(spacing: 10) {
                                    Text(kind.title)
                                        .font(.callout)
                                    Spacer()
                                    Button("恢复提示") {
                                        library.restoreDismissedIssue(for: bundle.id, kind: kind)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(10)
                                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }

                    if !hiddenKindsBySettings.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("按当前设置隐藏")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(hiddenKindsBySettings.map(\.title).joined(separator: "、"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            InspectorCard {
                DisclosureGroup(isExpanded: $showsBasicInfo) {
                    VStack(alignment: .leading, spacing: 12) {
                        InspectorFactRow(title: "代表文件", value: primaryFileName)
                        InspectorFactRow(title: "主要格式", value: primaryFormatSummary)
                        InspectorFactRow(title: "主要尺寸", value: primarySizeSummary)
                        InspectorFactRow(title: "拍摄时间", value: bundle.capturedAtTitle)
                        InspectorFactRow(title: "拍摄设备", value: bundle.deviceTitle)
                        InspectorFactRow(title: "地点线索", value: bundle.locationTitle)
                        InspectorFactRow(title: "总大小", value: bundle.totalByteSizeTitle)
                        InspectorFactRow(title: "来源文件夹", value: folderName)
                        InspectorFactRow(title: "文件关系", value: relationSummary)
                        InspectorFactRow(
                            title: "所在相似组",
                            value: relatedBundles.count > 1
                                ? "同一瞬间里共 \(relatedBundles.count) 张候选"
                                : "当前单独成组"
                        )
                    }
                    .padding(.top, 10)
                } label: {
                    InspectorSectionTitle("照片信息")
                }
            }

            InspectorCard {
                DisclosureGroup(isExpanded: $showsGroupingTools) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            InspectorStatusChip(title: groupingStateTitle)

                            if relatedBundles.count > 1 {
                                InspectorStatusChip(title: "当前组 \(relatedBundles.count) 张")
                            } else {
                                InspectorStatusChip(title: "当前单独成组")
                            }
                        }

                        Text(groupingDescription)
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        if let pendingMergeHint {
                            Text(pendingMergeHint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 8) {
                            if canMergePendingIntoCurrent {
                                Button("和待合并照片放到同一组") {
                                    library.mergePendingGroup(into: bundle.id)
                                }
                                .buttonStyle(.borderedProminent)

                                Button("改成待合并照片") {
                                    library.togglePendingGroupMergeSource(for: bundle.id)
                                }
                                .buttonStyle(.bordered)
                            } else {
                                Button(isPendingMergeSource ? "取消待合并" : "设为待合并照片") {
                                    library.togglePendingGroupMergeSource(for: bundle.id)
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        HStack(spacing: 8) {
                            Button("移出当前相似组") {
                                library.splitBundleFromGroup(bundle.id)
                            }
                            .buttonStyle(.bordered)
                            .disabled(!canSplitFromGroup)

                            if relatedBundles.count > 1 {
                                Button(bundle.isManuallyGrouped ? "把这组全部拆开" : "忽略这次自动分组") {
                                    library.ignoreRecognizedGroup(for: bundle.id)
                                }
                                .buttonStyle(.bordered)
                            }

                            Button("恢复自动分组") {
                                library.restoreRecognizedGrouping(for: bundle.id)
                            }
                            .buttonStyle(.bordered)
                            .disabled(!bundle.isManuallyGrouped)
                        }
                    }
                    .padding(.top, 10)
                } label: {
                    InspectorSectionTitle("分组修正")
                }
            }

            InspectorCard {
                DisclosureGroup(isExpanded: $showsFileDetails) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(sortedFiles) { file in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(file.fileName)
                                            .font(.callout.weight(.medium))
                                            .textSelection(.enabled)
                                        Text(file.url.path)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(file.kind.title)
                                            .font(.caption.weight(.semibold))
                                        if let pixelSizeTitle = file.pixelSizeTitle {
                                            Text(pixelSizeTitle)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(file.byteSizeTitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(10)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.top, 10)
                } label: {
                    InspectorSectionTitle("文件明细")
                }
            }
        }
    }

    private var sortedFiles: [PhotoFile] {
        bundle.files.sorted { lhs, rhs in
            if lhs.kind.sortOrder == rhs.kind.sortOrder {
                return lhs.fileName < rhs.fileName
            }
            return lhs.kind.sortOrder < rhs.kind.sortOrder
        }
    }

    private var emptyIssueMessage: String {
        if !dismissedKinds.isEmpty {
            return "当前没有还在生效的风险提醒。"
        }

        if !hiddenKindsBySettings.isEmpty {
            return "当前风险提示已经按你的设置隐藏。"
        }

        return "当前没有明显的风险提醒。"
    }
}

private struct InspectorCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(.separator.opacity(0.45), lineWidth: 1)
        }
    }
}

private struct InspectorSectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.headline)
    }
}

private struct InspectorFactRow: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
        }
    }
}

private struct InspectorStatusChip: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
    }
}

private struct ColorLabelChoiceButton: View {
    let colorLabel: PhotoColorLabel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "circle.fill")
                    .foregroundStyle(colorLabel.tint)
                Text(colorLabel.title)
                    .font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(borderColor, lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private var backgroundColor: Color {
        isSelected ? colorLabel.tint.opacity(0.16) : Color(nsColor: .controlBackgroundColor)
    }

    private var borderColor: Color {
        isSelected ? colorLabel.tint : Color(nsColor: .separatorColor)
    }
}

private struct InspectorEmptyState: View {
    @Environment(PhotoLibraryStore.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("当前照片")
                .font(.headline)
            Text("先在时间线或同一瞬间里点一张照片，这里就会显示它的预览、关系和废片提示。")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(library.shortcutOverviewText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(.separator.opacity(0.45), lineWidth: 1)
        }
    }
}

private struct InspectorMissingState: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("当前这张照片已经不在列表里了。")
                .font(.title3.weight(.semibold))
            Button("关闭") {
                onClose()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

private extension PhotoFileKind {
    var sortOrder: Int {
        switch self {
        case .display:
            return 0
        case .raw:
            return 1
        case .sidecar:
            return 2
        case .video:
            return 3
        }
    }
}

#Preview("Inspector") {
    SelectedBundleInspector()
        .environment(PhotoLibraryStore.preview)
}

#Preview("Preview Sheet") {
    let store = PhotoLibraryStore.preview

    return BundlePreviewSheet(target: BundlePreviewTarget(id: store.bundles[0].id))
        .environment(store)
}
