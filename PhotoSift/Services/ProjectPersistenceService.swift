import Foundation

struct PersistedProjectFolder: Identifiable, Codable, Hashable {
    var id: UUID
    var displayName: String
    var pathHint: String
    var bookmarkData: Data

    init(id: UUID = UUID(), displayName: String, pathHint: String, bookmarkData: Data) {
        self.id = id
        self.displayName = displayName
        self.pathHint = pathHint
        self.bookmarkData = bookmarkData
    }
}

struct ResolvedProjectFolder: Identifiable, Hashable {
    var id: UUID { reference.id }
    var reference: PersistedProjectFolder
    var url: URL
}

struct FolderReferenceCreationResult {
    var folders: [PersistedProjectFolder]
    var warnings: [String]
}

enum ProjectFolderUnavailableReason: Hashable {
    case needsPermission
    case offline
}

struct UnavailableProjectFolder: Identifiable, Hashable {
    var id: UUID { reference.id }
    var reference: PersistedProjectFolder
    var reason: ProjectFolderUnavailableReason
}

struct FolderReferenceResolutionResult {
    var folders: [ResolvedProjectFolder]
    var references: [PersistedProjectFolder]
    var unavailableFolders: [UnavailableProjectFolder]
    var warnings: [String]
}

struct PersistedProjectSnapshot: Codable {
    var projectID: UUID
    var folders: [PersistedProjectFolder]
    var bundles: [PhotoBundle]
    var skippedFileCount: Int
    var skippedFileTypeCounts: [String: Int]
    var visitedFileCount: Int
    var projectMode: ProjectMode
    var rawDeletionPolicy: RawDeletionPolicy
    var savesTrashLog: Bool
    var enabledIssueKinds: [CullingIssue.Kind]
    var scanCheckpoint: ScanCheckpoint?
    var lastScanFailureMessage: String?
    var lastTrashFailureSnapshot: FailureInspectionSnapshot?
    var lastTrashOperation: TrashOperationLog?
    var lastExportRequest: ExportRequest?
    var lastExportResult: ExportResult?
    var savedAt: Date

    init(
        projectID: UUID,
        folders: [PersistedProjectFolder],
        bundles: [PhotoBundle],
        skippedFileCount: Int,
        skippedFileTypeCounts: [String: Int],
        visitedFileCount: Int,
        projectMode: ProjectMode,
        rawDeletionPolicy: RawDeletionPolicy,
        savesTrashLog: Bool,
        enabledIssueKinds: [CullingIssue.Kind],
        scanCheckpoint: ScanCheckpoint?,
        lastScanFailureMessage: String?,
        lastTrashFailureSnapshot: FailureInspectionSnapshot?,
        lastTrashOperation: TrashOperationLog?,
        lastExportRequest: ExportRequest?,
        lastExportResult: ExportResult?,
        savedAt: Date
    ) {
        self.projectID = projectID
        self.folders = folders
        self.bundles = bundles
        self.skippedFileCount = skippedFileCount
        self.skippedFileTypeCounts = skippedFileTypeCounts
        self.visitedFileCount = visitedFileCount
        self.projectMode = projectMode
        self.rawDeletionPolicy = rawDeletionPolicy
        self.savesTrashLog = savesTrashLog
        self.enabledIssueKinds = enabledIssueKinds
        self.scanCheckpoint = scanCheckpoint
        self.lastScanFailureMessage = lastScanFailureMessage
        self.lastTrashFailureSnapshot = lastTrashFailureSnapshot
        self.lastTrashOperation = lastTrashOperation
        self.lastExportRequest = lastExportRequest
        self.lastExportResult = lastExportResult
        self.savedAt = savedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        projectID = try container.decodeIfPresent(UUID.self, forKey: .projectID) ?? UUID()
        folders = try container.decodeIfPresent([PersistedProjectFolder].self, forKey: .folders) ?? []
        bundles = try container.decodeIfPresent([PhotoBundle].self, forKey: .bundles) ?? []
        skippedFileCount = try container.decodeIfPresent(Int.self, forKey: .skippedFileCount) ?? 0
        skippedFileTypeCounts = try container.decodeIfPresent([String: Int].self, forKey: .skippedFileTypeCounts) ?? [:]
        visitedFileCount = try container.decodeIfPresent(Int.self, forKey: .visitedFileCount) ?? 0
        projectMode = try container.decodeIfPresent(ProjectMode.self, forKey: .projectMode) ?? .travel
        rawDeletionPolicy = try container.decodeIfPresent(RawDeletionPolicy.self, forKey: .rawDeletionPolicy) ?? .protectRaw
        savesTrashLog = try container.decodeIfPresent(Bool.self, forKey: .savesTrashLog) ?? true
        enabledIssueKinds = try container.decodeIfPresent([CullingIssue.Kind].self, forKey: .enabledIssueKinds) ?? CullingIssue.Kind.allCases
        scanCheckpoint = try container.decodeIfPresent(ScanCheckpoint.self, forKey: .scanCheckpoint)
        lastScanFailureMessage = try container.decodeIfPresent(String.self, forKey: .lastScanFailureMessage)
        lastTrashFailureSnapshot = try container.decodeIfPresent(FailureInspectionSnapshot.self, forKey: .lastTrashFailureSnapshot)
        lastTrashOperation = try container.decodeIfPresent(TrashOperationLog.self, forKey: .lastTrashOperation)
        lastExportRequest = try container.decodeIfPresent(ExportRequest.self, forKey: .lastExportRequest)
        lastExportResult = try container.decodeIfPresent(ExportResult.self, forKey: .lastExportResult)
        savedAt = try container.decodeIfPresent(Date.self, forKey: .savedAt) ?? Date()
    }
}

