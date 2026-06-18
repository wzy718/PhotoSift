import AppKit
import CryptoKit
import Foundation
import Observation
import SwiftUI

enum ActionFeedbackAction: Equatable {
    case openRecommendedLanding
    case openRecommendedNextStep
    case repairProjectSources
    case resumeScan
    case restartScan
    case openExport
    case revealLatestExportFolder
    case revealTrashLog

    var title: String {
        switch self {
        case .openRecommendedLanding:
            return "去推荐入口"
        case .openRecommendedNextStep:
            return "去下一步"
        case .repairProjectSources:
            return "去修复来源"
        case .resumeScan:
            return "继续扫描"
        case .restartScan:
            return "重新扫描"
        case .openExport:
            return "去导出"
        case .revealLatestExportFolder:
            return "打开导出位置"
        case .revealTrashLog:
            return "打开日志文件"
        }
    }
}

struct ActionFeedback: Equatable {
    enum Tone: Equatable {
        case success
        case warning
        case error
    }

    var tone: Tone
    var title: String
    var details: [String]
    var action: ActionFeedbackAction?

    init(
        tone: Tone,
        title: String,
        details: [String],
        action: ActionFeedbackAction? = nil
    ) {
        self.tone = tone
        self.title = title
        self.details = details
        self.action = action
    }
}

struct FailureInspectionItem: Identifiable, Hashable, Codable {
    let id: UUID
    let title: String
    let reason: String
    let path: String

    init(id: UUID = UUID(), title: String, reason: String, path: String) {
        self.id = id
        self.title = title
        self.reason = reason
        self.path = path
    }
}

struct FailureInspectionSnapshot: Hashable, Codable {
    var title: String
    var summary: String
    var notes: [String]
    var items: [FailureInspectionItem]
}

private struct BundleCullingState: Equatable {
    var decision: PhotoDecision
    var rating: Int
    var isFavorite: Bool
    var colorLabel: PhotoColorLabel?
    var isLocked: Bool
    var processedAt: Date?

    init(bundle: PhotoBundle) {
        decision = bundle.decision
        rating = bundle.rating
        isFavorite = bundle.isFavorite
        colorLabel = bundle.colorLabel
        isLocked = bundle.isLocked
        processedAt = bundle.processedAt
    }

    func apply(to bundle: inout PhotoBundle) {
        bundle.decision = decision
        bundle.rating = rating
        bundle.isFavorite = isFavorite
        bundle.colorLabel = colorLabel
        bundle.isLocked = isLocked
        bundle.processedAt = processedAt
    }
}

private struct BundleCullingUndoEntry {
    var bundleID: PhotoBundle.ID
    var previousState: BundleCullingState
    var selectedBundleID: PhotoBundle.ID?
    var previewBundleID: PhotoBundle.ID?
    var createdAt: Date
    var actionTitle: String
}

struct SkippedFileTypeSummary: Identifiable, Hashable {
    let key: String
    let count: Int

    var id: String { key }

    var title: String {
        key == "__no_extension__" ? "无扩展名" : key.uppercased()
    }
}

struct ProjectFolderStatus: Identifiable, Hashable {
    let folder: PersistedProjectFolder
    let unavailableReason: ProjectFolderUnavailableReason?

    var id: UUID { folder.id }

    var isAvailable: Bool {
        unavailableReason == nil
    }
}

enum ThumbnailCacheStorage {
    static func directoryURL(for location: ThumbnailCacheLocation, fileManager: FileManager = .default) throws -> URL {
        let baseURL: URL

        switch location {
        case .appSupport:
            guard let appSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw CocoaError(.fileNoSuchFile)
            }
            baseURL = appSupportURL.appendingPathComponent("PhotoSift", isDirectory: true)
        case .temporaryDirectory:
            baseURL = fileManager.temporaryDirectory.appendingPathComponent("PhotoSift", isDirectory: true)
        }

