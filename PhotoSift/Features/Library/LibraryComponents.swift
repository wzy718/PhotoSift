import AppKit
import ImageIO
import SwiftUI
import Vision

struct EmptyLibraryView: View {
    let title: String
    let message: String
    let actionTitle: String
    var actionSystemImage: String = "folder.badge.plus"
    let action: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            Button(action: action) {
                Label(actionTitle, systemImage: actionSystemImage)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct PhotoBundleCard: View {
    @Environment(PhotoLibraryStore.self) private var library
    let bundle: PhotoBundle
    var isSelected: Bool = false
    var thumbnailHeight: CGFloat = 136
    var onSelect: (() -> Void)?
    var onKeep: () -> Void
    var onReject: () -> Void
    var onRate: (Int) -> Void
    @State private var isHovering = false

    private var displayedIssues: [CullingIssue] {
        library.visibleIssues(for: bundle)
    }

    private var relatedBundles: [PhotoBundle] {
        library.relatedBundles(for: bundle.id)
    }

    private var dismissedIssueKinds: [CullingIssue.Kind] {
        library.dismissedIssueKinds(for: bundle)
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

    private var colorLabelMenuTitle: String {
        bundle.colorLabel.map { "颜色标签：\($0.title)" } ?? "颜色标签"
    }

    private var showsQuickActions: Bool {
        isSelected || isHovering
    }

    private var cardHeight: CGFloat {
        thumbnailHeight + 94
    }

    private var issueCount: Int {
        displayedIssues.count
    }

    private var summaryLine: String {
        let timeText = bundle.capturedAt.map(Self.timeFormatter.string(from:)) ?? "时间未识别"
        let parts: [String?] = [
            timeText,
            bundle.cameraModel == nil ? nil : bundle.deviceTitle,
            fileFormatSummary
        ]

        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private var fileFormatSummary: String? {
        guard bundle.files.count > 1 else { return nil }

        let parts = [
            primaryDisplayFormatTitle,
            bundle.hasRaw ? "RAW" : nil,
            bundle.hasSidecar ? "XMP" : nil,
            bundle.files.contains(where: { $0.kind == .video }) ? "视频" : nil
        ]
        .compactMap { $0 }

        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " + ")
    }

    private var primaryDisplayFormatTitle: String? {
        guard let displayFile = bundle.preferredDisplayFile else { return nil }

        let ext = displayFile.url.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        switch ext {
        case "":
            return "JPG"
        case "JPEG":
            return "JPG"
        default:
            return ext
        }
    }

    private var metaSummary: String? {
        var parts: [String] = []

        if bundle.rating > 0 {
            parts.append("\(bundle.rating) 星")
        }

        if bundle.isFavorite {
            parts.append("收藏")
        }

        if let colorLabel = bundle.colorLabel {
            parts.append(colorLabel.shortTitle)
        }

        if bundle.isProcessed {
            parts.append("已处理")
        }

        if bundle.isLocked {
            parts.append("锁定")
        }

        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PhotoThumbnailView(url: bundle.previewURL)
                .frame(height: thumbnailHeight)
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
                    .padding(8)
                }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 6) {
                        if issueCount > 0 {
                            CompactIssueCountBadge(count: issueCount)
                        }
                    }
                    .padding(8)
                }
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onTapGesture {
                    onSelect?()
                }
                .onTapGesture(count: 2) {
                    library.openPreview(for: bundle.id)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(bundle.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .opacity(showsQuickActions ? 1 : 0)

                Text(summaryLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(metaSummary ?? " ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .opacity(metaSummary == nil || !showsQuickActions ? 0 : 1)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect?()
            }
            .onTapGesture(count: 2) {
                library.openPreview(for: bundle.id)
            }

            HStack(spacing: 8) {
                Button(action: onKeep) {
                    Label("保留", systemImage: "checkmark")
                }
                .labelStyle(.iconOnly)
                .help("保留（\(library.shortcutKeyLabel(for: .keep))）")

                Button(action: onReject) {
                    Label("拒绝", systemImage: "xmark")
                }
                .labelStyle(.iconOnly)
                .disabled(bundle.isProtectedFromTrash)
                .help(bundle.trashProtectionSummary.map { "已\($0)保护，不能拒绝" } ?? "拒绝（\(library.shortcutKeyLabel(for: .reject))）")

                Spacer(minLength: 0)

                StarRatingView(rating: bundle.rating, onRate: onRate)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .opacity(showsQuickActions ? 1 : 0)
            .allowsHitTesting(showsQuickActions)
        }
        .padding(10)
        .frame(height: cardHeight, alignment: .top)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            Button("放大预览") {
                library.openPreview(for: bundle.id)
            }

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

            Divider()

            if canMergePendingIntoCurrent {
                Button("和待合并照片放到同一组") {
                    library.mergePendingGroup(into: bundle.id)
                }

                Button("改成待合并照片") {
                    library.togglePendingGroupMergeSource(for: bundle.id)
                }
            } else {
                Button(isPendingMergeSource ? "取消待合并" : "设为待合并照片") {
                    library.togglePendingGroupMergeSource(for: bundle.id)
                }
            }

            Button("移出当前相似组") {
                library.splitBundleFromGroup(bundle.id)
            }
            .disabled(!canSplitFromGroup)

            if canSplitFromGroup {
                Button(bundle.isManuallyGrouped ? "把这组全部拆开" : "忽略这次自动分组") {
                    library.ignoreRecognizedGroup(for: bundle.id)
                }
            }

            Button("恢复自动分组") {
                library.restoreRecognizedGrouping(for: bundle.id)
            }
            .disabled(!bundle.isManuallyGrouped)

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
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 2)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.separator.opacity(0.55), lineWidth: 1)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: showsQuickActions)
    }