struct RestoredProjectSnapshot {
    var snapshot: PersistedProjectSnapshot
    var resolvedFolders: [ResolvedProjectFolder]
    var unavailableFolders: [UnavailableProjectFolder]
    var warnings: [String]
}

struct RecentProjectRecord: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var sourceSummary: String
    var bundleCount: Int
    var fileCount: Int
    var projectMode: ProjectMode
    var hasPausedScan: Bool
    var savedAt: Date

    init(snapshot: PersistedProjectSnapshot) {
        let names = snapshot.folders.map(\.displayName)
        let primaryName = names.first ?? "未命名项目"

        id = snapshot.projectID
        title = primaryName
        if names.count <= 1 {
            sourceSummary = primaryName
        } else {
            sourceSummary = "\(primaryName) 等 \(names.count) 个来源"
        }
        bundleCount = snapshot.bundles.count
        fileCount = snapshot.bundles.reduce(0) { $0 + $1.files.count }
        projectMode = snapshot.projectMode
        hasPausedScan = snapshot.scanCheckpoint != nil
        savedAt = snapshot.savedAt
    }
}

struct RecentProjectStatus: Identifiable, Hashable {
    enum State: Hashable {
        case ready
        case sourcesNeedAttention(availableCount: Int, offlineCount: Int, permissionCount: Int)
        case recordError
    }

    var id: UUID { record.id }
    var record: RecentProjectRecord
    var state: State
    var hadScanFailure: Bool

    var statusTitle: String {
        switch state {
        case .ready:
            if hadScanFailure, record.hasPausedScan {
                return "中断后可续扫"
            }
            if hadScanFailure {
                return "上次扫描中断"
            }
            return record.hasPausedScan ? "可直接续扫" : "可直接打开"
        case let .sourcesNeedAttention(_, offlineCount, permissionCount):
            if hadScanFailure, record.hasPausedScan {
                return "修来源后可续扫"
            }
            if hadScanFailure {
                return "修来源后可重扫"
            }
            switch (offlineCount > 0, permissionCount > 0) {
            case (true, true):
                return "来源待处理"
            case (true, false):
                return "设备没连上"
            case (false, true):
                return "需要重新授权"
            case (false, false):
                return "来源待确认"
            }
        case .recordError:
            return "记录异常"
        }
    }

