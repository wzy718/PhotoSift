import Foundation

struct TrashPlan: Equatable {
    var bundles: [TrashPlanBundle]
    var displayCountToTrash: Int
    var rawCountToTrash: Int
    var sidecarCountToTrash: Int
    var videoCountToTrash: Int
    var protectedRawCount: Int
    var protectedBundleCount: Int
    var protectedFavoriteCount: Int
    var protectedFiveStarCount: Int
    var protectedLockedCount: Int
    var totalBytesToTrash: Int64

    var fileCountToTrash: Int {
        displayCountToTrash + rawCountToTrash + sidecarCountToTrash + videoCountToTrash
    }

    var hasDeletableFiles: Bool {
        fileCountToTrash > 0
    }
}

struct TrashPlanBundle: Identifiable, Hashable {
    var id: PhotoBundle.ID { bundle.id }
    var bundle: PhotoBundle
    var filesToTrash: [PhotoFile]
    var filesToKeep: [PhotoFile]
    var reason: String
    var note: String
    var protectionSummary: String?
}

struct TrashOperationLog: Identifiable, Codable, Equatable {
    var id: UUID
    var projectID: UUID?
    var createdAt: Date
    var policy: RawDeletionPolicy
    var bundles: [PhotoBundle]
    var items: [TrashOperationItem]
}

struct TrashOperationItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var bundleID: PhotoBundle.ID
    var bundleTitle: String
    var originalURL: URL
    var trashedURL: URL
    var kind: PhotoFileKind
    var byteSize: Int64
}

struct TrashExecutionResult {
    var operation: TrashOperationLog?
    var failures: [TrashExecutionFailure]
    var logSaveError: String?
}

struct TrashExecutionFailure: Identifiable, Hashable {
    var id: UUID = UUID()
    var bundleTitle: String
    var fileURL: URL
    var reason: String
}

struct TrashUndoResult {
    var restoredCount: Int
    var failures: [TrashExecutionFailure]
}

struct TrashService {
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    var logFileURL: URL? {
        try? appSupportDirectory().appendingPathComponent("trash-operations.json")
    }

    func loggedOperations(for projectID: UUID? = nil) -> [TrashOperationLog] {
        let operations = loadOperations()

        guard let projectID else {
            return operations
        }

        return operations.filter { $0.projectID == projectID }
    }

    func latestLoggedOperation(for projectID: UUID? = nil) -> TrashOperationLog? {
        loggedOperations(for: projectID).last
    }

    func loggedOperationCount(for projectID: UUID?) -> Int {
        loggedOperations(for: projectID).count
    }

    func makePlan(for bundles: [PhotoBundle], policy: RawDeletionPolicy) -> TrashPlan {
        let planBundles = bundles.map { makePlanBundle(for: $0, policy: policy) }

        return TrashPlan(
            bundles: planBundles,
            displayCountToTrash: count(of: .display, in: planBundles),
            rawCountToTrash: count(of: .raw, in: planBundles),
            sidecarCountToTrash: count(of: .sidecar, in: planBundles),
            videoCountToTrash: count(of: .video, in: planBundles),
            protectedRawCount: planBundles.reduce(0) { total, item in
                total + item.filesToKeep.filter { $0.kind == .raw }.count
            },
            protectedBundleCount: planBundles.filter { $0.bundle.isProtectedFromTrash }.count,
            protectedFavoriteCount: planBundles.filter { $0.bundle.isFavorite }.count,
            protectedFiveStarCount: planBundles.filter { $0.bundle.rating >= 5 }.count,
            protectedLockedCount: planBundles.filter { $0.bundle.isLocked }.count,
            totalBytesToTrash: planBundles.reduce(0) { total, item in
                total + item.filesToTrash.reduce(0) { $0 + $1.byteSize }
            }
        )
    }

    func execute(plan: TrashPlan, policy: RawDeletionPolicy, savesLog: Bool, projectID: UUID?) -> TrashExecutionResult {
        var movedItems: [TrashOperationItem] = []
        var failures: [TrashExecutionFailure] = []

        for item in plan.bundles {
            for file in item.filesToTrash {
                do {
                    guard fileManager.fileExists(atPath: file.url.path) else {
                        failures.append(
                            TrashExecutionFailure(
                                bundleTitle: item.bundle.title,
                                fileURL: file.url,
                                reason: "文件已经不存在了。"
                            )
                        )
                        continue
                    }

                    var trashedURL: NSURL?
                    try fileManager.trashItem(at: file.url, resultingItemURL: &trashedURL)

                    movedItems.append(
                        TrashOperationItem(
                            bundleID: item.bundle.id,
                            bundleTitle: item.bundle.title,
                            originalURL: file.url,
                            trashedURL: (trashedURL as URL?) ?? file.url,
                            kind: file.kind,
                            byteSize: file.byteSize
                        )
                    )
                } catch {
                    failures.append(
                        TrashExecutionFailure(
                            bundleTitle: item.bundle.title,
                            fileURL: file.url,
                            reason: error.localizedDescription
                        )
                    )
                }
            }
        }

        guard !movedItems.isEmpty else {
            return TrashExecutionResult(operation: nil, failures: failures, logSaveError: nil)
        }

        let operation = TrashOperationLog(
            id: UUID(),
            projectID: projectID,
            createdAt: Date(),
            policy: policy,
            bundles: plan.bundles.map(\.bundle),
            items: movedItems
        )

        guard savesLog else {
            return TrashExecutionResult(operation: operation, failures: failures, logSaveError: nil)
        }

        do {
            try appendLog(operation)
            return TrashExecutionResult(operation: operation, failures: failures, logSaveError: nil)
        } catch {
            return TrashExecutionResult(operation: operation, failures: failures, logSaveError: error.localizedDescription)
        }
    }