    private var cardBackground: Color {
        if isSelected {
            return Color.accentColor.opacity(0.12)
        }

        if isHovering {
            return Color(nsColor: .controlBackgroundColor)
        }

        return Color(nsColor: .windowBackgroundColor)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

private struct CompactIssueCountBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2.weight(.bold))
            Text("\(count)")
                .font(.caption2.weight(.bold))
        }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .foregroundStyle(Color.orange)
            .background(Color.orange.opacity(0.14), in: Capsule())
            .help(count == 1 ? "这张照片有 1 条提示" : "这张照片有 \(count) 条提示")
    }
}

struct PhotoThumbnailView: View {
    @Environment(PhotoLibraryStore.self) private var library
    let url: URL?
    var maxPixelSize: Int = 520
    var contentMode: ContentMode = .fill
    @State private var image: NSImage?
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color(nsColor: .controlBackgroundColor))

            if let image {
                imageView(image)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo")
                        .font(.system(size: 34))
                    Text(url?.pathExtension.uppercased() ?? "PHOTO")
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(.secondary)
            }
        }
        .clipped()
        .onAppear(perform: startLoading)
        .onDisappear {
            loadTask?.cancel()
        }
        .onChange(of: url) {
            startLoading()
        }
        .onChange(of: maxPixelSize) {
            startLoading()
        }
        .onChange(of: library.thumbnailCacheLocation) {
            startLoading()
        }
    }

    private func startLoading() {
        loadTask?.cancel()
        image = nil

        guard let url else {
            return
        }

        let maxPixelSize = maxPixelSize
        let cacheLocation = library.thumbnailCacheLocation

        loadTask = Task {
            if maxPixelSize > Self.progressivePreviewPixelSize {
                let previewImage = await ThumbnailRenderer.image(
                    for: url,
                    maxPixelSize: Self.progressivePreviewPixelSize,
                    cacheLocation: cacheLocation
                )

                guard !Task.isCancelled else { return }
                await MainActor.run {
                    image = previewImage
                }
            }

            let loadedImage = await ThumbnailRenderer.image(
                for: url,
                maxPixelSize: maxPixelSize,
                cacheLocation: cacheLocation
            )

            guard !Task.isCancelled else { return }
            await MainActor.run {
                image = loadedImage ?? image
            }
        }
    }

    private static let progressivePreviewPixelSize = 1600

    @ViewBuilder
    private func imageView(_ image: NSImage) -> some View {
        if contentMode == .fit {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
        } else {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        }
    }
}