    var statusDetail: String {
        switch state {
        case .ready:
            if hadScanFailure, record.hasPausedScan {
                return "上次扫描中途停下了。来源目前都可用，打开后可以从断点继续。"
            }
            if hadScanFailure {
                return "上次扫描中途停下了。来源目前都可用，打开后可以重新扫描当前项目。"
            }
            return record.hasPausedScan
                ? "来源目前都可用，打开后可以从上次停下的位置继续。"
                : "来源目前都可用，打开后可以直接接着整理。"
        case let .sourcesNeedAttention(availableCount, offlineCount, permissionCount):
            var parts: [String] = []

            if availableCount > 0 {
                parts.append("\(availableCount) 个在线")
            }

            if offlineCount > 0 {
                parts.append("\(offlineCount) 个设备没连上")
            }

            if permissionCount > 0 {
                parts.append("\(permissionCount) 个要重新授权")
            }

            let summary = parts.joined(separator: " · ")

            if hadScanFailure, record.hasPausedScan {
                return summary + "。上次扫描中断了，修好来源后可以从断点继续。"
            }

            if hadScanFailure {
                return summary + "。上次扫描中断了，修好来源后需要重新扫描当前项目。"
            }

            switch (offlineCount > 0, permissionCount > 0) {
            case (true, true):
                return summary + "。打开后先修来源，再继续扫描。"
            case (true, false):
                return summary + "。把硬盘或存储卡接回后就能恢复。"
            case (false, true):
                return summary + "。重新选一次原来的文件夹就能恢复。"
            case (false, false):
                return "来源状态需要重新确认。"
            }
        case .recordError:
            return "这条项目记录读不完整，打开时可能会失败。"
        }
    }

    var statusSystemImage: String {
        switch state {
        case .ready:
            return hadScanFailure ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
        case let .sourcesNeedAttention(_, offlineCount, permissionCount):
            switch (offlineCount > 0, permissionCount > 0) {
            case (true, true):
                return "exclamationmark.triangle.fill"
            case (true, false):
                return "externaldrive.badge.xmark"
            case (false, true):
                return "key.slash"
            case (false, false):
                return "questionmark.circle.fill"
            }
        case .recordError:
            return "xmark.octagon.fill"
        }
    }

    var statusTintName: ProjectFolderUnavailableReason? {
        switch state {
        case .ready:
            return nil
        case let .sourcesNeedAttention(_, offlineCount, permissionCount):
            if permissionCount > 0 {
                return .needsPermission
            }
            if offlineCount > 0 {
                return .offline
            }
            return nil
        case .recordError:
            return .needsPermission
        }
    }

    var openActionTitle: String {
        switch state {
        case .ready:
            if hadScanFailure, record.hasPausedScan {
                return "打开并继续扫描"
            }
            if hadScanFailure {
                return "打开并重新扫描"
            }
            return "打开这个项目"
        case .sourcesNeedAttention:
            if hadScanFailure, record.hasPausedScan {
                return "打开并修来源后续扫"
            }
            if hadScanFailure {
                return "打开并修来源后重扫"
            }
            return "打开并修复来源"
        case .recordError:
            return "尝试打开项目"
        }
    }
}

struct ProjectPersistenceService {
    private static let maxRecentProjectCount = 12

    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    var snapshotFileURL: URL? {
        try? appSupportDirectory().appendingPathComponent("last-project.json")
    }

    func makeFolderReferences(from urls: [URL]) -> FolderReferenceCreationResult {
        var folders: [PersistedProjectFolder] = []
        var warnings: [String] = []

        for url in urls {
            do {
                let bookmarkData = try url.bookmarkData(
                    options: [.withSecurityScope],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )

                folders.append(
                    PersistedProjectFolder(
                        displayName: url.lastPathComponent,
                        pathHint: url.path,
                        bookmarkData: bookmarkData
                    )
                )
            } catch {
                folders.append(
                    PersistedProjectFolder(
                        displayName: url.lastPathComponent,
                        pathHint: url.path,
                        bookmarkData: Data()
                    )
                )
                warnings.append("\(url.lastPathComponent)：没能保存访问权限，重开 App 后可能需要重新选一次。")
            }
        }

        return FolderReferenceCreationResult(folders: folders, warnings: warnings)
    }