    func undo(operation: TrashOperationLog) -> TrashUndoResult {
        var restoredCount = 0
        var failures: [TrashExecutionFailure] = []

        for item in operation.items {
            do {
                guard fileManager.fileExists(atPath: item.trashedURL.path) else {
                    failures.append(
                        TrashExecutionFailure(
                            bundleTitle: item.bundleTitle,
                            fileURL: item.originalURL,
                            reason: "废纸篓里已经找不到这个文件了。"
                        )
                    )
                    continue
                }

                let targetFolder = item.originalURL.deletingLastPathComponent()
                try fileManager.createDirectory(at: targetFolder, withIntermediateDirectories: true, attributes: nil)

                guard !fileManager.fileExists(atPath: item.originalURL.path) else {
                    failures.append(
                        TrashExecutionFailure(
                            bundleTitle: item.bundleTitle,
                            fileURL: item.originalURL,
                            reason: "原位置已经有同名文件，没法直接恢复。"
                        )
                    )
                    continue
                }

                try fileManager.moveItem(at: item.trashedURL, to: item.originalURL)
                restoredCount += 1
            } catch {
                failures.append(
                    TrashExecutionFailure(
                        bundleTitle: item.bundleTitle,
                        fileURL: item.originalURL,
                        reason: error.localizedDescription
                    )
                )
            }
        }

        return TrashUndoResult(restoredCount: restoredCount, failures: failures)
    }

    private func makePlanBundle(for bundle: PhotoBundle, policy: RawDeletionPolicy) -> TrashPlanBundle {
        let filesToTrash: [PhotoFile]
        let note: String
        let protectionSummary: String?

        if bundle.isProtectedFromTrash {
            filesToTrash = []
            protectionSummary = bundle.protectionReasons.joined(separator: "、")
            note = "这组带\(protectionSummary ?? "保护")，当前不会移入废纸篓。"
        } else {
            protectionSummary = nil

            switch policy {
            case .protectRaw:
                if bundle.hasRaw {
                    filesToTrash = bundle.files.filter { $0.kind == .display || $0.kind == .video }
                    note = "RAW 和 XMP 会保留，只移入显示图和视频。"
                } else {
                    filesToTrash = bundle.files
                    note = "这组没有 RAW，会把当前文件移入废纸篓。"
                }

            case .deleteLinkedRaw:
                filesToTrash = bundle.files
                note = "这组关联文件会一起进入废纸篓。"

            case .keepSmallJpeg:
                if bundle.hasRaw {
                    filesToTrash = bundle.files.filter { $0.kind == .raw || $0.kind == .sidecar }
                    note = "会保留显示图，只移走 RAW 和 XMP。"
                } else {
                    filesToTrash = bundle.files
                    note = "这组没有 RAW，会把当前文件移入废纸篓。"
                }

            case .onlyCertainWaste:
                if !bundle.hasRaw {
                    filesToTrash = bundle.files
                    note = "这组没有 RAW，会把当前文件移入废纸篓。"
                } else if qualifiesForLinkedRawDeletion(bundle) {
                    filesToTrash = bundle.files
                    note = "命中高把握废片规则，会联动 RAW 和 XMP。"
                } else {
                    filesToTrash = bundle.files.filter { $0.kind == .display || $0.kind == .video }
                    note = "当前先保护 RAW 和 XMP，只移入显示图和视频。"
                }
            }
        }

        let trashIDs = Set(filesToTrash.map(\.id))
        let filesToKeep = bundle.files.filter { !trashIDs.contains($0.id) }

        return TrashPlanBundle(
            bundle: bundle,
            filesToTrash: filesToTrash,
            filesToKeep: filesToKeep,
            reason: reasonText(for: bundle),
            note: note,
            protectionSummary: protectionSummary
        )
    }

    private func qualifiesForLinkedRawDeletion(_ bundle: PhotoBundle) -> Bool {
        bundle.issues.contains { issue in
            issue.confidence >= 0.65 && [.duplicateCandidate, .lowResolutionCopy].contains(issue.kind)
        }
    }

    private func reasonText(for bundle: PhotoBundle) -> String {
        let issueTitles = bundle.issues.map(\.summary)

        if issueTitles.isEmpty {
            return "用户已经把这组标记成拒绝。"
        }

        return "拒绝原因：\(issueTitles.prefix(2).joined(separator: "、"))。"
    }

    private func appendLog(_ operation: TrashOperationLog) throws {
        var operations = loadOperations()
        operations.append(operation)

        if operations.count > 50 {
            operations.removeFirst(operations.count - 50)
        }

        try saveOperations(operations)
    }

    private func loadOperations() -> [TrashOperationLog] {
        guard let logFileURL, fileManager.fileExists(atPath: logFileURL.path) else {
            return []
        }

        guard
            let data = try? Data(contentsOf: logFileURL),
            let operations = {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                return try? decoder.decode([TrashOperationLog].self, from: data)
            }()
        else {
            return []
        }

        return operations
    }

    private func saveOperations(_ operations: [TrashOperationLog]) throws {
        guard let logFileURL else {
            throw CocoaError(.fileNoSuchFile)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(operations)
        try data.write(to: logFileURL, options: .atomic)
    }

    private func appSupportDirectory() throws -> URL {
        guard let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw CocoaError(.fileNoSuchFile)
        }

        let folderURL = baseURL.appendingPathComponent("PhotoSift", isDirectory: true)
        try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true, attributes: nil)
        return folderURL
    }

    private func count(of kind: PhotoFileKind, in bundles: [TrashPlanBundle]) -> Int {
        bundles.reduce(0) { total, item in
            total + item.filesToTrash.filter { $0.kind == kind }.count
        }
    }
}