struct ZoomablePhotoCanvas: View {
    @Environment(PhotoLibraryStore.self) private var library
    let url: URL?
    var maxPixelSize: Int = 4096

    @State private var zoomScale: CGFloat = 1
    @State private var accumulatedZoomScale: CGFloat = 1
    @State private var dragOffset: CGSize = .zero
    @State private var accumulatedDragOffset: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Rectangle()
                    .fill(Color.black.opacity(0.94))

                PhotoThumbnailView(
                    url: url,
                    maxPixelSize: maxPixelSize,
                    contentMode: .fit
                )
                .padding(28)
                .scaleEffect(zoomScale)
                .offset(dragOffset)

                CanvasZoomInteractionView(
                    onMagnify: applyMagnification,
                    onScroll: applyScrollZoom,
                    onDoubleClick: toggleZoom,
                    onDrag: applyDrag
                )
                .contentShape(Rectangle())

                VStack {
                    HStack {
                        Spacer()
                        zoomToolbar
                    }
                    .padding(18)

                    Spacer()
                }
            }
            .clipped()
            .onChange(of: proxy.size) {
                resetPositionIfNeeded()
            }
            .onChange(of: url) {
                resetZoom()
            }
        }
    }

    private var zoomToolbar: some View {
        HStack(spacing: 8) {
            Button {
                adjustZoom(by: 1 / 1.25)
            } label: {
                Label("缩小", systemImage: "minus.magnifyingglass")
            }
            .labelStyle(.iconOnly)
            .help("缩小")

            Button("适合窗口") {
                resetZoom()
            }

            Button {
                adjustZoom(by: 1.25)
            } label: {
                Label("放大", systemImage: "plus.magnifyingglass")
            }
            .labelStyle(.iconOnly)
            .help("放大")

            Text("\(Int((zoomScale * 100).rounded()))%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 48, alignment: .trailing)
        }
        .buttonStyle(.bordered)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private func applyMagnification(_ magnification: CGFloat) {
        zoomScale = clampedZoomScale(zoomScale * magnification)
        accumulatedZoomScale = zoomScale
        resetPositionIfNeeded()
    }

    private func applyScrollZoom(_ deltaY: CGFloat) {
        guard abs(deltaY) > 0 else { return }
        let clampedDelta = min(max(deltaY, -36), 36)
        let factor = pow(1.012, clampedDelta * CGFloat(library.previewScrollZoomSpeed))
        adjustZoom(by: factor)
    }

    private func applyDrag(_ delta: CGSize) {
        guard zoomScale > 1.02 else { return }
        accumulatedDragOffset = CGSize(
            width: accumulatedDragOffset.width + delta.width,
            height: accumulatedDragOffset.height + delta.height
        )
        dragOffset = accumulatedDragOffset
    }

    private func toggleZoom() {
        if zoomScale > 1.02 {
            resetZoom()
        } else {
            zoomScale = 2
            accumulatedZoomScale = 2
        }
    }

    private func adjustZoom(by factor: CGFloat) {
        zoomScale = clampedZoomScale(zoomScale * factor)
        accumulatedZoomScale = zoomScale
        resetPositionIfNeeded()
    }

    private func resetZoom() {
        zoomScale = 1
        accumulatedZoomScale = 1
        dragOffset = .zero
        accumulatedDragOffset = .zero
    }

    private func resetPositionIfNeeded() {
        if zoomScale <= 1.02 {
            dragOffset = .zero
            accumulatedDragOffset = .zero
        }
    }

    private func clampedZoomScale(_ scale: CGFloat) -> CGFloat {
        min(max(scale, 1), 6)
    }
}

private struct CanvasZoomInteractionView: NSViewRepresentable {
    var onMagnify: (CGFloat) -> Void
    var onScroll: (CGFloat) -> Void
    var onDoubleClick: () -> Void
    var onDrag: (CGSize) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onMagnify: onMagnify,
            onScroll: onScroll,
            onDoubleClick: onDoubleClick,
            onDrag: onDrag
        )
    }

    func makeNSView(context: Context) -> InteractionView {
        let view = InteractionView()
        view.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ nsView: InteractionView, context: Context) {
        context.coordinator.onMagnify = onMagnify
        context.coordinator.onScroll = onScroll
        context.coordinator.onDoubleClick = onDoubleClick
        context.coordinator.onDrag = onDrag
        nsView.coordinator = context.coordinator
    }

    final class Coordinator {
        var onMagnify: (CGFloat) -> Void
        var onScroll: (CGFloat) -> Void
        var onDoubleClick: () -> Void
        var onDrag: (CGSize) -> Void

        init(
            onMagnify: @escaping (CGFloat) -> Void,
            onScroll: @escaping (CGFloat) -> Void,
            onDoubleClick: @escaping () -> Void,
            onDrag: @escaping (CGSize) -> Void
        ) {
            self.onMagnify = onMagnify
            self.onScroll = onScroll
            self.onDoubleClick = onDoubleClick
            self.onDrag = onDrag
        }
    }

    final class InteractionView: NSView {
        weak var coordinator: Coordinator?

        override var acceptsFirstResponder: Bool { true }

        override func scrollWheel(with event: NSEvent) {
            guard abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else { return }
            coordinator?.onScroll(event.scrollingDeltaY)
        }

        override func magnify(with event: NSEvent) {
            coordinator?.onMagnify(1 + event.magnification)
        }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                coordinator?.onDoubleClick()
            }
        }

        override func mouseDragged(with event: NSEvent) {
            coordinator?.onDrag(CGSize(width: event.deltaX, height: event.deltaY))
        }
    }
}