    func resolveFolders(_ references: [PersistedProjectFolder]) -> FolderReferenceResolutionResult {
        var folders: [ResolvedProjectFolder] = []
        var refreshedReferences: [PersistedProjectFolder] = []
        var unavailableFolders: [UnavailableProjectFolder] = []
        var warnings: [String] = []

        for reference in references {
            guard !reference.bookmarkData.isEmpty else {
                warnings.append("\(reference.displayName)：这次没有保存到访问权限，重开 App 后需要重新授权。")
                refreshedReferences.append(reference)
                unavailableFolders.append(
                    UnavailableProjectFolder(reference: reference, reason: .needsPermission)
                )
                continue
            }

            do {
                var isStale = false
                let url = try URL(
                    resolvingBookmarkData: reference.bookmarkData,
                    options: [.withSecurityScope],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )

                var refreshedReference = reference

                if isStale {
                    refreshedReference.bookmarkData = try url.bookmarkData(
                        options: [.withSecurityScope],
                        includingResourceValuesForKeys: nil,
                        relativeTo: nil
                    )
                }

                refreshedReferences.append(refreshedReference)

                guard folderIsReachable(url) else {
                    warnings.append("\(reference.displayName)：访问权限还在，但对应的硬盘或文件夹当前没有连上。")
                    unavailableFolders.append(
                        UnavailableProjectFolder(reference: refreshedReference, reason: .offline)
                    )
                    continue
                }

                folders.append(
                    ResolvedProjectFolder(
                        reference: refreshedReference,
                        url: url
                    )
                )
            } catch {
                warnings.append("\(reference.displayName)：上次的访问权限已经失效，需要重新授权。")
                refreshedReferences.append(reference)
                unavailableFolders.append(
                    UnavailableProjectFolder(reference: reference, reason: .needsPermission)
                )
            }
        }

        return FolderReferenceResolutionResult(
            folders: folders,
            references: refreshedReferences,
            unavailableFolders: unavailableFolders,
            warnings: warnings
        )
    }

    func save(snapshot: PersistedProjectSnapshot, saveAsActiveSnapshot: Bool = true) throws {
        if saveAsActiveSnapshot {
            guard let snapshotFileURL else {
                throw CocoaError(.fileNoSuchFile)
            }

            try write(snapshot: snapshot, to: snapshotFileURL)
        }

        try write(snapshot: snapshot, to: projectFileURL(for: snapshot.projectID))

        var records = try loadRecentProjectRecords()
        let record = RecentProjectRecord(snapshot: snapshot)

        records.removeAll { $0.id == record.id }
        records.insert(record, at: 0)
        records.sort { $0.savedAt > $1.savedAt }

        let trimmedRecords = Array(records.prefix(Self.maxRecentProjectCount))
        let removedIDs = Set(records.dropFirst(Self.maxRecentProjectCount).map(\.id))

        for removedID in removedIDs {
            try? fileManager.removeItem(at: projectFileURL(for: removedID))
        }

        try writeRecentProjectRecords(trimmedRecords)
    }

    func loadLastProject() throws -> RestoredProjectSnapshot? {
        guard let snapshotFileURL, fileManager.fileExists(atPath: snapshotFileURL.path) else {
            return nil
        }

        return try loadRestoredSnapshot(from: snapshotFileURL)
    }

    func listRecentProjects() throws -> [RecentProjectRecord] {
        let records = try loadRecentProjectRecords()
        let filteredRecords = records.filter { record in
            fileManager.fileExists(atPath: (try? projectFileURL(for: record.id).path) ?? "")
        }

        if filteredRecords.count != records.count {
            try writeRecentProjectRecords(filteredRecords)
        }

        return filteredRecords.sorted { $0.savedAt > $1.savedAt }
    }

