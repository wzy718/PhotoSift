import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AppShellView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var selection: AppTab? = .project
    @State private var isDropTargeted = false
    @State private var showsClearConfirmation = false

    var body: some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(AppTab.allCases) { tab in
                        Button {
                            selectSidebarTab(tab)
                        } label: {
                            SidebarTabRow(
                                tab: tab,
                                isSelected: currentTab == tab
                            )
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .accessibilityLabel(tab.title)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
            }
            .navigationTitle("PhotoSift")
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .safeAreaInset(edge: .bottom) {
                ScanStatusFooter(
                    state: library.scanState,
                    count: library.bundles.count,
                    visitedCount: library.visitedFileCount,
                    importedCount: library.importedFileCount,
                    issueBundleCount: library.stats.issueBundleCount,
                    currentFolderName: library.currentScanningFolderName,
                    hasPausedScan: library.hasPausedScan
                )
            }
        } detail: {
            VStack(spacing: 0) {
                if let feedback = globalFeedback {
                    GlobalActionFeedbackBanner(
                        feedback: feedback,
                        onAction: library.performFeedbackAction,
                        onDismiss: library.dismissFeedback
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                }

                if shouldShowInspectorPanel {
                    HSplitView {
                        primaryContentView
                        SelectedBundleInspector()
                    }
                } else {
                    primaryContentView
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        library.presentFolderImporter()
                    } label: {
                        Label("导入", systemImage: "folder.badge.plus")
                    }
                    .disabled(library.hasRunningScan)

                    if library.canRescanCurrentProject {
                        Button {
                            library.rescanCurrentProject()
                        } label: {
                            Label(library.scanActionTitle, systemImage: "arrow.clockwise")
                        }
                    }

                    if library.canPauseScan {
                        Button {
                            library.pauseScan()
                        } label: {
                            Label("暂停扫描", systemImage: "pause.circle")
                        }
                    }

                    if library.canCancelScan {
                        Button {
                            library.cancelScan()
                        } label: {
                            Label("取消扫描", systemImage: "stop.circle")
                        }
                    }

                    Button {
                        library.presentExportSheet()
                    } label: {
                        Label("导出", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!library.canExportLibrary)

                    if supportsInspectorPanel {
                        Button {
                            library.toggleInspectorVisibility()
                        } label: {
                            Label(library.isInspectorVisible ? "收起信息" : "信息", systemImage: "sidebar.right")
                        }
                        .keyboardShortcut("i", modifiers: [])
                    }

                    if library.canCloseCurrentProject || library.canClearCurrentProject {
                        Menu {
                            if library.canCloseCurrentProject {
                                Button {
                                    library.closeCurrentProject()
                                } label: {
                                    Label("关闭当前项目", systemImage: "xmark.circle")
                                }
                            }

                            if library.canClearCurrentProject {
                                Button(role: .destructive) {
                                    showsClearConfirmation = true
                                } label: {
                                    Label("清空当前项目", systemImage: "trash")
                                }
                            }
                        } label: {
                            Label("项目", systemImage: "ellipsis.circle")
                        }
                    }
                }
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted, perform: handleDroppedItems)
        .overlay {
            if isDropTargeted {
                DropImportOverlay()
                    .padding(20)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
        .onChange(of: library.tabNavigationRequestID) {
            if let requestedTab = library.requestedTab {
                selection = requestedTab
            }
        }
        .onChange(of: library.currentProjectID) {
            library.setInspectorVisibility(false)

            if library.currentProjectID == nil {
                selection = .project
            }
        }
        .onChange(of: library.bundles.count) {
            if library.bundles.isEmpty {
                library.setInspectorVisibility(false)
            }
        }
        .alert("确认清空当前项目？", isPresented: $showsClearConfirmation) {
            Button("清空项目", role: .destructive) {
                library.clearLibrary()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("这会清掉当前界面里的照片、已记住的来源权限和本地项目记录。原始照片文件不会被删除。")
        }
        .background {
            BundlePreviewWindowPresenter(target: library.previewTarget, library: library)
                .frame(width: 0, height: 0)
        }
        .sheet(isPresented: exportSheetBinding) {
            ExportSelectionSheet()
                .environment(library)
        }
        .frame(minWidth: 1120, minHeight: 720)
    }

    private var currentTab: AppTab {
        selection ?? .project
    }

    private var supportsInspectorPanel: Bool {
        switch currentTab {
        case .timeline, .moments, .trash:
            return true
        case .project, .settings:
            return false
        }
    }

    private var shouldShowInspectorPanel: Bool {
        supportsInspectorPanel && library.isInspectorVisible
    }

    private var primaryContentView: some View {
        Group {
            currentTab.content()
        }
        .id(currentTab)
        .frame(minWidth: 720, maxWidth: .infinity, maxHeight: .infinity)
    }

    private var globalFeedback: ActionFeedback? {
        guard currentTab == .project else { return nil }
        return library.actionFeedback
    }

    private var exportSheetBinding: Binding<Bool> {
        Binding(
            get: { library.isExportSheetPresented },
            set: { isPresented in
                if isPresented {
                    library.presentExportSheet()
                } else {
                    library.dismissExportSheet()
                }
            }
        )
    }

    private func handleDroppedItems(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }

        Task { @MainActor in
            let result = await loadDroppedItems(from: providers)
            library.importDroppedFolders(result.urls, loadErrors: result.errors)
        }

        return true
    }

    private func loadDroppedItems(from providers: [NSItemProvider]) async -> DroppedImportResult {
        var urls: [URL] = []
        var errors: [String] = []

        for provider in providers {
            let result = await loadDroppedItem(from: provider)
            urls.append(contentsOf: result.urls)
            errors.append(contentsOf: result.errors)
        }

        return DroppedImportResult(urls: urls, errors: errors)
    }

    private func loadDroppedItem(from provider: NSItemProvider) async -> DroppedImportResult {
        guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else {
            return DroppedImportResult(
                urls: [],
                errors: ["有一个拖入项目不是本地文件夹，已经跳过。"]
            )
        }

        do {
            let data = try await provider.loadFileURLData()
            guard let url = URL(dataRepresentation: data, relativeTo: nil) else {
                return DroppedImportResult(
                    urls: [],
                    errors: ["有一个拖入项目格式不对，已经跳过。"]
                )
            }
            return DroppedImportResult(urls: [url], errors: [])
        } catch {
            return DroppedImportResult(
                urls: [],
                errors: ["有一个拖入项目没读出来，已经跳过。"]
            )
        }
    }
    private func selectSidebarTab(_ tab: AppTab) {
        guard selection != tab else { return }
        selection = tab
    }
}

private struct BundlePreviewWindowPresenter: NSViewRepresentable {
    let target: BundlePreviewTarget?
    let library: PhotoLibraryStore

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(target: target, library: library)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.closeWindow()
    }

    final class Coordinator: NSObject, NSWindowDelegate {
        private var window: NSWindow?
        private var hostingController: NSHostingController<BundlePreviewWindowRoot>?
        private var isClosingProgrammatically = false

        func update(target: BundlePreviewTarget?, library: PhotoLibraryStore) {
            guard let target else {
                closeWindow()
                return
            }

            let rootView = BundlePreviewWindowRoot(target: target, library: library)

            if let window, let hostingController {
                hostingController.rootView = rootView
                window.title = "照片预览"
                window.makeKeyAndOrderFront(nil)
                return
            }

            let hostingController = NSHostingController(rootView: rootView)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1360, height: 860),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "照片预览"
            window.contentViewController = hostingController
            window.minSize = NSSize(width: 980, height: 640)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            window.makeKeyAndOrderFront(nil)

            self.hostingController = hostingController
            self.window = window
        }

        func closeWindow() {
            guard let window else { return }
            isClosingProgrammatically = true
            window.close()
            isClosingProgrammatically = false
            self.window = nil
            hostingController = nil
        }

        func windowWillClose(_ notification: Notification) {
            guard !isClosingProgrammatically else { return }
            let library = hostingController?.rootView.library
            window = nil
            hostingController = nil
            Task { @MainActor in
                library?.dismissPreview()
            }
        }
    }
}