struct FaceStripView: View {
    let url: URL?
    var maxFaces: Int = 6
    @State private var items: [FaceStripItem] = []
    @State private var hasLoaded = false
    @State private var loadTask: Task<Void, Never>?
    @State private var selectedFace: FaceStripItem?

    var body: some View {
        Group {
            if hasLoaded, !items.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("人脸小窗", systemImage: "person.crop.rectangle.stack")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(items) { item in
                                Button {
                                    selectedFace = item
                                } label: {
                                    Image(nsImage: item.image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 58, height: 58)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(alignment: .bottomTrailing) {
                                            Text("\(item.index)")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 3)
                                                .foregroundStyle(.white)
                                                .background(.black.opacity(0.65), in: Capsule())
                                                .padding(4)
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("点任意人脸可放大看。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .help("方便快速看合照里每个人的表情和清晰度。点一下还能放大检查。")
            }
        }
        .onAppear(perform: startLoading)
        .onDisappear {
            loadTask?.cancel()
        }
        .onChange(of: url) {
            startLoading()
        }
        .onChange(of: maxFaces) {
            startLoading()
        }
        .sheet(item: $selectedFace) { item in
            FaceZoomSheet(item: item)
        }
    }

    private func startLoading() {
        loadTask?.cancel()
        items = []
        hasLoaded = false
        selectedFace = nil

        guard let url else { return }
        let maxFaces = maxFaces

        loadTask = Task {
            let detected = await FaceStripRenderer.images(for: url, maxFaces: maxFaces)
            guard !Task.isCancelled else { return }

            await MainActor.run {
                items = detected.enumerated().map { index, image in
                    FaceStripItem(index: index + 1, image: image)
                }
                hasLoaded = true
            }
        }
    }
}

private enum ThumbnailRenderer {
    private static let memoryCache = NSCache<NSString, NSImage>()

    static func image(
        for url: URL,
        maxPixelSize: Int,
        cacheLocation: ThumbnailCacheLocation
    ) async -> NSImage? {
        let cacheKey = "\(url.path)|\(maxPixelSize)|\(cacheLocation.rawValue)" as NSString

        if let cached = memoryCache.object(forKey: cacheKey) {
            return cached
        }

        return await Task.detached(priority: .utility) {
            if let diskImage = loadFromDisk(url: url, maxPixelSize: maxPixelSize, cacheLocation: cacheLocation) {
                memoryCache.setObject(diskImage, forKey: cacheKey)
                return diskImage
            }

            guard let rendered = renderThumbnail(for: url, maxPixelSize: maxPixelSize) else {
                return nil
            }

            memoryCache.setObject(rendered, forKey: cacheKey)
            saveToDisk(rendered, url: url, maxPixelSize: maxPixelSize, cacheLocation: cacheLocation)
            return rendered
        }.value
    }

    private static func renderThumbnail(for url: URL, maxPixelSize: Int) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]

        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            return nil
        }