        let cacheURL = baseURL.appendingPathComponent("ThumbnailCache", isDirectory: true)
        try fileManager.createDirectory(at: cacheURL, withIntermediateDirectories: true, attributes: nil)
        return cacheURL
    }

    static func cachePathHint(for location: ThumbnailCacheLocation) -> String {
        (try? directoryURL(for: location).path) ?? "暂时不可用"
    }

    static func cachedFileURL(for sourceURL: URL, maxPixelSize: Int, location: ThumbnailCacheLocation) throws -> URL {
        let cacheDirectory = try directoryURL(for: location)
        let identity = cacheIdentity(for: sourceURL, maxPixelSize: maxPixelSize)
        return cacheDirectory.appendingPathComponent("\(identity).png")
    }

    static func clearCache(at location: ThumbnailCacheLocation, fileManager: FileManager = .default) throws {
        let directoryURL = try directoryURL(for: location, fileManager: fileManager)

        if fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.removeItem(at: directoryURL)
        }
    }

    private static func cacheIdentity(for sourceURL: URL, maxPixelSize: Int) -> String {
        let modifiedAt = (try? sourceURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
            .timeIntervalSince1970 ?? 0
        let payload = "\(sourceURL.path)|\(maxPixelSize)|\(modifiedAt)"
        let digest = SHA256.hash(data: Data(payload.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

struct BundlePreviewTarget: Identifiable, Equatable {
    let id: PhotoBundle.ID
}

enum ScanState: Equatable {
    case idle
    case scanning(String)
    case paused(String)
    case completed(String)
    case failed(String)

    var isScanning: Bool {
        if case .scanning = self {
            return true
        }
        return false
    }

    var title: String {
        switch self {
        case .idle:
            return "等待导入"
        case let .scanning(message):
            return message
        case let .paused(message):
            return message
        case let .completed(message):
            return message
        case let .failed(message):
            return message
        }
    }

    var iconName: String {
        switch self {
        case .idle:
            return "tray"
        case .scanning:
            return "arrow.triangle.2.circlepath"
        case .paused:
            return "pause.circle.fill"
        case .completed:
            return "checkmark.circle.fill"
        case .failed:
            return "exclamationmark.triangle.fill"
        }
    }
}

private struct RunningProjectSnapshotContext {
    var projectID: UUID
    var folders: [PersistedProjectFolder]
    var projectMode: ProjectMode
    var rawDeletionPolicy: RawDeletionPolicy
    var savesTrashLog: Bool
    var enabledIssueKinds: [CullingIssue.Kind]
    var lastTrashFailureSnapshot: FailureInspectionSnapshot?
    var lastTrashOperation: TrashOperationLog?
    var lastExportRequest: ExportRequest?
    var lastExportResult: ExportResult?
    var projectTitle: String
}

@MainActor
@Observable
final class PhotoLibraryStore {
    enum PendingScanTermination {
        case pause
        case cancel
    }

    private enum PreferenceKey {
        static let defaultProjectMode = "PhotoSift.defaultProjectMode"
        static let scanPerformanceMode = "PhotoSift.scanPerformanceMode"
        static let thumbnailCacheLocation = "PhotoSift.thumbnailCacheLocation"
        static let shortcutBindings = "PhotoSift.shortcutBindings"
    }

    @ObservationIgnored private let scanner: FileScanService
    @ObservationIgnored private let trashService: TrashService
    @ObservationIgnored private let exportService: ExportService
    @ObservationIgnored private let projectPersistence: ProjectPersistenceService
    @ObservationIgnored private var activeSecurityScopedFolders: [URL]
    @ObservationIgnored private var currentScanTask: Task<Void, Never>?
    @ObservationIgnored private var activeScanSessionID: UUID?
    @ObservationIgnored private var pendingScanTermination: PendingScanTermination?
    @ObservationIgnored private var unavailableProjectFolderIDs: Set<UUID>
    @ObservationIgnored private var unavailableProjectFolderReasons: [UUID: ProjectFolderUnavailableReason]
    @ObservationIgnored private var hasAttemptedInitialRestore: Bool
    @ObservationIgnored private var bundleCullingUndoStack: [BundleCullingUndoEntry]
    @ObservationIgnored private var lastProjectPersistenceAt: Date?

    var currentProjectID: UUID?
    var currentProjectFolders: [PersistedProjectFolder]
    var bundles: [PhotoBundle]
    var selectedBundleID: PhotoBundle.ID?
    var previewBundleID: PhotoBundle.ID?
    var isInspectorVisible: Bool
    var compareSelectionIDs: [PhotoBundle.ID]
    var arenaTargetGroupKey: String?
    var arenaPreferredBundleID: PhotoBundle.ID?
    var arenaNavigationRequestID: UUID?
    var isArenaActive: Bool
    var arenaDisplayedBundleIDs: [PhotoBundle.ID]
    var arenaWinnerRequestID: UUID?
    var arenaRequestedWinnerIndex: Int?
    var requestedTab: AppTab?
    var tabNavigationRequestID: UUID?
    var pendingGroupMergeSourceID: PhotoBundle.ID?
    var isExportSheetPresented: Bool
    var scanState: ScanState
    var skippedFileCount: Int
    var skippedFileTypeCounts: [String: Int]
    var visitedFileCount: Int
    var importedFileCount: Int
    var activeScanCheckpoint: ScanCheckpoint?
    var currentScanningFolderName: String?
    var projectMode: ProjectMode
    var defaultProjectMode: ProjectMode
    var projectSnapshotSavedAt: Date?
    var preparedTimelineProjectID: UUID?
    var activeScanProjectID: UUID?
    var activeScanProjectTitle: String?
    var activeScanStage: ScanStage?
    var activeScanCurrentFolderName: String?
    var activeScanAnalyzedDisplayCount: Int
    var activeScanTotalDisplayCount: Int
    var recentProjects: [RecentProjectStatus]
    var scanPerformanceMode: ScanPerformanceMode
    var thumbnailCacheLocation: ThumbnailCacheLocation
    var shortcutBindings: [ShortcutAction: String]
    var rawDeletionPolicy: RawDeletionPolicy
    var savesTrashLog: Bool
    var enabledIssueKinds: Set<CullingIssue.Kind>
    var lastTrashOperation: TrashOperationLog?
    var latestLoggedTrashOperation: TrashOperationLog?
    var lastTrashFailureSnapshot: FailureInspectionSnapshot?
    var lastExportFolderURL: URL?
    var lastExportRequest: ExportRequest?
    var lastExportResult: ExportResult?
    var actionFeedback: ActionFeedback?
    var lastProjectPersistenceError: String?
    var lastScanFailureMessage: String?

    init(
        scanner: FileScanService = FileScanService(),
        trashService: TrashService = TrashService(),
        exportService: ExportService = ExportService(),
        projectPersistence: ProjectPersistenceService = ProjectPersistenceService(),
        bundles: [PhotoBundle] = []
    ) {
        let initialRecentProjects = (try? projectPersistence.listRecentProjectStatuses()) ?? []

        self.scanner = scanner
        self.trashService = trashService
        self.exportService = exportService
        self.projectPersistence = projectPersistence
        self.activeSecurityScopedFolders = []
        self.currentScanTask = nil
        self.activeScanSessionID = nil
        self.pendingScanTermination = nil
        self.unavailableProjectFolderIDs = []
        self.unavailableProjectFolderReasons = [:]
        self.hasAttemptedInitialRestore = false
        self.bundleCullingUndoStack = []
        self.lastProjectPersistenceAt = nil
        self.currentProjectID = nil
        self.currentProjectFolders = []
        self.bundles = bundles
        self.selectedBundleID = bundles.first?.id
        self.previewBundleID = nil
        self.isInspectorVisible = false
        self.compareSelectionIDs = []
        self.arenaTargetGroupKey = nil
        self.arenaPreferredBundleID = nil
        self.arenaNavigationRequestID = nil
        self.isArenaActive = false
        self.arenaDisplayedBundleIDs = []
        self.arenaWinnerRequestID = nil
        self.arenaRequestedWinnerIndex = nil
        self.requestedTab = nil
        self.tabNavigationRequestID = nil
        self.pendingGroupMergeSourceID = nil
        self.isExportSheetPresented = false
        self.scanState = .idle
        self.skippedFileCount = 0
        self.skippedFileTypeCounts = [:]
        self.visitedFileCount = 0
        self.importedFileCount = bundles.reduce(0) { $0 + $1.files.count }
        self.activeScanCheckpoint = nil
        self.currentScanningFolderName = nil
        let storedDefaultProjectMode = ProjectMode(
            rawValue: UserDefaults.standard.string(forKey: PreferenceKey.defaultProjectMode) ?? ""
        ) ?? .travel
        self.projectMode = storedDefaultProjectMode
        self.defaultProjectMode = storedDefaultProjectMode
        self.projectSnapshotSavedAt = nil
        self.preparedTimelineProjectID = nil
        self.activeScanProjectID = nil
        self.activeScanProjectTitle = nil
        self.activeScanStage = nil
        self.activeScanCurrentFolderName = nil
        self.activeScanAnalyzedDisplayCount = 0
        self.activeScanTotalDisplayCount = 0
        self.recentProjects = initialRecentProjects
        self.scanPerformanceMode = ScanPerformanceMode(
            rawValue: UserDefaults.standard.string(forKey: PreferenceKey.scanPerformanceMode) ?? ""
        ) ?? .balanced
        self.thumbnailCacheLocation = ThumbnailCacheLocation(
            rawValue: UserDefaults.standard.string(forKey: PreferenceKey.thumbnailCacheLocation) ?? ""
        ) ?? .appSupport
        self.shortcutBindings = Self.loadShortcutBindings()
        self.rawDeletionPolicy = .protectRaw
        self.savesTrashLog = true
        self.enabledIssueKinds = Set(CullingIssue.Kind.allCases)
        self.lastTrashOperation = nil
        self.latestLoggedTrashOperation = nil
        self.lastTrashFailureSnapshot = nil
        self.lastExportFolderURL = nil
        self.lastExportRequest = nil
        self.lastExportResult = nil
        self.actionFeedback = nil
        self.lastProjectPersistenceError = nil
        self.lastScanFailureMessage = nil
    }

    var stats: LibraryStats {
        let groupedMoments = Dictionary(grouping: bundles, by: \.groupKey).filter { $0.value.count > 1 }.count
        let issueBundleCount = bundles.filter { !visibleIssues(for: $0).isEmpty }.count
        let issueCount = bundles.reduce(0) { $0 + visibleIssues(for: $1).count }

        return LibraryStats(
            totalBundles: bundles.count,
            rawBundles: bundles.filter(\.hasRaw).count,
            rejectedBundles: rejectedBundles.count,
            keptBundles: bundles.filter { $0.decision == .keep }.count,
            favoriteBundles: bundles.filter(\.isFavorite).count,
            processedBundles: bundles.filter(\.isProcessed).count,
            colorTaggedBundles: bundles.filter { $0.colorLabel != nil }.count,
            issueBundleCount: issueBundleCount,
            issueCount: issueCount,
            groupedMoments: groupedMoments
        )
    }

    var trashPlan: TrashPlan {
        trashService.makePlan(for: rejectedBundles.map(filteredBundle), policy: rawDeletionPolicy)
    }

    func trashPlan(for policy: RawDeletionPolicy) -> TrashPlan {
        trashService.makePlan(for: rejectedBundles.map(filteredBundle), policy: policy)
    }

    var rejectedBundles: [PhotoBundle] {
        bundles.filter { $0.decision == .reject }
    }

    var selectedBundle: PhotoBundle? {
        guard let selectedBundleID else { return nil }
        return bundle(for: selectedBundleID)
    }

    var previewTarget: BundlePreviewTarget? {
        guard let previewBundleID else { return nil }
        return BundlePreviewTarget(id: previewBundleID)
    }

    var previewBundle: PhotoBundle? {
        guard let previewBundleID else { return nil }
        return bundle(for: previewBundleID)
    }

    var pendingGroupMergeSource: PhotoBundle? {
        guard let pendingGroupMergeSourceID else { return nil }
        return bundle(for: pendingGroupMergeSourceID)
    }

    var compareSelectionBundles: [PhotoBundle] {
        compareSelectionIDs.compactMap(bundle(for:))
    }

    var hasSelectedBundle: Bool {
        selectedBundle != nil
    }

    var canRejectSelectedBundle: Bool {
        guard let selectedBundle else { return false }
        return !selectedBundle.isProtectedFromTrash
    }

    var selectedBundleTrashProtectionSummary: String? {
        selectedBundle?.trashProtectionSummary
    }

    var protectedBundleCount: Int {
        bundles.filter(\.isProtectedFromTrash).count
    }

    var canUndoLastTrashOperation: Bool {
        lastTrashOperation != nil
    }

    var canUndoMostRecentAction: Bool {
        latestUndoKind != nil
    }

    var recentTrashOperationForDisplay: TrashOperationLog? {
        lastTrashOperation ?? latestLoggedTrashOperation
    }

    var undoMenuTitle: String {
        switch latestUndoKind {
        case .bundleEdit:
            return "撤销刚才的挑片"
        case .trash:
            return "撤销上一次移入废纸篓"
        case nil:
            return "撤销上一步"
        }
    }

    var trashLogFileURL: URL? {
        trashService.logFileURL
    }

    var projectSnapshotFileURL: URL? {
        projectPersistence.snapshotFileURL
    }

    var hasRecentProjects: Bool {
        !recentProjects.isEmpty
    }

    var hasProjectSnapshotRecord: Bool {
        guard let projectSnapshotFileURL else { return false }
        return FileManager.default.fileExists(atPath: projectSnapshotFileURL.path)
    }

    var canCloseCurrentProject: Bool {
        hasActiveProject && !isCurrentProjectScanning
    }

    var canClearCurrentProject: Bool {
        hasActiveProject && !isCurrentProjectScanning
    }

    var canRescanCurrentProject: Bool {
        !currentProjectFolders.isEmpty && !hasRunningScan
    }

    var canPauseScan: Bool {
        isCurrentProjectScanning && activeScanStage == .discovering
    }

    var canCancelScan: Bool {
        isCurrentProjectScanning
    }

    var canExportLibrary: Bool {
        !bundles.isEmpty
    }

    var hasActiveProject: Bool {
        !currentProjectFolders.isEmpty || !bundles.isEmpty
    }

    var hasRunningScan: Bool {
        activeScanProjectID != nil
    }

    var isCurrentProjectScanning: Bool {
        guard let currentProjectID else { return false }
        return activeScanProjectID == currentProjectID
    }

    var hasBackgroundScan: Bool {
        hasRunningScan && !isCurrentProjectScanning
    }

    var backgroundScanTitle: String? {
        guard hasBackgroundScan else { return nil }
        return activeScanProjectTitle
    }

    var backgroundScanDetail: String? {
        guard hasBackgroundScan else { return nil }

        switch activeScanStage {
        case .discovering:
            if let activeScanCurrentFolderName, !activeScanCurrentFolderName.isEmpty {
                return "“\(activeScanProjectTitle ?? "当前项目")”还在后台扫描 \(activeScanCurrentFolderName)。"
            }
            return "“\(activeScanProjectTitle ?? "当前项目")”还在后台继续扫描。"
        case .analyzing:
            guard activeScanTotalDisplayCount > 0 else {
                return "“\(activeScanProjectTitle ?? "当前项目")”还在后台补充分析。"
            }
            return "“\(activeScanProjectTitle ?? "当前项目")”还在后台补充分析 \(activeScanAnalyzedDisplayCount)/\(activeScanTotalDisplayCount)。"
        case nil:
            return nil
        }
    }

    var recommendedRawDeletionPolicy: RawDeletionPolicy {
        recommendedRawDeletionPolicyForMode(projectMode)
    }

    var recommendedExportRequest: ExportRequest {
        ExportRequest.recommended(
            for: projectMode,
            hasRatedSelection: bundles.contains { $0.rating >= 3 }
        )
    }

    var recommendedExportSummaryText: String {
        let request = recommendedExportRequest
        let layoutText = request.target.usesFileCopy ? "，并且更适合 \(request.folderLayout.title)" : ""

        switch projectMode {
        case .travel:
            return "旅行模式建议优先用“\(request.target.title)”\(layoutText)，方便按日期留档和回看。"
        case .photographer:
            return "摄影师模式建议优先用“\(request.target.title)”\(layoutText)，方便直接进入后期或交付。"
        }
    }

    var thumbnailCachePathHint: String {
        ThumbnailCacheStorage.cachePathHint(for: thumbnailCacheLocation)
    }

    var canRepairUnavailableProjectFolders: Bool {
        hasUnavailableProjectFolders && !isCurrentProjectScanning
    }

    var projectSnapshotPathHint: String {
        projectSnapshotFileURL?.path ?? "还没有生成"
    }

    var hasTrashLogRecord: Bool {
        guard let trashLogFileURL else { return false }
        return FileManager.default.fileExists(atPath: trashLogFileURL.path)
    }

    var currentProjectTrashLogOperationCount: Int {
        guard let currentProjectID else { return 0 }
        return trashService.loggedOperationCount(for: currentProjectID)
    }

    var hasCurrentProjectTrashLogRecord: Bool {
        currentProjectTrashLogOperationCount > 0
    }

    var hasRecentProjectTrashActivity: Bool {
        lastTrashOperation != nil || hasCurrentProjectTrashLogRecord
    }

    var canRevealCurrentProjectTrashLog: Bool {
        hasCurrentProjectTrashLogRecord && hasTrashLogRecord
    }

    var currentProjectTrashLogTitle: String {
        if !hasCurrentProjectTrashLogRecord, lastTrashOperation != nil {
            return "最近 1 次"
        }

        guard hasCurrentProjectTrashLogRecord else { return "暂时没有" }

        if currentProjectTrashLogOperationCount == 1 {
            return "1 次记录"
        }

        return "\(currentProjectTrashLogOperationCount) 次记录"
    }

    var currentProjectTrashLogDetail: String {
        if hasCurrentProjectTrashLogRecord {
            return "当前项目已经记下 \(currentProjectTrashLogOperationCount) 次清理；额外日志文件大小 \(trashLogFileSizeTitle)。"
        }

        if lastTrashOperation != nil {
            return savesTrashLog
                ? "最近一次清理已经跟项目一起记住了；等额外日志文件重新可用后，还能继续累计完整记录。"
                : "外部删除日志虽然已关闭，但当前项目还记着最近一次清理，重开 App 也能继续撤销或回看。"
        }

        return savesTrashLog
            ? "当前项目还没写入额外日志文件。下次移入废纸篓后会自动记下。"
            : "当前已经关闭外部删除日志。之后 App 仍会记住最近一次清理，方便继续撤销和回看。"
    }

    var trashLogPathHint: String {
        trashLogFileURL?.path ?? "暂时不可用"
    }

    var trashLogFileSizeTitle: String {
        guard
            let trashLogFileURL,
            hasTrashLogRecord,
            let fileSize = try? trashLogFileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize
        else {
            return "暂时不可用"
        }

        return ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }

    var projectSnapshotFileSizeTitle: String {
        guard
            let projectSnapshotFileURL,
            hasProjectSnapshotRecord,
            let fileSize = try? projectSnapshotFileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize
        else {
            return "暂时不可用"
        }

        return ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }

    var customizableShortcutActions: [ShortcutAction] {
        ShortcutAction.allCases
    }

    var shortcutOverviewText: String {
        "快捷键：\(shortcutKeyLabel(for: .keep)) 保留，\(shortcutKeyLabel(for: .reject)) 或 Delete 放入删除篮，\(shortcutKeyLabel(for: .compare)) 加入对比，1-5 打星，0 清空星级，\(shortcutKeyLabel(for: .processed)) 标记已处理，左右键切换，Space 放大预览。进擂台后，左右键会改成直接选左图或右图。"
    }

    var arenaShortcutOverviewText: String {
        "擂台里可用左右键或 \(shortcutKeyLabel(for: .arenaPickLeft)) / \(shortcutKeyLabel(for: .arenaPickRight)) 直接选左右，P / X / 数字键仍会作用到当前高亮的这张。"
    }

    var skippedFileTypeSummaries: [SkippedFileTypeSummary] {
        skippedFileTypeCounts
            .map { SkippedFileTypeSummary(key: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count == rhs.count {
                    return lhs.title < rhs.title
                }
                return lhs.count > rhs.count
            }
    }

    var skippedFileSummaryText: String? {
        let items = skippedFileTypeSummaries.prefix(3).map { summary in
            "\(summary.title) \(summary.count)"
        }

        guard !items.isEmpty else { return nil }
        return items.joined(separator: "、")
    }

    var hasPausedScan: Bool {
        !isCurrentProjectScanning && activeScanCheckpoint != nil
    }

    var scanActionTitle: String {
        hasPausedScan ? "继续扫描" : "重新扫描"
    }

    var currentProjectFolderNames: [String] {
        currentProjectFolders.map(\.displayName)
    }

    var projectFolderStatuses: [ProjectFolderStatus] {
        currentProjectFolders.map { folder in
            ProjectFolderStatus(
                folder: folder,
                unavailableReason: unavailableProjectFolderReasons[folder.id]
            )
        }
    }

    var availableProjectFolderCount: Int {
        projectFolderStatuses.filter(\.isAvailable).count
    }

    var unavailableProjectFolderCount: Int {
        projectFolderStatuses.count - availableProjectFolderCount
    }

    var unavailablePermissionFolderCount: Int {
        projectFolderStatuses.filter { $0.unavailableReason == .needsPermission }.count
    }

    var unavailableOfflineFolderCount: Int {
        projectFolderStatuses.filter { $0.unavailableReason == .offline }.count
    }

    var hasUnavailableProjectFolders: Bool {
        unavailableProjectFolderCount > 0
    }

    var unavailableProjectFolderStatuses: [ProjectFolderStatus] {
        projectFolderStatuses.filter { !$0.isAvailable }
    }

    var projectSourceAvailabilitySummary: String {
        guard hasUnavailableProjectFolders else {
            return "这些来源权限已经记住了，下次打开 App 也能继续用。"
        }

        switch (unavailableOfflineFolderCount > 0, unavailablePermissionFolderCount > 0) {
        case (true, true):
            return "有些来源只是设备没接上，有些来源则需要重新授权。把硬盘接回后，再重新选一次失效的文件夹，就能恢复。"
        case (true, false):
            return "这些来源的权限还在，只是设备暂时没连上。把移动硬盘、存储卡或外置 SSD 接回后，再点“\(scanActionTitle)”就能恢复。"
        case (false, true):
            return "这些来源原来的访问权限已经失效了。重新选一次对应文件夹后，就能继续扫描和恢复项目。"
        case (false, false):
            return "有一部分来源暂时不可用。"
        }
    }

    var currentProjectSummary: String {
        let names = currentProjectFolderNames
        guard !names.isEmpty else { return "还没有记住项目来源" }

        if names.count == 1 {
            return names[0]
        }

        return "\(names[0]) 等 \(names.count) 个来源"
    }

    var canSelectPreviousBundle: Bool {
        guard let selectedBundleIndex else { return false }
        return selectedBundleIndex > 0
    }

    var canSelectNextBundle: Bool {
        guard let selectedBundleIndex else { return false }
        return selectedBundleIndex < bundles.count - 1
    }

    var hasComparableMomentGroups: Bool {
        momentGroups.contains { $0.count > 1 }
    }

    var comparableMomentGroupCount: Int {
        momentGroups.filter { $0.count > 1 }.count
    }

    var canOpenArenaMeaningfully: Bool {
        hasComparableMomentGroups || compareSelectionBundles.count == 2
    }

    var canChooseArenaDisplayedPair: Bool {
        isArenaActive && arenaDisplayedBundleIDs.count == 2
    }

    var recommendedLandingTab: AppTab {
        switch projectMode {
        case .travel:
            return .timeline
        case .photographer:
            return .moments
        }
    }

    var momentGroups: [[PhotoBundle]] {
        Dictionary(grouping: bundles, by: \.groupKey)
            .values
            .map { $0.sortedByCaptureDate() }
            .sorted { lhs, rhs in
                (lhs.first?.capturedAt ?? .distantPast) < (rhs.first?.capturedAt ?? .distantPast)
            }
    }

    func bundle(for id: PhotoBundle.ID) -> PhotoBundle? {
        bundles.first(where: { $0.id == id })
    }

    func relatedBundles(for id: PhotoBundle.ID) -> [PhotoBundle] {
        guard let bundle = bundle(for: id) else { return [] }
        return bundles
            .filter { $0.groupKey == bundle.groupKey }
            .sortedByCaptureDate()
    }

    func visibleIssues(for bundle: PhotoBundle) -> [CullingIssue] {
        bundle.issues.filter { issue in
            enabledIssueKinds.contains(issue.kind) && !bundle.dismissedIssueKinds.contains(issue.kind)
        }
    }

    func dismissedIssueKinds(for bundle: PhotoBundle) -> [CullingIssue.Kind] {
        Array(bundle.dismissedIssueKinds).sorted { $0.rawValue < $1.rawValue }
    }

    func compareSelectionIndex(for bundleID: PhotoBundle.ID) -> Int? {
        compareSelectionIDs.firstIndex(of: bundleID).map { $0 + 1 }
    }

    func recommendedBestBundle(in group: [PhotoBundle]) -> PhotoBundle? {
        group.max { lhs, rhs in
            let lhsScore = recommendationScore(for: lhs)
            let rhsScore = recommendationScore(for: rhs)

            if lhsScore == rhsScore {
                return (lhs.capturedAt ?? .distantPast) > (rhs.capturedAt ?? .distantPast)
            }

            return lhsScore < rhsScore
        }
    }

    func recommendedBestSummary(in group: [PhotoBundle]) -> String? {
        guard let recommended = recommendedBestBundle(in: group) else { return nil }

        let visibleIssueCount = visibleIssues(for: recommended).count
        let maxVisibleIssueCount = group.map { visibleIssues(for: $0).count }.max() ?? 0
        let maxPixelArea = group.compactMap { $0.preferredDisplayFile?.pixelArea }.max() ?? 0
        let currentPixelArea = recommended.preferredDisplayFile?.pixelArea ?? 0
        let maxEdgeStrength = group.compactMap { $0.preferredDisplayFile?.edgeStrength }.max() ?? 0
        let currentEdgeStrength = recommended.preferredDisplayFile?.edgeStrength ?? 0

        if visibleIssueCount == 0 && maxVisibleIssueCount > 0 {
            return "推荐 \(recommended.title)：它目前是这组里提示最少的一张。"
        }

        if currentEdgeStrength > 0, abs(maxEdgeStrength - currentEdgeStrength) < 0.008 {
            return "推荐 \(recommended.title)：它目前边缘细节最扎实，更像这组里最清晰的一张。"
        }

        if currentPixelArea > 0, currentPixelArea == maxPixelArea {
            return "推荐 \(recommended.title)：它分辨率更高，后面放大检查或继续后期都会更稳。"
        }

        if recommended.hasRaw {
            return "推荐 \(recommended.title)：它同时带 RAW，后面继续修片会更顺。"
        }

        return "推荐 \(recommended.title)：它当前综合质量更稳，适合作为这组先保留下来的候选。"
    }

    func keepRecommendedBundle(in group: [PhotoBundle]) {
        guard let recommended = recommendedBestBundle(in: group) else { return }
        updateDecision(for: recommended.id, decision: .keep)
        selectBundle(recommended.id)
    }

    func exportPreview(for request: ExportRequest) -> ExportPreviewSummary {
        let matchedBundles = bundlesForExport(request)
        let files = matchedBundles.flatMap(\.files)

        return ExportPreviewSummary(
            bundleCount: matchedBundles.count,
            fileCount: files.count,
            totalBytes: matchedBundles.reduce(0) { total, bundle in
                total + bundle.totalByteSize
            },
            displayFileCount: files.filter { $0.kind == .display }.count,
            rawFileCount: files.filter { $0.kind == .raw }.count,
            sidecarFileCount: files.filter { $0.kind == .sidecar }.count,
            videoFileCount: files.filter { $0.kind == .video }.count
        )
    }

    func presentFolderImporter() {
        guard !hasRunningScan else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前已经有项目在扫描。",
                details: [backgroundScanDetail ?? "等这轮扫描结束后，再导入新的文件夹会更稳。"]
            )
            return
        }

        let panel = NSOpenPanel()
        panel.title = "导入照片文件夹"
        panel.message = "选择包含照片、RAW 或 XMP 的文件夹。"
        panel.prompt = "导入"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true

        if panel.runModal() == .OK {
            importFolders(panel.urls)
        }
    }

    func repairUnavailableProjectFolders() {
        let missingFolders = unavailableProjectFolderStatuses.map(\.folder)
        guard !missingFolders.isEmpty else { return }

        let panel = NSOpenPanel()
        panel.title = "重新连接项目来源"
        panel.message = "请重新选择之前离线的文件夹、存储卡或移动硬盘目录。"
        panel.prompt = "更新来源"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true

        guard panel.runModal() == .OK else { return }

        let bookmarkResult = projectPersistence.makeFolderReferences(from: panel.urls)
        var chosenByPath = Dictionary(uniqueKeysWithValues: zip(panel.urls.map(\.path), bookmarkResult.folders))
        var chosenByName = Dictionary(grouping: bookmarkResult.folders, by: \.displayName)
        var updatedFolders = currentProjectFolders
        var repairedIDs = Set<UUID>()
        var details = bookmarkResult.warnings

        for missing in missingFolders {
            if let replacement = chosenByPath.removeValue(forKey: missing.pathHint) {
                if let index = updatedFolders.firstIndex(where: { $0.id == missing.id }) {
                    updatedFolders[index] = PersistedProjectFolder(
                        id: missing.id,
                        displayName: replacement.displayName,
                        pathHint: replacement.pathHint,
                        bookmarkData: replacement.bookmarkData
                    )
                    repairedIDs.insert(missing.id)
                    removeChosenNameEntry(for: replacement.displayName, path: replacement.pathHint, chosenByName: &chosenByName)
                }
                continue
            }

            if var sameNameFolders = chosenByName[missing.displayName], sameNameFolders.count == 1 {
                let replacement = sameNameFolders.removeFirst()
                chosenByName[missing.displayName] = sameNameFolders
                if let index = updatedFolders.firstIndex(where: { $0.id == missing.id }) {
                    updatedFolders[index] = PersistedProjectFolder(
                        id: missing.id,
                        displayName: replacement.displayName,
                        pathHint: replacement.pathHint,
                        bookmarkData: replacement.bookmarkData
                    )
                    repairedIDs.insert(missing.id)
                    chosenByPath.removeValue(forKey: replacement.pathHint)
                }
                continue
            }

            details.append("\(missing.displayName)：这次没找到能自动对应的文件夹，暂时还是离线状态。")
        }

        for folder in bookmarkResult.folders where !updatedFolders.contains(where: { $0.pathHint == folder.pathHint }) {
            details.append("\(folder.displayName)：这次选进来了，但当前没有对应的离线来源需要替换。")
        }

        currentProjectFolders = updatedFolders
        unavailableProjectFolderIDs.subtract(repairedIDs)
        for repairedID in repairedIDs {
            unavailableProjectFolderReasons.removeValue(forKey: repairedID)
        }
        refreshProjectFolderAvailability()
        persistCurrentProject()

        if repairedIDs.isEmpty {
            var feedbackDetails = details
            if let scanRecovery = projectSourceRepairScanRecoveryDetail() {
                feedbackDetails.insert(scanRecovery, at: 0)
            }

            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "这次还没有修复成功任何离线来源。",
                details: feedbackDetails.isEmpty ? ["请尽量选择原来的照片文件夹，而不是更上层或更下层目录。"] : feedbackDetails,
                action: .repairProjectSources
            )
            return
        }

        let repairedCount = repairedIDs.count
        let remainingCount = unavailableProjectFolderCount
        var feedbackDetails = details
        if let scanRecovery = projectSourceRepairScanRecoveryDetail() {
            feedbackDetails.insert(scanRecovery, at: 0)
        }

        if remainingCount == 0 {
            if lastScanFailureMessage != nil, activeScanCheckpoint != nil {
                actionFeedback = ActionFeedback(
                    tone: .warning,
                    title: "已恢复 \(repairedCount) 个来源，可以继续上次中断的扫描。",
                    details: feedbackDetails.isEmpty ? restoredProjectScanRecoveryDetails(canResumeScan: true) : feedbackDetails,
                    action: .resumeScan
                )
                return
            }

            if lastScanFailureMessage != nil {
                actionFeedback = ActionFeedback(
                    tone: .warning,
                    title: "已恢复 \(repairedCount) 个来源，可以重新开始上次中断的扫描。",
                    details: feedbackDetails.isEmpty ? restoredProjectScanRecoveryDetails(canResumeScan: false) : feedbackDetails,
                    action: .restartScan
                )
                return
            }
        }

        actionFeedback = ActionFeedback(
            tone: remainingCount == 0 ? .success : .warning,
            title: remainingCount == 0
                ? "已恢复 \(repairedCount) 个来源，当前项目来源都在线了。"
                : "已恢复 \(repairedCount) 个来源，还有 \(remainingCount) 个暂时不在线。",
            details: feedbackDetails,
            action: remainingCount == 0 ? .openRecommendedLanding : .repairProjectSources
        )
    }

    func presentExportSheet() {
        isExportSheetPresented = true
    }

    func dismissExportSheet() {
        isExportSheetPresented = false
    }

    func restoreLastProjectIfNeeded() {
        guard !hasAttemptedInitialRestore else { return }
        hasAttemptedInitialRestore = true

        do {
            guard let restored = try projectPersistence.loadLastProject() else { return }

            applyRestoredProject(restored, restoredTitle: "已恢复上次项目")
            actionFeedback = restoredProjectFeedback(
                for: restored,
                successPrefix: "上次项目已经恢复",
                warningPrefix: "上次项目已经恢复"
            )
        } catch {
            actionFeedback = ActionFeedback(
                tone: .error,
                title: "恢复上次项目失败了。",
                details: [error.localizedDescription]
            )
        }
    }

    func openRecentProject(_ project: RecentProjectRecord) {
        guard currentProjectID != project.id else { return }

        do {
            guard let restored = try projectPersistence.loadProject(id: project.id) else {
                refreshRecentProjects()
                actionFeedback = ActionFeedback(
                    tone: .warning,
                    title: "这个最近项目记录已经找不到了。",
                    details: ["本机里对应的项目文件可能已经被删掉了。"]
                )
                return
            }

            applyRestoredProject(restored, restoredTitle: "已打开最近项目")
            var feedback = restoredProjectFeedback(
                for: restored,
                successPrefix: "最近项目已经打开",
                warningPrefix: "项目已经打开"
            )
            if let backgroundScanDetail, restored.snapshot.projectID != activeScanProjectID {
                feedback.details.insert(backgroundScanDetail, at: 0)
            }
            actionFeedback = feedback
        } catch {
            actionFeedback = ActionFeedback(
                tone: .error,
                title: "打开最近项目失败了。",
                details: [error.localizedDescription]
            )
        }
    }

    func importFolders(_ urls: [URL], additionalWarnings: [String] = []) {
        guard !urls.isEmpty else { return }
        guard !hasRunningScan else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前已经有项目在扫描。",
                details: [backgroundScanDetail ?? "等这轮扫描结束后，再导入新的文件夹会更稳。"]
            )
            return
        }

        let bookmarkResult = projectPersistence.makeFolderReferences(from: urls)
        currentProjectID = UUID()
        currentProjectFolders = bookmarkResult.folders
        unavailableProjectFolderIDs = []
        unavailableProjectFolderReasons = [:]
        retainFolderAccess(for: urls)
        bundles = []
        selectedBundleID = nil
        previewBundleID = nil
        compareSelectionIDs = []
        arenaTargetGroupKey = nil
        arenaPreferredBundleID = nil
        arenaNavigationRequestID = nil
        isArenaActive = false
        arenaDisplayedBundleIDs = []
        arenaWinnerRequestID = nil
        arenaRequestedWinnerIndex = nil
        requestedTab = nil
        tabNavigationRequestID = nil
        pendingGroupMergeSourceID = nil
        isExportSheetPresented = false
        skippedFileCount = 0
        skippedFileTypeCounts = [:]
        visitedFileCount = 0
        importedFileCount = 0
        activeScanCheckpoint = nil
        currentScanningFolderName = nil
        projectMode = defaultProjectMode
        resetProjectScopedPreferences()
        projectSnapshotSavedAt = nil
        preparedTimelineProjectID = nil
        lastProjectPersistenceAt = nil
        lastTrashOperation = nil
        latestLoggedTrashOperation = nil
        lastTrashFailureSnapshot = nil
        lastExportFolderURL = nil
        lastExportRequest = nil
        lastExportResult = nil
        bundleCullingUndoStack = []
        lastScanFailureMessage = nil

        let combinedWarnings = additionalWarnings + bookmarkResult.warnings

        if !combinedWarnings.isEmpty {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "这次已经导入，但有些项目没有按预期处理。",
                details: combinedWarnings + modeWorkflowDetails(for: projectMode)
            )
        } else {
            actionFeedback = ActionFeedback(
                tone: .success,
                title: projectMode == .travel ? "已开始导入旅行项目。" : "已开始导入拍摄项目。",
                details: modeWorkflowDetails(for: projectMode)
            )
        }

        startScan(
            sourceFolders: makeScanSourceFolders(from: urls),
            statusMessage: "正在扫描照片",
            resumeState: nil
        )
    }

    func importDroppedFolders(_ urls: [URL], loadErrors: [String] = []) {
        guard !hasRunningScan else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前已经有项目在扫描，先等它跑完再拖入新的文件夹。",
                details: [backgroundScanDetail ?? "同一时间先只保留一个扫描任务，避免把机器拖得太慢。"]
            )
            return
        }

        var seenPaths = Set<String>()
        let uniqueURLs = urls.filter { url in
            seenPaths.insert(url.path).inserted
        }
        var folderURLs: [URL] = []
        var warnings = loadErrors

        for url in uniqueURLs {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])

            if values?.isDirectory == true {
                folderURLs.append(url)
            } else {
                warnings.append("\(url.lastPathComponent)：这不是文件夹，已经跳过。")
            }
        }

        guard !folderURLs.isEmpty else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "这次没有导入任何文件夹。",
                details: warnings.isEmpty ? ["请拖入文件夹、存储卡或移动硬盘。"] : warnings
            )
            return
        }

        importFolders(folderURLs, additionalWarnings: warnings)
    }

    func rescanCurrentProject() {
        guard !hasRunningScan else { return }
        guard !currentProjectFolders.isEmpty else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前没有可以继续扫描的项目。",
                details: ["先导入一次文件夹，App 才能记住它。"]
            )
            return
        }

        let resolution = projectPersistence.resolveFolders(currentProjectFolders)
        let urls = resolution.folders.map(\.url)
        currentProjectFolders = resolution.references
        applyUnavailableProjectFolders(resolution.unavailableFolders)

        guard !urls.isEmpty else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: unavailableSourceTitleWhenCannotResumeScan(),
                details: unavailableSourceDetailsWhenCannotResumeScan(baseWarnings: resolution.warnings)
            )
            return
        }

        retainFolderAccess(for: urls)

        if !resolution.warnings.isEmpty {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: unavailableSourceTitleWhenPartiallyScannable(),
                details: unavailableSourceDetailsWhenPartiallyScannable(baseWarnings: resolution.warnings)
            )
        }

        let resumeState = activeScanCheckpoint.map {
            ScanResumeState(
                existingFiles: bundles.flatMap(\.files),
                checkpoint: $0
            )
        }

        startScan(
            sourceFolders: resolution.folders.map { resolved in
                ScanSourceFolder(
                    id: resolved.reference.id,
                    displayName: resolved.reference.displayName,
                    url: resolved.url
                )
            },
            statusMessage: activeScanCheckpoint == nil ? "正在重新扫描当前项目" : "正在继续扫描当前项目",
            resumeState: resumeState
        )
    }

    func pauseScan() {
        guard isCurrentProjectScanning, let currentScanTask else { return }
        let pausedStage = activeScanStage
        pendingScanTermination = .pause
        currentScanTask.cancel()
        self.currentScanTask = nil
        clearActiveScanSummary()

        scanState = .paused(pausedStage == .analyzing ? "已暂停补充分析" : "已暂停扫描")
        currentScanningFolderName = nil
        persistCurrentProject()
        actionFeedback = ActionFeedback(
            tone: .warning,
            title: pausedStage == .analyzing ? "补充分析已经暂停。" : "本次扫描已经暂停。",
            details: [pausedStage == .analyzing
                ? "当前已经识别出来的内容会保留；如果之后还想补全提示和相似关系，重新扫描一次就行。"
                : "你可以随时继续扫描当前项目，会从上次停下的位置接着扫。"],
            action: pausedStage == .analyzing ? .restartScan : .resumeScan
        )
    }

    func cancelScan() {
        guard isCurrentProjectScanning, let currentScanTask else { return }
        let cancelledStage = activeScanStage
        pendingScanTermination = .cancel
        currentScanTask.cancel()
        self.currentScanTask = nil
        clearActiveScanSummary()

        activeScanCheckpoint = nil
        currentScanningFolderName = nil
        lastScanFailureMessage = nil
        scanState = bundles.isEmpty ? .idle : .completed(
            cancelledStage == .analyzing ? "已停止补充分析，当前结果还保留着" : "已取消扫描，当前结果还保留着"
        )
        persistCurrentProject()
        actionFeedback = ActionFeedback(
            tone: .warning,
            title: cancelledStage == .analyzing ? "已经停止补充分析。" : "本次扫描已经取消。",
            details: [cancelledStage == .analyzing
                ? "当前已经识别出来的内容会保留；如果之后想补全提示和相似关系，再重新扫描一次就行。"
                : "当前已经识别出来的内容会保留，但下次只能重新扫描，不能从断点继续。"]
        )
    }

    func selectBundle(_ id: PhotoBundle.ID?) {
        guard let id else {
            selectedBundleID = nil
            previewBundleID = nil
            return
        }

        guard bundles.contains(where: { $0.id == id }) else { return }
        selectedBundleID = id

        if previewBundleID != nil {
            previewBundleID = id
        }
    }

    func selectPreviousBundle() {
        guard let selectedBundleIndex else { return }
        selectBundle(bundles[max(selectedBundleIndex - 1, 0)].id)
    }

    func selectNextBundle() {
        guard let selectedBundleIndex else { return }
        selectBundle(bundles[min(selectedBundleIndex + 1, bundles.count - 1)].id)
    }

    func toggleInspectorVisibility() {
        if bundles.isEmpty {
            isInspectorVisible = false
            return
        }

        isInspectorVisible.toggle()
    }

    func setInspectorVisibility(_ isVisible: Bool) {
        isInspectorVisible = isVisible && !bundles.isEmpty
    }

    func keepSelectedBundle() {
        guard let selectedBundleID else { return }
        updateDecision(for: selectedBundleID, decision: .keep)
        moveSelectionForward(from: selectedBundleID)
    }

    func rejectSelectedBundle() {
        guard let selected = selectedBundle else { return }
        let selectedBundleID = selected.id
        updateDecision(for: selectedBundleID, decision: .reject)

        if bundle(for: selectedBundleID)?.decision == .reject {
            moveSelectionForward(from: selectedBundleID)
        }
    }

    func rateSelectedBundle(_ rating: Int) {
        guard let selectedBundleID else { return }
        updateRating(for: selectedBundleID, rating: rating)
    }

    func clearSelectedRating() {
        guard let selectedBundleID else { return }
        updateRating(for: selectedBundleID, rating: 0)
    }

    func setSelectedColorLabel(_ colorLabel: PhotoColorLabel) {
        guard let selectedBundleID else { return }
        updateColorLabel(for: selectedBundleID, colorLabel: colorLabel)
    }

    func clearSelectedColorLabel() {
        guard let selectedBundleID else { return }
        updateColorLabel(for: selectedBundleID, colorLabel: nil)
    }

    func toggleSelectedFavorite() {
        guard let selectedBundleID else { return }
        toggleFavorite(for: selectedBundleID)
    }

    func toggleSelectedProcessed() {
        guard let selectedBundleID else { return }
        toggleProcessed(for: selectedBundleID)
    }

    func toggleSelectedCompareSelection() {
        guard let selectedBundleID else { return }
        toggleCompareSelection(for: selectedBundleID)
    }

    func openArena(for bundleID: PhotoBundle.ID) {
        guard let bundle = bundle(for: bundleID) else { return }
        let group = relatedBundles(for: bundleID)
        guard group.count > 1 else { return }

        compareSelectionIDs.removeAll()
        arenaTargetGroupKey = bundle.groupKey
        arenaPreferredBundleID = bundleID
        arenaNavigationRequestID = UUID()
        selectBundle(bundleID)
    }

    func setArenaActive(_ isActive: Bool) {
        isArenaActive = isActive

        if !isActive {
            arenaDisplayedBundleIDs = []
        }
    }

    func updateArenaDisplayedPair(_ bundleIDs: [PhotoBundle.ID]) {
        arenaDisplayedBundleIDs = bundleIDs
    }

    func requestArenaDisplayedBundleChoice(at index: Int) {
        guard canChooseArenaDisplayedPair else { return }
        guard arenaDisplayedBundleIDs.indices.contains(index) else { return }
        arenaRequestedWinnerIndex = index
        arenaWinnerRequestID = UUID()
    }

    func consumeArenaDisplayedBundleChoice() -> Int? {
        let requestedIndex = arenaRequestedWinnerIndex
        arenaRequestedWinnerIndex = nil
        arenaWinnerRequestID = nil
        return requestedIndex
    }

    func navigateToTab(_ tab: AppTab) {
        requestedTab = tab
        tabNavigationRequestID = UUID()
    }

    func openRecommendedLandingTab() {
        navigateToTab(recommendedLandingTab)
    }

    func openRecommendedNextStep() {
        switch projectMode {
        case .travel:
            navigateToTab(.trash)
        case .photographer:
            navigateToTab(canOpenArenaMeaningfully ? .arena : .moments)
        }
    }

    func performFeedbackAction(_ action: ActionFeedbackAction) {
        dismissFeedback()

        switch action {
        case .openRecommendedLanding:
            openRecommendedLandingTab()
        case .openRecommendedNextStep:
            openRecommendedNextStep()
        case .repairProjectSources:
            repairUnavailableProjectFolders()
        case .resumeScan:
            rescanCurrentProject()
        case .restartScan:
            rescanCurrentProject()
        case .openExport:
            presentExportSheet()
        case .revealLatestExportFolder:
            guard let lastExportFolderURL else { return }
            revealExportFolder(lastExportFolderURL)
        case .revealTrashLog:
            revealTrashLogFile()
        }
    }

    func markIssueAsFalsePositive(for bundleID: PhotoBundle.ID, kind: CullingIssue.Kind) {
        guard let index = bundles.firstIndex(where: { $0.id == bundleID }) else { return }
        bundles[index].dismissedIssueKinds.insert(kind)
        persistCurrentProject()
    }

    func restoreDismissedIssue(for bundleID: PhotoBundle.ID, kind: CullingIssue.Kind) {
        guard let index = bundles.firstIndex(where: { $0.id == bundleID }) else { return }
        bundles[index].dismissedIssueKinds.remove(kind)
        persistCurrentProject()
    }

    func toggleCompareSelection(for bundleID: PhotoBundle.ID) {
        guard bundles.contains(where: { $0.id == bundleID }) else { return }

        if let index = compareSelectionIDs.firstIndex(of: bundleID) {
            compareSelectionIDs.remove(at: index)
            return
        }

        compareSelectionIDs.append(bundleID)

        if compareSelectionIDs.count > 2 {
            compareSelectionIDs.removeFirst(compareSelectionIDs.count - 2)
        }

        selectBundle(bundleID)
    }

    func clearCompareSelection() {
        compareSelectionIDs.removeAll()
    }

    func togglePendingGroupMergeSource(for bundleID: PhotoBundle.ID) {
        if pendingGroupMergeSourceID == bundleID {
            pendingGroupMergeSourceID = nil
        } else {
            guard bundles.contains(where: { $0.id == bundleID }) else { return }
            pendingGroupMergeSourceID = bundleID
            selectBundle(bundleID)
        }
    }

    func mergePendingGroup(into targetBundleID: PhotoBundle.ID) {
        guard let sourceBundleID = pendingGroupMergeSourceID else { return }
        guard sourceBundleID != targetBundleID else { return }
        guard
            let sourceBundle = bundle(for: sourceBundleID),
            let targetBundle = bundle(for: targetBundleID)
        else {
            pendingGroupMergeSourceID = nil
            return
        }

        let mergedGroupKey = targetBundle.groupKey
        let sourceGroupKey = sourceBundle.groupKey
        let targetGroupKey = targetBundle.groupKey

        for index in bundles.indices {
            if bundles[index].groupKey == sourceGroupKey || bundles[index].groupKey == targetGroupKey {
                bundles[index].groupKey = mergedGroupKey
            }
        }

        pendingGroupMergeSourceID = nil
        selectBundle(targetBundleID)
        persistCurrentProject()
    }

    func splitBundleFromGroup(_ bundleID: PhotoBundle.ID) {
        guard let index = bundles.firstIndex(where: { $0.id == bundleID }) else { return }
        bundles[index].groupKey = manualGroupKey(for: bundles[index])
        pendingGroupMergeSourceID = nil
        persistCurrentProject()
    }

    func ignoreRecognizedGroup(for bundleID: PhotoBundle.ID) {
        guard let targetBundle = bundle(for: bundleID) else { return }

        let memberIndices = bundles.indices.filter { bundles[$0].groupKey == targetBundle.groupKey }
        guard memberIndices.count > 1 else { return }

        for index in memberIndices {
            bundles[index].groupKey = manualGroupKey(for: bundles[index])
        }

        if let pendingGroupMergeSourceID, memberIndices.contains(where: { bundles[$0].id == pendingGroupMergeSourceID }) {
            self.pendingGroupMergeSourceID = nil
        }

        selectBundle(bundleID)
        persistCurrentProject()
        actionFeedback = ActionFeedback(
            tone: .success,
            title: "这组相似候选已经全部拆开。",
            details: ["如果只是其中两三张需要重新放回一组，可以再用“设为待合并照片”手动合回来。"]
        )
    }

    func restoreRecognizedGrouping(for bundleID: PhotoBundle.ID) {
        guard let index = bundles.firstIndex(where: { $0.id == bundleID }) else { return }
        bundles[index].groupKey = bundles[index].recognizedGroupKey
        if pendingGroupMergeSourceID == bundleID {
            pendingGroupMergeSourceID = nil
        }
        persistCurrentProject()
    }

    func openSelectedPreview() {
        guard let selectedBundleID else { return }
        previewBundleID = selectedBundleID
    }

    func openPreview(for id: PhotoBundle.ID) {
        guard bundles.contains(where: { $0.id == id }) else { return }
        selectBundle(id)
        previewBundleID = id
    }

    func dismissPreview() {
        previewBundleID = nil
    }

    func updateColorLabel(for id: PhotoBundle.ID, colorLabel: PhotoColorLabel?) {
        mutateBundleCullingState(for: id, actionTitle: "颜色标记") { bundle in
            bundle.colorLabel = colorLabel
        }
    }

    func toggleFavorite(for id: PhotoBundle.ID) {
        mutateBundleCullingState(for: id, actionTitle: "收藏标记") { bundle in
            bundle.isFavorite.toggle()
        }
    }

    func toggleProcessed(for id: PhotoBundle.ID) {
        mutateBundleCullingState(for: id, actionTitle: "已处理标记") { bundle in
            bundle.processedAt = bundle.isProcessed ? nil : Date()
        }
    }

    func runExport(_ request: ExportRequest) -> ExportRunOutcome {
        let matchedBundles = bundlesForExport(request)

        guard !matchedBundles.isEmpty else {
            return .failed(emptyExportMessage(for: request))
        }

        let panel = NSOpenPanel()
        panel.title = "选择导出位置"
        panel.message = "PhotoSift 会在你选择的位置新建一个导出文件夹。"
        panel.prompt = "导出到这里"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let destinationFolder = panel.url else {
            return .cancelled
        }

        do {
            let result = try exportService.export(
                request: request,
                bundles: matchedBundles.map(filteredBundle),
                projectFolders: currentProjectFolders,
                destinationFolder: destinationFolder
            )
            lastExportFolderURL = result.exportFolderURL
            lastExportRequest = request
            lastExportResult = result
            actionFeedback = exportFeedback(for: result, request: request)
            persistCurrentProject()
            return .succeeded(result)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func revealExportFolder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func revealProjectSnapshotFile() {
        guard let projectSnapshotFileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([projectSnapshotFileURL])
    }

    func revealTrashLogFile() {
        guard let logURL = trashLogFileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([logURL])
    }

    func updateDecision(for id: PhotoBundle.ID, decision: PhotoDecision) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else { return }
        guard !(bundles[index].isProtectedFromTrash && decision == .reject) else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "这张照片带保护，暂时不能加入删除篮。",
                details: ["先取消收藏、取消锁定，或者把五星降下来，再决定是否删除。"]
            )
            return
        }

        let previousState = BundleCullingState(bundle: bundles[index])
        guard previousState.decision != decision else { return }

        recordBundleCullingUndo(for: id, state: previousState, actionTitle: decision == .keep ? "保留操作" : "拒绝操作")
        bundles[index].decision = decision
        persistCurrentProject()
    }

    func updateRating(for id: PhotoBundle.ID, rating: Int) {
        mutateBundleCullingState(for: id, actionTitle: rating > 0 ? "星级" : "清除星级") { bundle in
            let normalizedRating = max(0, min(5, rating))
            bundle.rating = normalizedRating

            if normalizedRating >= 5 {
                bundle.isLocked = true
            }
        }
    }

    func toggleLock(for id: PhotoBundle.ID) {
        mutateBundleCullingState(for: id, actionTitle: "锁定状态") { bundle in
            bundle.isLocked.toggle()
        }
    }

    func updateProjectMode(_ mode: ProjectMode) {
        projectMode = mode
        persistCurrentProject()
    }

    func updateDefaultProjectMode(_ mode: ProjectMode) {
        defaultProjectMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: PreferenceKey.defaultProjectMode)

        if currentProjectFolders.isEmpty, bundles.isEmpty {
            projectMode = mode
        }
    }

    func updateScanPerformanceMode(_ mode: ScanPerformanceMode) {
        scanPerformanceMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: PreferenceKey.scanPerformanceMode)
    }

    func updateThumbnailCacheLocation(_ location: ThumbnailCacheLocation) {
        thumbnailCacheLocation = location
        UserDefaults.standard.set(location.rawValue, forKey: PreferenceKey.thumbnailCacheLocation)
    }

    func shortcutKey(for action: ShortcutAction) -> String {
        shortcutBindings[action] ?? action.defaultKey
    }

    func shortcutKeyLabel(for action: ShortcutAction) -> String {
        shortcutKey(for: action).uppercased()
    }

    func shortcutKeyEquivalent(for action: ShortcutAction) -> KeyEquivalent {
        KeyEquivalent(Character(shortcutKey(for: action)))
    }

    func updateShortcutKey(_ key: String, for action: ShortcutAction) {
        guard let normalizedKey = Self.normalizeShortcutKey(key) else { return }

        let currentKey = shortcutKey(for: action)
        guard normalizedKey != currentKey else { return }

        if let swappedAction = shortcutBindings.first(where: { $0.key != action && $0.value == normalizedKey })?.key {
            shortcutBindings[swappedAction] = currentKey
        }

        shortcutBindings[action] = normalizedKey
        persistShortcutBindings()
    }

    func resetShortcutBindings() {
        shortcutBindings = Self.defaultShortcutBindings()
        persistShortcutBindings()
    }

    func clearThumbnailCache() {
        do {
            try ThumbnailCacheStorage.clearCache(at: thumbnailCacheLocation)
            actionFeedback = ActionFeedback(
                tone: .success,
                title: "缩略图缓存已经清空。",
                details: ["下次打开照片时会重新生成缩略图。"]
            )
        } catch {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "缩略图缓存没清干净。",
                details: [error.localizedDescription]
            )
        }
    }

    func updateRawDeletionPolicy(_ policy: RawDeletionPolicy) {
        rawDeletionPolicy = policy
        persistCurrentProject()
    }

    func updateSavesTrashLog(_ isEnabled: Bool) {
        savesTrashLog = isEnabled
        persistCurrentProject()
    }

    func setIssueKind(_ kind: CullingIssue.Kind, isEnabled: Bool) {
        if isEnabled {
            enabledIssueKinds.insert(kind)
        } else {
            enabledIssueKinds.remove(kind)
        }

        persistCurrentProject()
    }

    func closeCurrentProject() {
        guard canCloseCurrentProject else { return }

        resetActiveProjectState()

        do {
            try projectPersistence.clearActiveSnapshot()
            refreshRecentProjects()
            actionFeedback = ActionFeedback(
                tone: .success,
                title: "当前项目已经关闭。",
                details: ["项目记录还保留在“最近项目”里，之后可以随时再打开。"]
            )
        } catch {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "界面已经关闭当前项目，但自动恢复记录没清干净。",
                details: [error.localizedDescription]
            )
        }
    }

    func clearLibrary() {
        let projectIDToClear = currentProjectID

        resetActiveProjectState()

        do {
            try projectPersistence.clear(projectID: projectIDToClear)
            refreshRecentProjects()
        } catch {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "界面已经清空，但本地项目记录没删干净。",
                details: [error.localizedDescription]
            )
        }
    }

    func moveRejectedToTrash() {
        let plan = trashPlan

        guard !rejectedBundles.isEmpty else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "删除篮还是空的。",
                details: ["先把不要的照片标记成拒绝，再回来核对。"]
            )
            return
        }

        guard plan.hasDeletableFiles else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前策略下，这批拒绝项暂时不会删任何文件。",
                details: ["比如 RAW 默认保护时，纯 RAW 组只会保留，不会直接进废纸篓。"]
            )
            return
        }

        let result = trashService.execute(
            plan: plan,
            policy: rawDeletionPolicy,
            savesLog: savesTrashLog,
            projectID: currentProjectID
        )

        if let operation = result.operation {
            applyTrashOperation(operation)
            lastTrashOperation = operation
            if savesTrashLog, result.logSaveError == nil {
                latestLoggedTrashOperation = operation
            }
            persistCurrentProject()
        }

        let movedCount = result.operation?.items.count ?? 0
        var details = result.failures.prefix(4).map { failure in
            "\(failure.fileURL.path) · \(failure.reason)"
        }

        if let logSaveError = result.logSaveError {
            details.append("日志文件保存失败：\(logSaveError)")
        }

        lastTrashFailureSnapshot = trashFailureSnapshot(
            title: movedCount > 0 ? "这次还有文件没移成功" : "这次没有成功移入文件",
            summary: movedCount > 0
                ? "已经移入 \(movedCount) 个文件，另外 \(result.failures.count) 个没有处理成功。"
                : "这次没有成功移入任何文件。你可以先看失败原因，再决定是否重试。",
            failures: result.failures,
            notes: result.logSaveError.map { ["日志文件没写成功：\($0)"] } ?? []
        )

        if movedCount > 0 && result.failures.isEmpty && result.logSaveError == nil {
            lastTrashFailureSnapshot = nil
            actionFeedback = ActionFeedback(
                tone: .success,
                title: "已把 \(movedCount) 个文件移入废纸篓。",
                details: [savesTrashLog ? "日志文件也已经记下来了。" : "当前没有写入外部删除日志，但最近一次清理已经跟项目一起记住了。"],
                action: recommendedPostTrashAction
            )
        } else if movedCount > 0 {
            if !savesTrashLog && result.logSaveError == nil {
                details.append("当前没有写入外部删除日志，但最近一次清理已经跟项目一起记住了。")
            }
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "已移入废纸篓 \(movedCount) 个文件，还有 \(result.failures.count) 个没处理成功。",
                details: details
            )
        } else {
            actionFeedback = ActionFeedback(
                tone: .error,
                title: "这次没有成功移入任何文件。",
                details: details.isEmpty ? ["请检查文件权限，或者确认原文件还在原位置。"] : details
            )
        }

        if movedCount > 0 || !result.failures.isEmpty || result.logSaveError != nil {
            persistCurrentProject()
        }
    }

    func undoLastTrashOperation() {
        guard let lastTrashOperation else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前没有可以撤销的删除操作。",
                details: []
            )
            return
        }

        let result = trashService.undo(operation: lastTrashOperation)
        let failedPaths = Set(result.failures.map { $0.fileURL.path })

        if result.restoredCount > 0 {
            restoreBundles(from: lastTrashOperation, failedPaths: failedPaths)
            persistCurrentProject()
        }

        lastTrashFailureSnapshot = trashFailureSnapshot(
            title: result.restoredCount > 0 ? "这次还有文件没恢复成功" : "这次没有恢复成功",
            summary: result.restoredCount > 0
                ? "已经恢复 \(result.restoredCount) 个文件，另外 \(result.failures.count) 个还没恢复成功。"
                : "这次没有恢复成功。可以先看这些文件当前卡在什么位置。",
            failures: result.failures,
            notes: []
        )

        if result.failures.isEmpty {
            self.lastTrashOperation = nil
            lastTrashFailureSnapshot = nil
            actionFeedback = ActionFeedback(
                tone: .success,
                title: "已恢复 \(result.restoredCount) 个文件。",
                details: ["照片会重新回到原来的位置。"],
                action: .openRecommendedLanding
            )
        } else if result.restoredCount > 0 {
            self.lastTrashOperation = remainingUndoOperation(from: lastTrashOperation, failedPaths: failedPaths)
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "已恢复 \(result.restoredCount) 个文件，还有 \(result.failures.count) 个没恢复成功。",
                details: result.failures.prefix(4).map { "\($0.fileURL.path) · \($0.reason)" }
            )
        } else {
            actionFeedback = ActionFeedback(
                tone: .error,
                title: "这次没有恢复成功。",
                details: result.failures.prefix(4).map { "\($0.fileURL.path) · \($0.reason)" }
            )
        }

        if result.restoredCount > 0 || !result.failures.isEmpty {
            persistCurrentProject()
        }
    }

    func undoMostRecentAction() {
        switch latestUndoKind {
        case .bundleEdit:
            undoLastBundleCullingAction()
        case .trash:
            undoLastTrashOperation()
        case nil:
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前没有可以撤销的操作。",
                details: []
            )
        }
    }

    func dismissFeedback() {
        actionFeedback = nil
    }

    static var preview: PhotoLibraryStore {
        let store = PhotoLibraryStore(bundles: PhotoBundle.sampleData)
        store.currentProjectFolders = [
            PersistedProjectFolder(
                displayName: "Tokyo Trip",
                pathHint: "/Sample/Tokyo Trip",
                bookmarkData: Data()
            )
        ]
        return store
    }

    private static func loadShortcutBindings() -> [ShortcutAction: String] {
        let storedBindings = UserDefaults.standard.dictionary(forKey: PreferenceKey.shortcutBindings) as? [String: String] ?? [:]
        return resolvedShortcutBindings(from: storedBindings)
    }

    private static func defaultShortcutBindings() -> [ShortcutAction: String] {
        Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.defaultKey) })
    }

    private static func resolvedShortcutBindings(from storedBindings: [String: String]) -> [ShortcutAction: String] {
        var resolvedBindings: [ShortcutAction: String] = [:]
        var usedKeys = Set<String>()

        for action in ShortcutAction.allCases {
            if
                let rawStoredKey = storedBindings[action.rawValue],
                let storedKey = normalizeShortcutKey(rawStoredKey),
                !usedKeys.contains(storedKey)
            {
                resolvedBindings[action] = storedKey
                usedKeys.insert(storedKey)
                continue
            }

            let defaultKey = action.defaultKey
            if !usedKeys.contains(defaultKey) {
                resolvedBindings[action] = defaultKey
                usedKeys.insert(defaultKey)
                continue
            }

            if let fallbackKey = ShortcutAction.supportedKeys.first(where: { !usedKeys.contains($0) }) {
                resolvedBindings[action] = fallbackKey
                usedKeys.insert(fallbackKey)
            }
        }

        return resolvedBindings
    }

    private static func normalizeShortcutKey(_ key: String) -> String? {
        let normalized = key
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard normalized.count == 1, ShortcutAction.supportedKeys.contains(normalized) else {
            return nil
        }

        return normalized
    }

    private func persistShortcutBindings() {
        let rawBindings = Dictionary(uniqueKeysWithValues: shortcutBindings.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(rawBindings, forKey: PreferenceKey.shortcutBindings)
    }

    private func startScan(
        sourceFolders: [ScanSourceFolder],
        statusMessage: String,
        resumeState: ScanResumeState?
    ) {
        currentScanTask?.cancel()
        activeScanSessionID = nil
        pendingScanTermination = nil
        let scanProjectID = currentProjectID ?? UUID()
        currentProjectID = scanProjectID
        let scanProjectFolders = currentProjectFolders
        let scanProjectTitle = scanProjectFolders.first?.displayName ?? "当前项目"
        let snapshotContext = currentSnapshotContext(
            for: scanProjectID,
            folders: scanProjectFolders,
            title: scanProjectTitle
        )
        var runtimeBundles = bundles
        var runtimeSkippedFileCount = resumeState?.checkpoint.skippedFileCount ?? 0
        var runtimeSkippedFileTypeCounts = resumeState?.checkpoint.skippedFileTypeCounts ?? [:]
        var runtimeVisitedFileCount = resumeState?.checkpoint.visitedFileCount ?? 0
        var runtimeImportedFileCount = resumeState?.existingFiles.count ?? 0
        var runtimeCheckpoint: ScanCheckpoint? = ScanCheckpoint(
            folderStates: sourceFolders.map { folder in
                resumeState?.checkpoint.folderStates.first(where: { $0.folderID == folder.id })
                    ?? ScanFolderState(folderID: folder.id, lastVisitedPath: nil, isFinished: false)
            },
            visitedFileCount: runtimeVisitedFileCount,
            skippedFileCount: runtimeSkippedFileCount,
            importedFileCount: runtimeImportedFileCount,
            skippedFileTypeCounts: runtimeSkippedFileTypeCounts
        )
        var runtimeCurrentFolderName = sourceFolders.first?.displayName

        scanState = .scanning(statusMessage)
        currentScanningFolderName = runtimeCurrentFolderName
        activeScanCheckpoint = runtimeCheckpoint
        lastScanFailureMessage = nil
        activeScanProjectID = scanProjectID
        activeScanProjectTitle = scanProjectTitle
        activeScanStage = .discovering
        activeScanCurrentFolderName = runtimeCurrentFolderName
        activeScanAnalyzedDisplayCount = runtimeBundles.filter { $0.preferredDisplayFile?.visualHash != nil }.count
        activeScanTotalDisplayCount = runtimeBundles.filter { $0.preferredDisplayFile != nil }.count
        saveProjectSnapshot(
            makePersistedSnapshot(
                from: snapshotContext,
                bundles: runtimeBundles,
                skippedFileCount: runtimeSkippedFileCount,
                skippedFileTypeCounts: runtimeSkippedFileTypeCounts,
                visitedFileCount: runtimeVisitedFileCount,
                scanCheckpoint: runtimeCheckpoint,
                lastScanFailureMessage: nil,
                savedAt: Date()
            )
        )

        let sessionID = UUID()
        activeScanSessionID = sessionID

        currentScanTask = Task { [scanner] in
            defer {
                if activeScanSessionID == sessionID {
                    activeScanSessionID = nil
                    pendingScanTermination = nil
                }
                currentScanTask = nil
            }

            do {
                for try await event in scanner.scanStream(
                    folders: sourceFolders,
                    resumeState: resumeState,
                    performanceMode: scanPerformanceMode
                ) {
                    guard activeScanSessionID == sessionID else { return }

                    switch event {
                    case let .progress(progress):
                        let mergeBase = currentProjectID == scanProjectID ? bundles : runtimeBundles
                        runtimeBundles = mergeScannedBundles(progress.bundles, into: mergeBase)
                        runtimeSkippedFileCount = progress.skippedFileCount
                        runtimeSkippedFileTypeCounts = progress.skippedFileTypeCounts
                        runtimeVisitedFileCount = progress.visitedFileCount
                        runtimeImportedFileCount = progress.importedFileCount
                        runtimeCheckpoint = progress.stage == .discovering ? progress.checkpoint : nil
                        runtimeCurrentFolderName = progress.stage == .discovering ? progress.currentFolderName : nil

                        activeScanStage = progress.stage
                        activeScanCurrentFolderName = runtimeCurrentFolderName
                        activeScanAnalyzedDisplayCount = progress.analyzedDisplayCount
                        activeScanTotalDisplayCount = progress.totalDisplayCount

                        if currentProjectID == scanProjectID {
                            bundles = runtimeBundles
                            ensureValidSelection()
                            skippedFileCount = runtimeSkippedFileCount
                            skippedFileTypeCounts = runtimeSkippedFileTypeCounts
                            visitedFileCount = runtimeVisitedFileCount
                            importedFileCount = runtimeImportedFileCount
                            activeScanCheckpoint = runtimeCheckpoint
                            currentScanningFolderName = runtimeCurrentFolderName
                            lastScanFailureMessage = nil
                            scanState = .scanning(scanProgressMessage(for: progress))
                        }

                        saveProjectSnapshot(
                            makePersistedSnapshot(
                                from: snapshotContext,
                                bundles: runtimeBundles,
                                skippedFileCount: runtimeSkippedFileCount,
                                skippedFileTypeCounts: runtimeSkippedFileTypeCounts,
                                visitedFileCount: runtimeVisitedFileCount,
                                scanCheckpoint: runtimeCheckpoint,
                                lastScanFailureMessage: nil,
                                savedAt: Date()
                            ),
                            minimumInterval: scanPerformanceMode.projectPersistenceMinimumInterval,
                            shouldRefreshRecentProjects: false
                        )

                    case let .finished(result):
                        let mergeBase = currentProjectID == scanProjectID ? bundles : runtimeBundles
                        runtimeBundles = mergeScannedBundles(result.bundles, into: mergeBase)
                        runtimeSkippedFileCount = result.skippedFileCount
                        runtimeSkippedFileTypeCounts = result.skippedFileTypeCounts
                        runtimeVisitedFileCount = result.visitedFileCount
                        runtimeImportedFileCount = result.importedFileCount
                        runtimeCheckpoint = nil
                        runtimeCurrentFolderName = nil

                        if currentProjectID == scanProjectID {
                            bundles = runtimeBundles
                            ensureValidSelection()
                            skippedFileCount = runtimeSkippedFileCount
                            skippedFileTypeCounts = runtimeSkippedFileTypeCounts
                            visitedFileCount = runtimeVisitedFileCount
                            importedFileCount = runtimeImportedFileCount
                            activeScanCheckpoint = nil
                            currentScanningFolderName = nil
                            pendingScanTermination = nil
                            lastScanFailureMessage = nil
                            scanState = .completed(scanCompletionMessage(for: result))
                        }

                        saveProjectSnapshot(
                            makePersistedSnapshot(
                                from: snapshotContext,
                                bundles: runtimeBundles,
                                skippedFileCount: runtimeSkippedFileCount,
                                skippedFileTypeCounts: runtimeSkippedFileTypeCounts,
                                visitedFileCount: runtimeVisitedFileCount,
                                scanCheckpoint: nil,
                                lastScanFailureMessage: nil,
                                savedAt: Date()
                            )
                        )
                        activeScanProjectID = nil
                        activeScanProjectTitle = nil
                        activeScanStage = nil
                        activeScanCurrentFolderName = nil
                        activeScanAnalyzedDisplayCount = 0
                        activeScanTotalDisplayCount = 0

                        if currentProjectID == scanProjectID {
                            actionFeedback = scanCompletionFeedback(for: result)
                        }
                    }
                }
            } catch is CancellationError {
                guard activeScanSessionID == sessionID else { return }
                return
            } catch {
                guard activeScanSessionID == sessionID else { return }

                pendingScanTermination = nil
                activeScanProjectID = nil
                activeScanProjectTitle = nil
                activeScanStage = nil
                activeScanCurrentFolderName = nil
                activeScanAnalyzedDisplayCount = 0
                activeScanTotalDisplayCount = 0

                if currentProjectID == scanProjectID {
                    lastScanFailureMessage = error.localizedDescription
                    currentScanningFolderName = nil
                    scanState = .failed("扫描失败")
                }

                saveProjectSnapshot(
                    makePersistedSnapshot(
                        from: snapshotContext,
                        bundles: runtimeBundles,
                        skippedFileCount: runtimeSkippedFileCount,
                        skippedFileTypeCounts: runtimeSkippedFileTypeCounts,
                        visitedFileCount: runtimeVisitedFileCount,
                        scanCheckpoint: runtimeCheckpoint,
                        lastScanFailureMessage: error.localizedDescription,
                        savedAt: Date()
                    )
                )

                if currentProjectID == scanProjectID {
                    actionFeedback = ActionFeedback(
                        tone: .warning,
                        title: "扫描中途停下了。",
                        details: [
                            error.localizedDescription,
                            runtimeCheckpoint == nil
                                ? "可以重新扫描当前项目。"
                                : "当前进度已经保留，可以稍后继续扫描当前项目。"
                        ],
                        action: runtimeCheckpoint == nil ? .restartScan : .resumeScan
                    )
                }
            }
        }
    }

    private func retainFolderAccess(for urls: [URL]) {
        releaseFolderAccess()

        activeSecurityScopedFolders = urls.filter { url in
            url.startAccessingSecurityScopedResource()
        }
    }

    private func refreshProjectFolderAvailability() {
        let resolution = projectPersistence.resolveFolders(currentProjectFolders)
        currentProjectFolders = resolution.references
        applyUnavailableProjectFolders(resolution.unavailableFolders)
        retainFolderAccess(for: resolution.folders.map(\.url))
    }

    private func releaseFolderAccess() {
        activeSecurityScopedFolders.forEach { url in
            url.stopAccessingSecurityScopedResource()
        }
        activeSecurityScopedFolders = []
    }

    private func resetActiveProjectState() {
        if isCurrentProjectScanning {
            currentScanTask?.cancel()
            currentScanTask = nil
            activeScanSessionID = nil
            pendingScanTermination = nil
            activeScanProjectID = nil
            activeScanProjectTitle = nil
            activeScanStage = nil
            activeScanCurrentFolderName = nil
            activeScanAnalyzedDisplayCount = 0
            activeScanTotalDisplayCount = 0
        }

        currentProjectID = nil
        bundles = []
        currentProjectFolders = []
        unavailableProjectFolderIDs = []
        unavailableProjectFolderReasons = [:]
        selectedBundleID = nil
        previewBundleID = nil
        compareSelectionIDs = []
        arenaTargetGroupKey = nil
        arenaPreferredBundleID = nil
        arenaNavigationRequestID = nil
        isArenaActive = false
        arenaDisplayedBundleIDs = []
        arenaWinnerRequestID = nil
        arenaRequestedWinnerIndex = nil
        requestedTab = nil
        tabNavigationRequestID = nil
        pendingGroupMergeSourceID = nil
        isExportSheetPresented = false
        scanState = .idle
        skippedFileCount = 0
        skippedFileTypeCounts = [:]
        visitedFileCount = 0
        importedFileCount = 0
        activeScanCheckpoint = nil
        currentScanningFolderName = nil
        projectMode = defaultProjectMode
        resetProjectScopedPreferences()
        projectSnapshotSavedAt = nil
        actionFeedback = nil
        bundleCullingUndoStack = []
        lastTrashOperation = nil
        lastTrashFailureSnapshot = nil
        lastExportFolderURL = nil
        lastExportRequest = nil
        lastExportResult = nil
        lastProjectPersistenceError = nil
        lastScanFailureMessage = nil
        releaseFolderAccess()
        latestLoggedTrashOperation = nil
        preparedTimelineProjectID = nil
        lastProjectPersistenceAt = nil
    }

    private func refreshRecentProjects() {
        recentProjects = (try? projectPersistence.listRecentProjectStatuses()) ?? []
    }

    private func applyRestoredProject(_ restored: RestoredProjectSnapshot, restoredTitle: String) {
        currentProjectID = restored.snapshot.projectID
        currentProjectFolders = restored.snapshot.folders
        applyUnavailableProjectFolders(restored.unavailableFolders)
        retainFolderAccess(for: restored.resolvedFolders.map(\.url))

        bundles = restored.snapshot.bundles
        skippedFileCount = restored.snapshot.skippedFileCount
        skippedFileTypeCounts = restored.snapshot.skippedFileTypeCounts
        visitedFileCount = restored.snapshot.visitedFileCount
        importedFileCount = bundles.reduce(0) { $0 + $1.files.count }
        activeScanCheckpoint = restored.snapshot.scanCheckpoint
        currentScanningFolderName = nil
        previewBundleID = nil
        compareSelectionIDs = []
        arenaTargetGroupKey = nil
        arenaPreferredBundleID = nil
        arenaNavigationRequestID = nil
        isArenaActive = false
        arenaDisplayedBundleIDs = []
        arenaWinnerRequestID = nil
        arenaRequestedWinnerIndex = nil
        requestedTab = nil
        tabNavigationRequestID = nil
        pendingGroupMergeSourceID = nil
        isExportSheetPresented = false
        projectMode = restored.snapshot.projectMode
        projectSnapshotSavedAt = restored.snapshot.savedAt
        preparedTimelineProjectID = nil
        lastProjectPersistenceAt = restored.snapshot.savedAt
        rawDeletionPolicy = restored.snapshot.rawDeletionPolicy
        savesTrashLog = restored.snapshot.savesTrashLog
        enabledIssueKinds = Set(restored.snapshot.enabledIssueKinds)
        lastExportRequest = restored.snapshot.lastExportRequest
        lastExportResult = restored.snapshot.lastExportResult
        lastExportFolderURL = restored.snapshot.lastExportResult?.exportFolderURL
        latestLoggedTrashOperation = trashService.latestLoggedOperation(for: restored.snapshot.projectID)
        lastTrashFailureSnapshot = restored.snapshot.lastTrashFailureSnapshot
        lastTrashOperation = restored.snapshot.lastTrashOperation
        let isRestoringActiveScanProject = restored.snapshot.projectID == activeScanProjectID && activeScanStage != nil

        if isRestoringActiveScanProject {
            currentScanningFolderName = activeScanStage == .discovering ? activeScanCurrentFolderName : nil
            lastScanFailureMessage = nil
            scanState = .scanning(activeScanStatusMessage())
        } else {
            currentScanningFolderName = nil
            lastScanFailureMessage = restored.snapshot.lastScanFailureMessage
        }

        if isRestoringActiveScanProject {
            // 扫描任务还在跑，优先展示实时状态。
        } else if lastScanFailureMessage != nil {
            scanState = activeScanCheckpoint == nil
                ? .failed("上次扫描中断")
                : .failed("上次扫描中断，可继续扫描")
        } else {
            scanState = activeScanCheckpoint == nil ? .completed(restoredTitle) : .paused("\(restoredTitle)，可继续扫描")
        }
        ensureValidSelection()
        bundleCullingUndoStack = []
        lastProjectPersistenceError = nil
        actionFeedback = nil

        persistCurrentProject()
    }

    private func clearActiveScanSummary() {
        activeScanProjectID = nil
        activeScanProjectTitle = nil
        activeScanStage = nil
        activeScanCurrentFolderName = nil
        activeScanAnalyzedDisplayCount = 0
        activeScanTotalDisplayCount = 0
    }

    private func applyUnavailableProjectFolders(_ folders: [UnavailableProjectFolder]) {
        unavailableProjectFolderIDs = Set(folders.map(\.id))
        unavailableProjectFolderReasons = Dictionary(
            uniqueKeysWithValues: folders.map { ($0.id, $0.reason) }
        )
    }

    private func restoredProjectSourceWarningTitle(prefix: String) -> String {
        switch (unavailableOfflineFolderCount > 0, unavailablePermissionFolderCount > 0) {
        case (true, true):
            return "\(prefix)，但有些来源没连上，还有些需要重新授权。"
        case (true, false):
            return "\(prefix)，但有些来源对应的设备还没连上。"
        case (false, true):
            return "\(prefix)，但有一部分来源需要重新授权。"
        case (false, false):
            return "\(prefix)，但还有来源需要处理。"
        }
    }

    private func restoredProjectFeedback(
        for restored: RestoredProjectSnapshot,
        successPrefix: String,
        warningPrefix: String
    ) -> ActionFeedback {
        let canResumeScan = restored.snapshot.scanCheckpoint != nil
        let hadScanFailure = restored.snapshot.lastScanFailureMessage != nil

        if !restored.warnings.isEmpty {
            return ActionFeedback(
                tone: .warning,
                title: restoredProjectSourceWarningTitle(prefix: warningPrefix),
                details: restoredProjectSourceWarningDetails(
                    from: restored.warnings,
                    mode: restored.snapshot.projectMode,
                    hadScanFailure: hadScanFailure,
                    canResumeScan: canResumeScan
                ),
                action: .repairProjectSources
            )
        }

        if hadScanFailure {
            return ActionFeedback(
                tone: .warning,
                title: canResumeScan
                    ? "\(successPrefix)，可以继续上次中断的扫描。"
                    : "\(successPrefix)，需要重新开始上次中断的扫描。",
                details: restoredProjectScanRecoveryDetails(canResumeScan: canResumeScan)
                    + modeWorkflowDetails(for: restored.snapshot.projectMode),
                action: canResumeScan ? .resumeScan : .restartScan
            )
        }

        return ActionFeedback(
            tone: .success,
            title: "\(successPrefix)。",
            details: modeWorkflowDetails(for: restored.snapshot.projectMode),
            action: .openRecommendedLanding
        )
    }

    private func restoredProjectSourceWarningDetails(
        from warnings: [String],
        mode: ProjectMode,
        hadScanFailure: Bool,
        canResumeScan: Bool
    ) -> [String] {
        var details = [projectSourceAvailabilitySummary]
        if hadScanFailure {
            details.append(contentsOf: restoredProjectScanRecoveryDetails(canResumeScan: canResumeScan))
        }
        details.append(contentsOf: warnings)
        details.append(contentsOf: modeWorkflowDetails(for: mode))
        return details
    }

    private func restoredProjectScanRecoveryDetails(canResumeScan: Bool) -> [String] {
        if canResumeScan {
            return ["上次扫描中途停下了，当前项目恢复后可以从断点继续。"]
        }

        return ["上次扫描中途停下了，但没有保留断点；来源都在线后需要重新扫描当前项目。"]
    }

    private func projectSourceRepairScanRecoveryDetail() -> String? {
        guard lastScanFailureMessage != nil else { return nil }
        return activeScanCheckpoint == nil
            ? "这个项目上次扫描中断过。来源都恢复后，需要重新扫描当前项目。"
            : "这个项目上次扫描中断过。把来源都接回后，就可以从断点继续。"
    }

    private func unavailableSourceTitleWhenCannotResumeScan() -> String {
        switch (unavailableOfflineFolderCount > 0, unavailablePermissionFolderCount > 0) {
        case (true, true):
            return "当前项目来源暂时还没法继续扫描。"
        case (true, false):
            return "当前项目来源对应的设备还没连上。"
        case (false, true):
            return "当前项目来源需要重新授权后才能继续扫描。"
        case (false, false):
            return "当前项目来源暂时不可用。"
        }
    }

    private func unavailableSourceDetailsWhenCannotResumeScan(baseWarnings: [String]) -> [String] {
        var details = [projectSourceAvailabilitySummary]
        details.append(contentsOf: baseWarnings)
        return details
    }

    private func unavailableSourceTitleWhenPartiallyScannable() -> String {
        switch (unavailableOfflineFolderCount > 0, unavailablePermissionFolderCount > 0) {
        case (true, true):
            return "有一部分来源已经继续扫描，另外一些还需要你处理。"
        case (true, false):
            return "有一部分来源已经继续扫描，另外一些设备还没连上。"
        case (false, true):
            return "有一部分来源已经继续扫描，另外一些还要重新授权。"
        case (false, false):
            return "有一部分来源暂时没法继续扫描。"
        }
    }

    private func unavailableSourceDetailsWhenPartiallyScannable(baseWarnings: [String]) -> [String] {
        var details = [projectSourceAvailabilitySummary]
        details.append(contentsOf: baseWarnings)
        return details
    }

    private func persistCurrentProject(
        minimumInterval: TimeInterval? = nil,
        shouldRefreshRecentProjects: Bool = true
    ) {
        guard !currentProjectFolders.isEmpty else { return }

        let projectID = currentProjectID ?? UUID()
        currentProjectID = projectID

        let context = currentSnapshotContext(
            for: projectID,
            folders: currentProjectFolders,
            title: currentProjectSummary
        )
        let snapshot = makePersistedSnapshot(
            from: context,
            bundles: bundles,
            skippedFileCount: skippedFileCount,
            skippedFileTypeCounts: skippedFileTypeCounts,
            visitedFileCount: visitedFileCount,
            scanCheckpoint: activeScanCheckpoint,
            lastScanFailureMessage: lastScanFailureMessage,
            savedAt: Date()
        )
        saveProjectSnapshot(
            snapshot,
            minimumInterval: minimumInterval,
            shouldRefreshRecentProjects: shouldRefreshRecentProjects
        )
    }

    private func currentSnapshotContext(
        for projectID: UUID,
        folders: [PersistedProjectFolder],
        title: String
    ) -> RunningProjectSnapshotContext {
        RunningProjectSnapshotContext(
            projectID: projectID,
            folders: folders,
            projectMode: projectMode,
            rawDeletionPolicy: rawDeletionPolicy,
            savesTrashLog: savesTrashLog,
            enabledIssueKinds: Array(enabledIssueKinds).sorted { $0.rawValue < $1.rawValue },
            lastTrashFailureSnapshot: lastTrashFailureSnapshot,
            lastTrashOperation: lastTrashOperation,
            lastExportRequest: lastExportRequest,
            lastExportResult: lastExportResult,
            projectTitle: title
        )
    }

    private func latestSnapshotContext(for fallback: RunningProjectSnapshotContext) -> RunningProjectSnapshotContext {
        guard currentProjectID == fallback.projectID else { return fallback }

        return currentSnapshotContext(
            for: fallback.projectID,
            folders: currentProjectFolders,
            title: currentProjectSummary
        )
    }

    private func makePersistedSnapshot(
        from context: RunningProjectSnapshotContext,
        bundles: [PhotoBundle],
        skippedFileCount: Int,
        skippedFileTypeCounts: [String: Int],
        visitedFileCount: Int,
        scanCheckpoint: ScanCheckpoint?,
        lastScanFailureMessage: String?,
        savedAt: Date
    ) -> PersistedProjectSnapshot {
        let latestContext = latestSnapshotContext(for: context)

        return PersistedProjectSnapshot(
            projectID: latestContext.projectID,
            folders: latestContext.folders,
            bundles: bundles,
            skippedFileCount: skippedFileCount,
            skippedFileTypeCounts: skippedFileTypeCounts,
            visitedFileCount: visitedFileCount,
            projectMode: latestContext.projectMode,
            rawDeletionPolicy: latestContext.rawDeletionPolicy,
            savesTrashLog: latestContext.savesTrashLog,
            enabledIssueKinds: latestContext.enabledIssueKinds,
            scanCheckpoint: scanCheckpoint,
            lastScanFailureMessage: lastScanFailureMessage,
            lastTrashFailureSnapshot: latestContext.lastTrashFailureSnapshot,
            lastTrashOperation: latestContext.lastTrashOperation,
            lastExportRequest: latestContext.lastExportRequest,
            lastExportResult: latestContext.lastExportResult,
            savedAt: savedAt
        )
    }

    private func saveProjectSnapshot(
        _ snapshot: PersistedProjectSnapshot,
        minimumInterval: TimeInterval? = nil,
        shouldRefreshRecentProjects: Bool = true
    ) {
        if let minimumInterval,
           let lastProjectPersistenceAt,
           snapshot.savedAt.timeIntervalSince(lastProjectPersistenceAt) < minimumInterval {
            return
        }

        let shouldSaveAsActiveSnapshot = currentProjectID == snapshot.projectID

        do {
            try projectPersistence.save(snapshot: snapshot, saveAsActiveSnapshot: shouldSaveAsActiveSnapshot)
            if shouldSaveAsActiveSnapshot {
                projectSnapshotSavedAt = snapshot.savedAt
            }
            lastProjectPersistenceAt = snapshot.savedAt
            if shouldRefreshRecentProjects {
                refreshRecentProjects()
            }
            lastProjectPersistenceError = nil
        } catch {
            lastProjectPersistenceError = error.localizedDescription
        }
    }

    private var selectedBundleIndex: Int? {
        guard let selectedBundleID else { return nil }
        return bundles.firstIndex(where: { $0.id == selectedBundleID })
    }

    private func scanCompletionMessage(for result: ScanResult) -> String {
        if result.bundles.isEmpty {
            return result.skippedFileCount > 0
                ? "没有找到可导入照片，跳过了 \(result.skippedFileCount) 个不支持文件"
                : "没有找到可导入照片"
        }

        return result.skippedFileCount > 0
            ? "扫描完成，跳过了 \(result.skippedFileCount) 个不支持文件"
            : "扫描完成"
    }

    private func scanProgressMessage(for progress: ScanProgress) -> String {
        switch progress.stage {
        case .discovering:
            return "正在扫描 \(progress.currentFolderName)"
        case .analyzing:
            guard progress.totalDisplayCount > 0 else {
                return "正在补充分析"
            }
            return "正在补充分析 \(progress.analyzedDisplayCount)/\(progress.totalDisplayCount)"
        }
    }

    private func activeScanStatusMessage() -> String {
        switch activeScanStage {
        case .discovering:
            if let activeScanCurrentFolderName, !activeScanCurrentFolderName.isEmpty {
                return "正在扫描 \(activeScanCurrentFolderName)"
            }
            return "正在扫描照片"
        case .analyzing:
            guard activeScanTotalDisplayCount > 0 else {
                return "正在补充分析"
            }
            return "正在补充分析 \(min(activeScanAnalyzedDisplayCount, activeScanTotalDisplayCount))/\(activeScanTotalDisplayCount)"
        case nil:
            return "正在扫描照片"
        }
    }

    private func scanCompletionFeedback(for result: ScanResult) -> ActionFeedback {
        if result.bundles.isEmpty {
            var details = ["一共扫过 \(result.visitedFileCount) 个文件，但还没有找到可导入的照片。"]

            if result.skippedFileCount > 0 {
                if let skippedSummaryText = skippedFileSummaryText {
                    details.append("这次跳过了 \(result.skippedFileCount) 个不支持文件，主要是：\(skippedSummaryText)。")
                } else {
                    details.append("这次跳过了 \(result.skippedFileCount) 个不支持文件。")
                }
            }

            details.append("可以换一个包含照片的文件夹重试，或者先检查来源是不是选对了。")

            return ActionFeedback(
                tone: .warning,
                title: "这次扫描结束了，但还没找到可导入照片。",
                details: details
            )
        }

        var details = [
            "一共扫过 \(result.visitedFileCount) 个文件，识别出 \(result.importedFileCount) 个可用文件，整理成 \(stats.totalBundles) 组照片。"
        ]

        if stats.issueBundleCount > 0 {
            details.append("其中有 \(stats.issueBundleCount) 组照片带提示，共 \(stats.issueCount) 条，建议优先看这些。")
        }

        if result.skippedFileCount > 0 {
            if let skippedSummaryText = skippedFileSummaryText {
                details.append("另外跳过了 \(result.skippedFileCount) 个不支持文件，主要是：\(skippedSummaryText)。")
            } else {
                details.append("另外跳过了 \(result.skippedFileCount) 个不支持文件。")
            }
        }

        switch projectMode {
        case .travel:
            details.append("下一步建议先去时间线按天粗看，再回删除篮统一核对。")
        case .photographer:
            if hasComparableMomentGroups {
                details.append("下一步建议先去同一瞬间收窄候选，再进擂台快速比较。")
            } else {
                details.append("下一步建议先去时间线看第一轮，把值得留的候选先标出来。")
            }
        }

        return ActionFeedback(
            tone: .success,
            title: result.skippedFileCount > 0 ? "这次扫描已经完成，另外跳过了一些不支持文件。" : "这次扫描已经完成。",
            details: details,
            action: .openRecommendedLanding
        )
    }

    private func makeScanSourceFolders(from urls: [URL]) -> [ScanSourceFolder] {
        urls.map { url in
            let reference = currentProjectFolders.first(where: { $0.pathHint == url.path })
                ?? PersistedProjectFolder(
                    displayName: url.lastPathComponent,
                    pathHint: url.path,
                    bookmarkData: Data()
                )

            return ScanSourceFolder(
                id: reference.id,
                displayName: reference.displayName,
                url: url
            )
        }
    }

    private func applyTrashOperation(_ operation: TrashOperationLog) {
        let deletedPaths = Dictionary(grouping: operation.items, by: \.bundleID).mapValues { items in
            Set(items.map { $0.originalURL.path })
        }

        bundles = bundles.compactMap { bundle in
            guard let paths = deletedPaths[bundle.id] else {
                return bundle
            }

            let remainingFiles = bundle.files.filter { !paths.contains($0.url.path) }
            guard !remainingFiles.isEmpty else {
                return nil
            }

            var updatedBundle = bundle
            updatedBundle.files = remainingFiles
            updatedBundle.decision = .undecided
            updatedBundle.issues = refreshedIssues(from: bundle.issues, files: remainingFiles)
            return updatedBundle
        }
        .sortedByCaptureDate()

        ensureValidSelection()
    }

    private func restoreBundles(from operation: TrashOperationLog, failedPaths: Set<String>) {
        var currentByID = Dictionary(uniqueKeysWithValues: bundles.map { ($0.id, $0) })

        for snapshot in operation.bundles {
            let restoredFiles = snapshot.files.filter { !failedPaths.contains($0.url.path) }
            guard !restoredFiles.isEmpty else { continue }

            var restoredBundle = snapshot
            restoredBundle.files = restoredFiles
            restoredBundle.decision = .undecided
            restoredBundle.issues = refreshedIssues(from: snapshot.issues, files: restoredFiles)
            currentByID[snapshot.id] = restoredBundle
        }

        bundles = Array(currentByID.values).sortedByCaptureDate()
        ensureValidSelection()
    }

    private func remainingUndoOperation(from operation: TrashOperationLog, failedPaths: Set<String>) -> TrashOperationLog? {
        let remainingItems = operation.items.filter { failedPaths.contains($0.originalURL.path) }
        guard !remainingItems.isEmpty else { return nil }

        return TrashOperationLog(
            id: operation.id,
            projectID: operation.projectID,
            createdAt: operation.createdAt,
            policy: operation.policy,
            bundles: operation.bundles,
            items: remainingItems
        )
    }

    private func refreshedIssues(from issues: [CullingIssue], files: [PhotoFile]) -> [CullingIssue] {
        var refreshed = issues.filter { $0.kind != .rawOnly }
        let hasRaw = files.contains { $0.kind == .raw }
        let hasDisplay = files.contains { $0.kind == .display }

        if hasRaw && !hasDisplay {
            refreshed.append(
                CullingIssue(
                    kind: .rawOnly,
                    summary: "仅 RAW",
                    detail: "这组暂时没有同名显示图，预览速度可能较慢。",
                    confidence: 0.9
                )
            )
        }

        return refreshed
    }

    private func filteredBundle(_ bundle: PhotoBundle) -> PhotoBundle {
        var filtered = bundle
        filtered.issues = visibleIssues(for: bundle)
        return filtered
    }

    private func recommendationScore(for bundle: PhotoBundle) -> Double {
        let visibleIssuePenalty = Double(visibleIssues(for: bundle).count) * 0.035
        let keepBonus = bundle.decision == .keep ? 0.06 : 0
        let rejectPenalty = bundle.decision == .reject ? 0.04 : 0
        let ratingBonus = Double(bundle.rating) * 0.015
        let favoriteBonus = bundle.isFavorite ? 0.04 : 0
        return bundle.cullingRecommendationScore + keepBonus + ratingBonus + favoriteBonus - visibleIssuePenalty - rejectPenalty
    }

    private func mergeScannedBundles(_ scannedBundles: [PhotoBundle], into existingBundles: [PhotoBundle]) -> [PhotoBundle] {
        let existingByIdentity = Dictionary(uniqueKeysWithValues: existingBundles.map { (bundleIdentityKey(for: $0), $0) })

        return scannedBundles.map { scanned in
            guard let existing = existingByIdentity[bundleIdentityKey(for: scanned)] else {
                return scanned
            }

            let hasFreshMetadata = scanned.files.contains { $0.capturedAt != nil || $0.cameraModel != nil }
            let recognizedGroupKey = hasFreshMetadata ? scanned.recognizedGroupKey : existing.recognizedGroupKey
            let automaticGroupKey = hasFreshMetadata ? scanned.groupKey : existing.groupKey
            let capturedAt = hasFreshMetadata ? scanned.capturedAt : (existing.capturedAt ?? scanned.capturedAt)
            let cameraModel = scanned.cameraModel ?? existing.cameraModel

            return PhotoBundle(
                id: existing.id,
                title: scanned.title,
                files: scanned.files,
                capturedAt: capturedAt,
                cameraModel: cameraModel,
                groupKey: existing.isManuallyGrouped ? existing.groupKey : automaticGroupKey,
                recognizedGroupKey: recognizedGroupKey,
                decision: existing.decision,
                rating: existing.rating,
                isFavorite: existing.isFavorite,
                colorLabel: existing.colorLabel,
                isLocked: existing.isLocked,
                processedAt: existing.processedAt,
                dismissedIssueKinds: existing.dismissedIssueKinds,
                issues: scanned.issues
            )
        }
    }

    private func bundleIdentityKey(for bundle: PhotoBundle) -> String {
        let folder = bundle.files.first?.url.deletingLastPathComponent().path ?? "unknown-folder"
        let title = bundle.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(folder)|\(title)"
    }

    private func clearRejectedDecisionIfProtected(at index: Int) {
        guard bundles.indices.contains(index) else { return }
        guard bundles[index].isProtectedFromTrash, bundles[index].decision == .reject else { return }
        bundles[index].decision = .undecided
    }

    private enum UndoKind {
        case bundleEdit
        case trash
    }

    private var latestUndoKind: UndoKind? {
        switch (bundleCullingUndoStack.last?.createdAt, lastTrashOperation?.createdAt) {
        case let (bundleDate?, trashDate?):
            return bundleDate >= trashDate ? .bundleEdit : .trash
        case (.some, nil):
            return .bundleEdit
        case (nil, .some):
            return .trash
        case (nil, nil):
            return nil
        }
    }

    private func mutateBundleCullingState(
        for id: PhotoBundle.ID,
        actionTitle: String,
        mutation: (inout PhotoBundle) -> Void
    ) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else { return }

        let previousState = BundleCullingState(bundle: bundles[index])
        var updatedBundle = bundles[index]
        mutation(&updatedBundle)
        clearRejectedDecisionIfProtected(in: &updatedBundle)

        guard BundleCullingState(bundle: updatedBundle) != previousState else { return }

        recordBundleCullingUndo(for: id, state: previousState, actionTitle: actionTitle)
        bundles[index] = updatedBundle
        persistCurrentProject()
    }

    private func recordBundleCullingUndo(
        for id: PhotoBundle.ID,
        state: BundleCullingState,
        actionTitle: String
    ) {
        bundleCullingUndoStack.append(
            BundleCullingUndoEntry(
                bundleID: id,
                previousState: state,
                selectedBundleID: selectedBundleID,
                previewBundleID: previewBundleID,
                createdAt: Date(),
                actionTitle: actionTitle
            )
        )

        if bundleCullingUndoStack.count > 50 {
            bundleCullingUndoStack.removeFirst(bundleCullingUndoStack.count - 50)
        }
    }

    private func undoLastBundleCullingAction() {
        guard let entry = bundleCullingUndoStack.popLast() else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "当前没有可以撤销的挑片操作。",
                details: []
            )
            return
        }

        guard let index = bundles.firstIndex(where: { $0.id == entry.bundleID }) else {
            actionFeedback = ActionFeedback(
                tone: .warning,
                title: "刚才那张照片已经不在当前项目里，没法撤销。",
                details: []
            )
            return
        }

        entry.previousState.apply(to: &bundles[index])

        if let selectedBundleID = entry.selectedBundleID, bundles.contains(where: { $0.id == selectedBundleID }) {
            self.selectedBundleID = selectedBundleID
        } else {
            self.selectedBundleID = entry.bundleID
        }

        if let previewBundleID = entry.previewBundleID, bundles.contains(where: { $0.id == previewBundleID }) {
            self.previewBundleID = previewBundleID
        } else if previewBundleID != nil {
            self.previewBundleID = self.selectedBundleID
        }

        ensureValidSelection()
        persistCurrentProject()
        actionFeedback = ActionFeedback(
            tone: .success,
            title: "已撤销刚才的\(entry.actionTitle)。",
            details: []
        )
    }

    private func clearRejectedDecisionIfProtected(in bundle: inout PhotoBundle) {
        guard bundle.isProtectedFromTrash, bundle.decision == .reject else { return }
        bundle.decision = .undecided
    }

    private func resetProjectScopedPreferences() {
        rawDeletionPolicy = .protectRaw
        savesTrashLog = true
        enabledIssueKinds = Set(CullingIssue.Kind.allCases)
    }

    private func manualGroupKey(for bundle: PhotoBundle) -> String {
        let folder = bundle.files.first?.url.deletingLastPathComponent().lastPathComponent ?? "group"
        return "manual|\(folder)|\(bundle.title.lowercased())|\(bundle.id.uuidString)"
    }

    private func bundlesForExport(_ request: ExportRequest) -> [PhotoBundle] {
        let filtered: [PhotoBundle]

        switch request.target {
        case .keepList, .copyKeptFiles:
            filtered = bundles.filter { $0.decision == .keep }
        case .rejectList, .copyRejectedFiles:
            filtered = bundles.filter { $0.decision == .reject }
        case .copyRatedFiles:
            filtered = bundles.filter { $0.rating >= request.minimumRating }
        }

        return filtered.sortedByCaptureDate()
    }

    private func emptyExportMessage(for request: ExportRequest) -> String {
        switch request.target {
        case .keepList, .copyKeptFiles:
            return "当前还没有标记为“保留”的照片。"
        case .rejectList, .copyRejectedFiles:
            return "当前还没有标记为“拒绝”的照片。"
        case .copyRatedFiles:
            return "当前还没有达到 \(request.minimumRating) 星的照片。"
        }
    }

    private var recommendedPostTrashAction: ActionFeedbackAction? {
        switch projectMode {
        case .travel:
            return savesTrashLog && trashLogFileURL != nil ? .revealTrashLog : nil
        case .photographer:
            return .openExport
        }
    }

    private func exportFeedback(for result: ExportResult, request: ExportRequest) -> ActionFeedback {
        if result.failures.isEmpty {
            var details = ["已生成 \(result.exportedBundleCount) 组照片的结果。"]

            if request.target.usesFileCopy {
                details.append("一共复制了 \(result.copiedFileCount) 个关联文件。")
                details.append("其中显示图 \(result.displayCopiedFileCount) 个，RAW \(result.rawCopiedFileCount) 个，XMP \(result.sidecarCopiedFileCount) 个，视频 \(result.videoCopiedFileCount) 个。")
            } else {
                details.append("导出清单已经写好，随时可以交给后期或留档。")
            }

            return ActionFeedback(
                tone: .success,
                title: "导出已经完成。",
                details: details,
                action: .revealLatestExportFolder
            )
        }

        let failureSummary = result.failures.prefix(3).map { failure in
            "\(failure.bundleTitle)：\(failure.reason)"
        }

        var details = ["导出文件夹已经建好了，可以先去看清单和已成功复制的内容。"]
        details.append(contentsOf: failureSummary)

        return ActionFeedback(
            tone: .warning,
            title: "导出完成了，但有 \(result.failures.count) 个文件没处理成功。",
            details: details,
            action: .revealLatestExportFolder
        )
    }

    private func trashFailureSnapshot(
        title: String,
        summary: String,
        failures: [TrashExecutionFailure],
        notes: [String]
    ) -> FailureInspectionSnapshot? {
        guard !failures.isEmpty || !notes.isEmpty else { return nil }

        let items = failures.map { failure in
            FailureInspectionItem(
                title: failure.fileURL.lastPathComponent,
                reason: "\(failure.bundleTitle) · \(failure.reason)",
                path: failure.fileURL.path
            )
        }

        return FailureInspectionSnapshot(
            title: title,
            summary: summary,
            notes: notes,
            items: items
        )
    }

    private func modeWorkflowDetails(for mode: ProjectMode) -> [String] {
        switch mode {
        case .travel:
            return [
                "建议先去时间线按天粗看，再回删除篮统一确认。",
                "当前更适合的删除策略是“\(recommendedRawDeletionPolicyForMode(mode).title)”。",
                "导出时更适合先用清单，或者按日期整理复制。"
            ]
        case .photographer:
            return [
                "建议先看同一瞬间，再进擂台快速比较。",
                "当前更稳妥的删除策略是“\(recommendedRawDeletionPolicyForMode(mode).title)”。",
                "导出时更适合复制保留或高星照片，并保留原目录结构。"
            ]
        }
    }

    private func recommendedRawDeletionPolicyForMode(_ mode: ProjectMode) -> RawDeletionPolicy {
        switch mode {
        case .travel:
            return .keepSmallJpeg
        case .photographer:
            return .protectRaw
        }
    }

    private func moveSelectionForward(from id: PhotoBundle.ID) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else {
            ensureValidSelection()
            return
        }

        let nextIndex = min(index + 1, bundles.count - 1)
        selectBundle(bundles[nextIndex].id)
    }

    private func ensureValidSelection() {
        let validIDs = Set(bundles.map(\.id))

        if bundles.isEmpty {
            isInspectorVisible = false
        }

        if let selectedBundleID, !validIDs.contains(selectedBundleID) {
            self.selectedBundleID = nil
        }

        if selectedBundleID == nil {
            selectedBundleID = bundles.first?.id
        }

        if let previewBundleID, !validIDs.contains(previewBundleID) {
            self.previewBundleID = selectedBundleID
        }

        compareSelectionIDs = compareSelectionIDs.filter { validIDs.contains($0) }

        if let pendingGroupMergeSourceID, !validIDs.contains(pendingGroupMergeSourceID) {
            self.pendingGroupMergeSourceID = nil
        }
    }

    private func removeChosenNameEntry(
        for displayName: String,
        path: String,
        chosenByName: inout [String: [PersistedProjectFolder]]
    ) {
        guard var values = chosenByName[displayName] else { return }
        values.removeAll { $0.pathHint == path }
        chosenByName[displayName] = values
    }
}

private extension Array where Element == PhotoBundle {
    func sortedByCaptureDate() -> [PhotoBundle] {
        sorted { lhs, rhs in
            (lhs.capturedAt ?? .distantPast) < (rhs.capturedAt ?? .distantPast)
        }
    }
}