private struct BundlePreviewWindowRoot: View {
    let target: BundlePreviewTarget
    let library: PhotoLibraryStore

    var body: some View {
        BundlePreviewSheet(target: target)
            .environment(library)
    }
}

private struct SidebarTabRow: View {
    let tab: AppTab
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tab.systemImage)
                .font(.callout)
                .frame(width: 18)

            Text(tab.title)
                .font(.callout.weight(isSelected ? .semibold : .regular))

            Spacer(minLength: 0)
        }
        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(backgroundColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var backgroundColor: Color {
        isSelected ? Color.accentColor.opacity(0.14) : .clear
    }
}

private struct ScanStatusFooter: View {
    let state: ScanState
    let count: Int
    let visitedCount: Int
    let importedCount: Int
    let issueBundleCount: Int
    let currentFolderName: String?
    let hasPausedScan: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: state.iconName)
                    .foregroundStyle(state.tint)
                Text(state.title)
                    .font(.callout)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if state.isScanning {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text(summaryLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let detailLine {
                Text(detailLine)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var summaryLine: String {
        guard count > 0 else {
            if importedCount > 0 {
                return "已整理出 \(importedCount) 个可用文件"
            }

            if visitedCount > 0 {
                return "已扫 \(visitedCount) 个文件"
            }

            return "导入文件夹后开始整理"
        }

        if issueBundleCount > 0 {
            return "\(count) 组照片 · \(issueBundleCount) 组有提示"
        }

        return "\(count) 组照片"
    }

    private var detailLine: String? {
        if state.isScanning {
            if let currentFolderName, !currentFolderName.isEmpty {
                return "正在扫描 \(currentFolderName)"
            }

            if visitedCount > 0 || importedCount > 0 {
                return "已扫 \(visitedCount) 个文件 · 识别 \(importedCount) 个可用文件"
            }

            return "正在准备扫描"
        }

        if hasPausedScan {
            return "已暂停，可以从上次停下的位置继续。"
        }

        if visitedCount > 0 || importedCount > 0 {
            return "已扫 \(visitedCount) 个文件 · 识别 \(importedCount) 个可用文件"
        }

        return nil
    }
}

private struct GlobalActionFeedbackBanner: View {
    let feedback: ActionFeedback
    let onAction: (ActionFeedbackAction) -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Label(feedback.title, systemImage: iconName)
                    .font(.headline)
                    .foregroundStyle(color)

                ForEach(feedback.details, id: \.self) { detail in
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Spacer()

            HStack(spacing: 10) {
                if let action = feedback.action {
                    Button(action.title) {
                        onAction(action)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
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

private struct DropImportOverlay: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.tint.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
            }
            .overlay {
                VStack(spacing: 14) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.tint)

                    Text("松开即可导入文件夹")
                        .font(.title3.weight(.semibold))

                    Text("支持直接拖入照片文件夹、存储卡或移动硬盘。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(32)
            }
    }
}

private struct DroppedImportResult {
    var urls: [URL]
    var errors: [String]
}

private extension NSItemProvider {
    func loadFileURLData() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, error in
                if let data {
                    continuation.resume(returning: data)
                    return
                }

                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(throwing: CocoaError(.fileReadUnknown))
                }
            }
        }
    }
}

#Preview {
    AppShellView()
        .environment(PhotoLibraryStore.preview)
}