        return NSImage(cgImage: thumbnail, size: .zero)
    }

    private static func loadFromDisk(
        url: URL,
        maxPixelSize: Int,
        cacheLocation: ThumbnailCacheLocation
    ) -> NSImage? {
        guard
            let cachedURL = try? ThumbnailCacheStorage.cachedFileURL(
                for: url,
                maxPixelSize: maxPixelSize,
                location: cacheLocation
            ),
            FileManager.default.fileExists(atPath: cachedURL.path),
            let image = NSImage(contentsOf: cachedURL)
        else {
            return nil
        }

        return image
    }

    private static func saveToDisk(
        _ image: NSImage,
        url: URL,
        maxPixelSize: Int,
        cacheLocation: ThumbnailCacheLocation
    ) {
        guard
            let cachedURL = try? ThumbnailCacheStorage.cachedFileURL(
                for: url,
                maxPixelSize: maxPixelSize,
                location: cacheLocation
            ),
            let tiffData = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiffData),
            let pngData = bitmap.representation(using: .png, properties: [:])
        else {
            return
        }

        try? pngData.write(to: cachedURL, options: .atomic)
    }
}

private final class FaceStripCacheEntry: NSObject {
    let images: [NSImage]

    init(images: [NSImage]) {
        self.images = images
    }
}

private struct FaceStripItem: Identifiable {
    let id = UUID()
    let index: Int
    let image: NSImage
}

private struct FaceZoomSheet: View {
    @Environment(\.dismiss) private var dismiss

    let item: FaceStripItem

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("人脸 \(item.index)")
                        .font(.title3.weight(.semibold))
                    Text("放大检查表情和清晰度。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("关闭") {
                    dismiss()
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(20)

            Divider()

            ZStack {
                Rectangle()
                    .fill(Color.black.opacity(0.94))

                Image(nsImage: item.image)
                    .resizable()
                    .scaledToFit()
                    .padding(28)
            }
        }
        .frame(minWidth: 420, minHeight: 420)
    }
}

private enum FaceStripRenderer {
    private static let memoryCache = NSCache<NSString, FaceStripCacheEntry>()
    private static let maxPixelSize = 1800

    static func images(for url: URL, maxFaces: Int) async -> [NSImage] {
        let cacheKeyString = "\(url.path)|\(maxFaces)|face-strip"
        let cacheKey = cacheKeyString as NSString

        if let cached = memoryCache.object(forKey: cacheKey) {
            return cached.images
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let images = detectFaces(for: url, maxFaces: maxFaces)
                memoryCache.setObject(FaceStripCacheEntry(images: images), forKey: cacheKeyString as NSString)
                continuation.resume(returning: images)
            }
        }
    }

    private static func detectFaces(for url: URL, maxFaces: Int) -> [NSImage] {
        guard let cgImage = renderSourceImage(for: url) else {
            return []
        }

        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        do {
            try handler.perform([request])
        } catch {
            return []
        }

        guard let observations = request.results, !observations.isEmpty else {
            return []
        }

        let imageRect = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)

        return observations
            .sorted(by: faceSort)
            .prefix(maxFaces)
            .compactMap { cropRect(for: $0, in: imageRect) }
            .compactMap { cgImage.cropping(to: $0) }
            .map { NSImage(cgImage: $0, size: .zero) }
    }

    private static func renderSourceImage(for url: URL) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]

        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            return nil
        }

        return image
    }

    private static func cropRect(for observation: VNFaceObservation, in imageRect: CGRect) -> CGRect? {
        let normalized = observation.boundingBox

        var rect = CGRect(
            x: normalized.minX * imageRect.width,
            y: (1 - normalized.maxY) * imageRect.height,
            width: normalized.width * imageRect.width,
            height: normalized.height * imageRect.height
        )

        let horizontalPadding = rect.width * 0.18
        let verticalPadding = rect.height * 0.28
        rect = rect.insetBy(dx: -horizontalPadding, dy: -verticalPadding)
        rect = rect.intersection(imageRect).integral

        guard rect.width > 8, rect.height > 8 else {
            return nil
        }

        return rect
    }

    private static func faceSort(lhs: VNFaceObservation, rhs: VNFaceObservation) -> Bool {
        let left = lhs.boundingBox
        let right = rhs.boundingBox
        let sameRowThreshold = 0.12

        if abs(left.midY - right.midY) > sameRowThreshold {
            return left.midY > right.midY
        }

        return left.minX < right.minX
    }
}