    func listRecentProjectStatuses() throws -> [RecentProjectStatus] {
        try listRecentProjects().map { record in
            let fileURL = try projectFileURL(for: record.id)

            do {
                let snapshot = try loadSnapshot(from: fileURL)
                let resolution = resolveFolders(snapshot.folders)
                let offlineCount = resolution.unavailableFolders.filter { $0.reason == .offline }.count
                let permissionCount = resolution.unavailableFolders.filter { $0.reason == .needsPermission }.count

                if offlineCount == 0, permissionCount == 0 {
                    return RecentProjectStatus(
                        record: record,
                        state: .ready,
                        hadScanFailure: snapshot.lastScanFailureMessage != nil
                    )
                }

                return RecentProjectStatus(
                    record: record,
                    state: .sourcesNeedAttention(
                        availableCount: resolution.folders.count,
                        offlineCount: offlineCount,
                        permissionCount: permissionCount
                    ),
                    hadScanFailure: snapshot.lastScanFailureMessage != nil
                )
            } catch {
                return RecentProjectStatus(record: record, state: .recordError, hadScanFailure: false)
            }
        }
    }

    func loadProject(id: UUID) throws -> RestoredProjectSnapshot? {
        let fileURL = try projectFileURL(for: id)
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        return try loadRestoredSnapshot(from: fileURL)
    }

    func clear(projectID: UUID?) throws {
        if let snapshotFileURL, fileManager.fileExists(atPath: snapshotFileURL.path) {
            try fileManager.removeItem(at: snapshotFileURL)
        }

        guard let projectID else { return }

        let fileURL = try projectFileURL(for: projectID)
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }

        var records = try loadRecentProjectRecords()
        records.removeAll { $0.id == projectID }
        try writeRecentProjectRecords(records)
    }

    func clearActiveSnapshot() throws {
        guard let snapshotFileURL, fileManager.fileExists(atPath: snapshotFileURL.path) else {
            return
        }

        try fileManager.removeItem(at: snapshotFileURL)
    }

    private func folderIsReachable(_ url: URL) -> Bool {
        let hasScope = url.startAccessingSecurityScopedResource()
        defer {
            if hasScope {
                url.stopAccessingSecurityScopedResource()
            }
        }

        if let reachable = try? url.checkResourceIsReachable() {
            return reachable
        }

        return fileManager.fileExists(atPath: url.path)
    }

    private func write(snapshot: PersistedProjectSnapshot, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(snapshot)
        try data.write(to: url, options: .atomic)
    }

    private func loadRestoredSnapshot(from url: URL) throws -> RestoredProjectSnapshot {
        let snapshot = try loadSnapshot(from: url)
        let resolution = resolveFolders(snapshot.folders)

        var refreshedSnapshot = snapshot
        refreshedSnapshot.folders = resolution.references

        return RestoredProjectSnapshot(
            snapshot: refreshedSnapshot,
            resolvedFolders: resolution.folders,
            unavailableFolders: resolution.unavailableFolders,
            warnings: resolution.warnings
        )
    }

    private func loadSnapshot(from url: URL) throws -> PersistedProjectSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try Data(contentsOf: url)
        return try decoder.decode(PersistedProjectSnapshot.self, from: data)
    }

    private func loadRecentProjectRecords() throws -> [RecentProjectRecord] {
        guard let indexURL = try? recentProjectsIndexURL(), fileManager.fileExists(atPath: indexURL.path) else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try Data(contentsOf: indexURL)
        return try decoder.decode([RecentProjectRecord].self, from: data)
    }

    private func writeRecentProjectRecords(_ records: [RecentProjectRecord]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(records.sorted { $0.savedAt > $1.savedAt })
        try data.write(to: recentProjectsIndexURL(), options: .atomic)
    }

    private func projectFileURL(for id: UUID) throws -> URL {
        try projectsDirectoryURL().appendingPathComponent("\(id.uuidString).json")
    }

    private func recentProjectsIndexURL() throws -> URL {
        try appSupportDirectory().appendingPathComponent("recent-projects.json")
    }

    private func projectsDirectoryURL() throws -> URL {
        let directoryURL = try appSupportDirectory().appendingPathComponent("Projects", isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true, attributes: nil)
        return directoryURL
    }

    private func appSupportDirectory() throws -> URL {
        guard let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw CocoaError(.fileNoSuchFile)
        }

        let folderURL = baseURL.appendingPathComponent("PhotoSift", isDirectory: true)
        try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true, attributes: nil)
        return folderURL
    }
}