struct DecisionBadge: View {
    let decision: PhotoDecision

    var body: some View {
        Label(decision.title, systemImage: decision.systemImage)
            .font(.caption.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(decision.color, in: Capsule())
    }
}

struct IssueBadge: View {
    let issue: CullingIssue

    var body: some View {
        Label(issue.summary, systemImage: "exclamationmark.triangle")
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.orange.opacity(0.13), in: Capsule())
            .foregroundStyle(.orange)
            .help(issue.detail)
    }
}

struct StarRatingView: View {
    let rating: Int
    var onRate: (Int) -> Void

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { value in
                Button {
                    onRate(value == rating ? 0 : value)
                } label: {
                    Image(systemName: value <= rating ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(value <= rating ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .help("\(value) 星")
            }
        }
    }
}

struct BundleMetaStatusRow: View {
    let bundle: PhotoBundle

    var body: some View {
        HStack(spacing: 6) {
            if bundle.isFavorite {
                FavoriteBadge()
            }

            if let colorLabel = bundle.colorLabel {
                ColorLabelBadge(colorLabel: colorLabel)
            }

            if bundle.isProcessed {
                ProcessedBadge()
            }
        }
    }
}

struct FavoriteBadge: View {
    var body: some View {
        Label("已收藏", systemImage: "heart.fill")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.pink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.pink.opacity(0.14), in: Capsule())
    }
}

struct ColorLabelBadge: View {
    let colorLabel: PhotoColorLabel

    var body: some View {
        Label(colorLabel.shortTitle, systemImage: "circle.fill")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(colorLabel.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(colorLabel.tint.opacity(0.14), in: Capsule())
    }
}

struct ProcessedBadge: View {
    var body: some View {
        Label("已处理", systemImage: "checkmark.circle.fill")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.secondary.opacity(0.10), in: Capsule())
    }
}

struct CaptureDeviceLabel: View {
    let title: String

    var body: some View {
        Label(title, systemImage: "camera")
            .font(.caption2.weight(.medium))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

struct LocationHintLabel: View {
    let title: String

    var body: some View {
        Label(title, systemImage: "mappin.and.ellipse")
            .font(.caption2.weight(.medium))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

struct FailureInspectionCard: View {
    let snapshot: FailureInspectionSnapshot
    var tint: Color = .orange
    var maxVisibleItems: Int = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(snapshot.title)
                .font(.headline)
                .foregroundStyle(tint)

            Text(snapshot.summary)
                .font(.callout)
                .foregroundStyle(.secondary)

            ForEach(snapshot.notes, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if snapshot.items.isEmpty {
                Text("这次没有拿到具体文件列表，但上面的说明已经保留下来了。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(snapshot.items.prefix(maxVisibleItems))) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.callout.weight(.medium))

                        Text(item.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(item.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if snapshot.items.count > maxVisibleItems {
                    Text("这里只先展示前 \(maxVisibleItems) 项，剩下的可以按同样方式继续处理。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 1)
        }
    }
}

struct SectionTitle: View {
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

extension PhotoDecision {
    var color: Color {
        switch self {
        case .undecided:
            return .gray
        case .keep:
            return .green
        case .reject:
            return .red
        }
    }
}

extension PhotoColorLabel {
    var tint: Color {
        switch self {
        case .red:
            return .red
        case .yellow:
            return .yellow
        case .green:
            return .green
        case .blue:
            return .blue
        case .purple:
            return .purple
        }
    }
}

extension ScanState {
    var tint: Color {
        switch self {
        case .idle:
            return .secondary
        case .scanning:
            return .blue
        case .paused:
            return .orange
        case .completed:
            return .green
        case .failed:
            return .red
        }
    }
}
