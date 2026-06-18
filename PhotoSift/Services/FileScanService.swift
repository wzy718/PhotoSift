import Foundation
import CoreGraphics
import ImageIO
import Vision

struct ScanSourceFolder: Hashable {
    var id: UUID
    var displayName: String
    var url: URL
}

struct ScanFolderState: Codable, Hashable, Equatable {
    var folderID: UUID
    var lastVisitedPath: String?
    var isFinished: Bool
}

struct ScanCheckpoint: Codable, Equatable {
    var folderStates: [ScanFolderState]
    var visitedFileCount: Int
    var skippedFileCount: Int
    var importedFileCount: Int
    var skippedFileTypeCounts: [String: Int]

    init(
        folderStates: [ScanFolderState],
        visitedFileCount: Int,
        skippedFileCount: Int,
        importedFileCount: Int,
        skippedFileTypeCounts: [String: Int] = [:]
    ) {
        self.folderStates = folderStates
        self.visitedFileCount = visitedFileCount
        self.skippedFileCount = skippedFileCount
        self.importedFileCount = importedFileCount
        self.skippedFileTypeCounts = skippedFileTypeCounts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folderStates = try container.decodeIfPresent([ScanFolderState].self, forKey: .folderStates) ?? []
        visitedFileCount = try container.decodeIfPresent(Int.self, forKey: .visitedFileCount) ?? 0
        skippedFileCount = try container.decodeIfPresent(Int.self, forKey: .skippedFileCount) ?? 0
        importedFileCount = try container.decodeIfPresent(Int.self, forKey: .importedFileCount) ?? 0
        skippedFileTypeCounts = try container.decodeIfPresent([String: Int].self, forKey: .skippedFileTypeCounts) ?? [:]
    }
}

struct ScanResumeState: Equatable {
    var existingFiles: [PhotoFile]
    var checkpoint: ScanCheckpoint
}

struct ScanProgress: Equatable {
    var stage: ScanStage
    var currentFolderName: String
    var bundles: [PhotoBundle]
    var visitedFileCount: Int
    var skippedFileCount: Int
    var importedFileCount: Int
    var skippedFileTypeCounts: [String: Int]
    var analyzedDisplayCount: Int
    var totalDisplayCount: Int
    var checkpoint: ScanCheckpoint
}

enum ScanStage: Equatable {
    case discovering
    case analyzing
}

enum ScanEvent {
    case progress(ScanProgress)
    case finished(ScanResult)
}

struct ScanResult: Equatable {
    var analyzedDisplayCount: Int
    var bundles: [PhotoBundle]
    var skippedFileCount: Int
    var visitedFileCount: Int
    var importedFileCount: Int
    var skippedFileTypeCounts: [String: Int]
    var totalDisplayCount: Int
}

private struct PendingSupportedFile {
    let fileURL: URL
    let fileSize: Int?
    let modifiedAt: Date?
    let kind: PhotoFileKind
}

struct FileScanService {
    func scanStream(
        folders: [ScanSourceFolder],
        resumeState: ScanResumeState? = nil,
        performanceMode: ScanPerformanceMode = .balanced
    ) -> AsyncThrowingStream<ScanEvent, Error> {
        AsyncThrowingStream { continuation in
            let worker = Task.detached(priority: .userInitiated) {
                let initialFiles = deduplicatedFiles(from: resumeState?.existingFiles ?? [])
                var collectedFiles = initialFiles
                var knownPaths = Set(initialFiles.map { $0.url.path })
                var visitedFileCount = resumeState?.checkpoint.visitedFileCount ?? 0
                var skippedFileCount = resumeState?.checkpoint.skippedFileCount ?? 0
                var skippedFileTypeCounts = resumeState?.checkpoint.skippedFileTypeCounts ?? [:]
                var folderStates = initialFolderStates(for: folders, resumeState: resumeState)
                var currentFolderName = folders.first?.displayName ?? "照片"
                var currentStage: ScanStage = .discovering
                var pendingVisitedSinceLastEmit = 0
                var analyzedDisplayCount = initialFiles.filter { $0.kind == .display && $0.visualHash != nil }.count
                let emitEveryVisitedFiles = performanceMode.progressEmitEveryVisitedFiles

                func makeCheckpoint() -> ScanCheckpoint {
                    ScanCheckpoint(
                        folderStates: folders.map { folder in
                            folderStates[folder.id] ?? ScanFolderState(folderID: folder.id, lastVisitedPath: nil, isFinished: false)
                        },
                        visitedFileCount: visitedFileCount,
                        skippedFileCount: skippedFileCount,
                        importedFileCount: collectedFiles.count,
                        skippedFileTypeCounts: skippedFileTypeCounts
                    )
                }

                func makeProgress() -> ScanProgress {
                    let totalDisplayCount = collectedFiles.filter { $0.kind == .display }.count

                    return ScanProgress(
                        stage: currentStage,
                        currentFolderName: currentFolderName,
                        bundles: PhotoBundleBuilder.makeBundles(from: collectedFiles),
                        visitedFileCount: visitedFileCount,
                        skippedFileCount: skippedFileCount,
                        importedFileCount: collectedFiles.count,
                        skippedFileTypeCounts: skippedFileTypeCounts,
                        analyzedDisplayCount: analyzedDisplayCount,
                        totalDisplayCount: totalDisplayCount,
                        checkpoint: makeCheckpoint()
                    )
                }

                func emitProgress(force: Bool = false) {
                    guard force || pendingVisitedSinceLastEmit >= max(emitEveryVisitedFiles, 1) else {
                        return
                    }

                    pendingVisitedSinceLastEmit = 0
                    continuation.yield(.progress(makeProgress()))
                }

                do {
                    if !initialFiles.isEmpty || visitedFileCount > 0 || skippedFileCount > 0 {
                        emitProgress(force: true)
                    }

                    for folder in folders {
                        try Task.checkCancellation()
                        currentFolderName = folder.displayName

                        var folderState = folderStates[folder.id] ?? ScanFolderState(
                            folderID: folder.id,
                            lastVisitedPath: nil,
                            isFinished: false
                        )

                        if folderState.isFinished {
                            continue
                        }

                        let canAccess = folder.url.startAccessingSecurityScopedResource()
                        defer {
                            if canAccess {
                                folder.url.stopAccessingSecurityScopedResource()
                            }
                        }

                        guard let enumerator = FileManager.default.enumerator(
                            at: folder.url,
                            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                            options: [.skipsHiddenFiles, .skipsPackageDescendants]
                        ) else {
                            folderState.isFinished = true
                            folderState.lastVisitedPath = nil
                            folderStates[folder.id] = folderState
                            emitProgress(force: true)
                            continue
                        }

                        let resumePath = folderState.lastVisitedPath
                        var hasReachedResumePoint = resumePath == nil
                        var pendingSupportedFiles: [PendingSupportedFile] = []

                        func flushPendingSupportedFiles() async throws {
                            guard !pendingSupportedFiles.isEmpty else { return }

                            let batch = pendingSupportedFiles
                            pendingSupportedFiles.removeAll(keepingCapacity: true)
                            let metadataSnapshots = try await loadMetadataSnapshots(
                                for: batch,
                                analysisMode: .basic
                            )

                            for item in batch {
                                try Task.checkCancellation()

                                visitedFileCount += 1
                                pendingVisitedSinceLastEmit += 1
                                folderState.lastVisitedPath = item.fileURL.path
                                folderStates[folder.id] = folderState

                                if knownPaths.insert(item.fileURL.path).inserted {
                                    let metadata = metadataSnapshots[item.fileURL.path]
                                        ?? PhotoMetadataSnapshot(capturedAt: item.modifiedAt, cameraModel: nil)

                                    collectedFiles.append(
                                        PhotoFile(
                                            url: item.fileURL,
                                            kind: item.kind,
                                            byteSize: Int64(item.fileSize ?? 0),
                                            modifiedAt: item.modifiedAt,
                                            capturedAt: metadata.capturedAt,
                                            cameraModel: metadata.cameraModel,
                                            pixelWidth: metadata.pixelWidth,
                                            pixelHeight: metadata.pixelHeight,
                                            gpsLatitude: metadata.gpsLatitude,
                                            gpsLongitude: metadata.gpsLongitude,
                                            visualHash: metadata.visualHash,
                                            averageLuminance: metadata.averageLuminance,
                                            averageSaturation: metadata.averageSaturation,
                                            brightPixelRatio: metadata.brightPixelRatio,
                                            darkPixelRatio: metadata.darkPixelRatio,
                                            edgeStrength: metadata.edgeStrength,
                                            detectedFaceCount: metadata.detectedFaceCount,
                                            closedEyeFaceCount: metadata.closedEyeFaceCount,
                                            unclearFaceCount: metadata.unclearFaceCount
                                        )
                                    )

                                    if item.kind == .display, metadata.visualHash != nil {
                                        analyzedDisplayCount += 1
                                    }
                                }

                                emitProgress()
                            }
                        }

                        while let fileURL = enumerator.nextObject() as? URL {
                            try Task.checkCancellation()

                            let values = try? fileURL.resourceValues(
                                forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
                            )

                            guard values?.isRegularFile == true else {
                                continue
                            }

                            if !hasReachedResumePoint {
                                if fileURL.path == resumePath {
                                    hasReachedResumePoint = true
                                }
                                continue
                            }

                            let fileExtension = fileURL.pathExtension

                            guard let kind = PhotoFileKind.kind(forExtension: fileExtension) else {
                                try await flushPendingSupportedFiles()

                                visitedFileCount += 1
                                pendingVisitedSinceLastEmit += 1
                                folderState.lastVisitedPath = fileURL.path
                                folderStates[folder.id] = folderState
                                skippedFileCount += 1
                                skippedFileTypeCounts[normalizedSkippedFileTypeKey(for: fileExtension), default: 0] += 1
                                emitProgress()
                                continue
                            }

                            pendingSupportedFiles.append(
                                PendingSupportedFile(
                                    fileURL: fileURL,
                                    fileSize: values?.fileSize,
                                    modifiedAt: values?.contentModificationDate,
                                    kind: kind
                                )
                            )

                            if pendingSupportedFiles.count >= max(performanceMode.metadataBatchSize, 1) {
                                try await flushPendingSupportedFiles()
                            }
                        }

                        try await flushPendingSupportedFiles()
                        folderState.isFinished = true
                        folderState.lastVisitedPath = nil
                        folderStates[folder.id] = folderState
                        emitProgress(force: true)
                    }

                    currentStage = .analyzing
                    let pendingAnalysisFiles = collectedFiles.filter {
                        $0.kind == .display && $0.visualHash == nil
                    }

                    if !pendingAnalysisFiles.isEmpty {
                        continuation.yield(.progress(makeProgress()))
                    }

                    let analysisBatchSize = max(performanceMode.analysisBatchSize, 1)
                    var nextAnalysisIndex = 0

                    while nextAnalysisIndex < pendingAnalysisFiles.count {
                        try Task.checkCancellation()

                        let batch = Array(
                            pendingAnalysisFiles[nextAnalysisIndex..<min(nextAnalysisIndex + analysisBatchSize, pendingAnalysisFiles.count)]
                        )
                        let metadataSnapshots = try await loadMetadataSnapshots(
                            for: batch.map {
                                PendingSupportedFile(
                                    fileURL: $0.url,
                                    fileSize: Int($0.byteSize),
                                    modifiedAt: $0.modifiedAt,
                                    kind: $0.kind
                                )
                            },
                            analysisMode: .detailed
                        )

                        for file in batch {
                            guard let fileIndex = collectedFiles.firstIndex(where: { $0.url.path == file.url.path }) else {
                                continue
                            }

                            let previousFile = collectedFiles[fileIndex]
                            let snapshot = metadataSnapshots[file.url.path]
                            collectedFiles[fileIndex] = mergedDetailedMetadata(
                                for: previousFile,
                                snapshot: snapshot
                            )
                        }

                        analyzedDisplayCount = min(
                            analyzedDisplayCount + batch.count,
                            collectedFiles.filter { $0.kind == .display }.count
                        )
                        nextAnalysisIndex += batch.count
                        continuation.yield(.progress(makeProgress()))
                    }

                    let result = ScanResult(
                        analyzedDisplayCount: analyzedDisplayCount,
                        bundles: PhotoBundleBuilder.makeBundles(from: collectedFiles),
                        skippedFileCount: skippedFileCount,
                        visitedFileCount: visitedFileCount,
                        importedFileCount: collectedFiles.count,
                        skippedFileTypeCounts: skippedFileTypeCounts,
                        totalDisplayCount: collectedFiles.filter { $0.kind == .display }.count
                    )

                    continuation.yield(.finished(result))
                    continuation.finish()
                } catch is CancellationError {
                    continuation.yield(.progress(makeProgress()))
                    continuation.finish(throwing: CancellationError())
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable _ in
                worker.cancel()
            }
        }
    }
}

private func loadMetadataSnapshots(
    for pendingFiles: [PendingSupportedFile],
    analysisMode: PhotoMetadataAnalysisMode
) async throws -> [String: PhotoMetadataSnapshot] {
    try Task.checkCancellation()

    return await withTaskGroup(of: (String, PhotoMetadataSnapshot).self) { group in
        for item in pendingFiles {
            group.addTask {
                let metadata = PhotoMetadataReader.read(
                    from: item.fileURL,
                    kind: item.kind,
                    fallbackModifiedAt: item.modifiedAt,
                    analysisMode: analysisMode
                )
                return (item.fileURL.path, metadata)
            }
        }

        var snapshots: [String: PhotoMetadataSnapshot] = [:]
        for await (path, snapshot) in group {
            snapshots[path] = snapshot
        }
        return snapshots
    }
}

private func mergedDetailedMetadata(
    for file: PhotoFile,
    snapshot: PhotoMetadataSnapshot?
) -> PhotoFile {
    guard let snapshot else { return file }

    return PhotoFile(
        url: file.url,
        kind: file.kind,
        byteSize: file.byteSize,
        modifiedAt: file.modifiedAt,
        capturedAt: snapshot.capturedAt ?? file.capturedAt,
        cameraModel: snapshot.cameraModel ?? file.cameraModel,
        pixelWidth: snapshot.pixelWidth ?? file.pixelWidth,
        pixelHeight: snapshot.pixelHeight ?? file.pixelHeight,
        gpsLatitude: snapshot.gpsLatitude ?? file.gpsLatitude,
        gpsLongitude: snapshot.gpsLongitude ?? file.gpsLongitude,
        visualHash: snapshot.visualHash ?? file.visualHash,
        averageLuminance: snapshot.averageLuminance ?? file.averageLuminance,
        averageSaturation: snapshot.averageSaturation ?? file.averageSaturation,
        brightPixelRatio: snapshot.brightPixelRatio ?? file.brightPixelRatio,
        darkPixelRatio: snapshot.darkPixelRatio ?? file.darkPixelRatio,
        edgeStrength: snapshot.edgeStrength ?? file.edgeStrength,
        detectedFaceCount: snapshot.detectedFaceCount ?? file.detectedFaceCount,
        closedEyeFaceCount: snapshot.closedEyeFaceCount ?? file.closedEyeFaceCount,
        unclearFaceCount: snapshot.unclearFaceCount ?? file.unclearFaceCount
    )
}

private func deduplicatedFiles(from files: [PhotoFile]) -> [PhotoFile] {
    var seenPaths = Set<String>()

    return files.filter { file in
        seenPaths.insert(file.url.path).inserted
    }
}

private func initialFolderStates(
    for folders: [ScanSourceFolder],
    resumeState: ScanResumeState?
) -> [UUID: ScanFolderState] {
    let resumed = Dictionary(
        uniqueKeysWithValues: (resumeState?.checkpoint.folderStates ?? []).map { ($0.folderID, $0) }
    )

    return Dictionary(uniqueKeysWithValues: folders.map { folder in
        let state = resumed[folder.id] ?? ScanFolderState(
            folderID: folder.id,
            lastVisitedPath: nil,
            isFinished: false
        )
        return (folder.id, state)
    })
}

private func normalizedSkippedFileTypeKey(for fileExtension: String) -> String {
    let normalized = fileExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return normalized.isEmpty ? "__no_extension__" : normalized
}

private enum PhotoBundleBuilder {
    static func makeBundles(from files: [PhotoFile]) -> [PhotoBundle] {
        let grouped = Dictionary(grouping: files) { file in
            "\(file.url.deletingLastPathComponent().path)|\(normalizedStem(file.stem))"
        }

        var bundles = grouped.values.map { files in
            let sortedFiles = files.sorted { lhs, rhs in
                sortIndex(for: lhs.kind) < sortIndex(for: rhs.kind)
            }

            let first = sortedFiles.first
            let title = first?.stem ?? "未命名照片"
            let capturedAt = sortedFiles.compactMap(\.captureReferenceDate).min()
            let cameraModel = sortedFiles.compactMap(\.cameraModel).first
            let groupKey = makeGroupKey(from: sortedFiles, capturedAt: capturedAt, cameraModel: cameraModel)

            return PhotoBundle(
                title: title,
                files: sortedFiles,
                capturedAt: capturedAt,
                cameraModel: cameraModel,
                groupKey: groupKey,
                issues: makeIssues(for: sortedFiles)
            )
        }

        bundles = applyAutomaticGrouping(to: bundles)
        bundles = applyGroupIssues(to: bundles)

        return bundles.sorted { lhs, rhs in
            switch (lhs.capturedAt, rhs.capturedAt) {
            case let (lhsDate?, rhsDate?):
                return lhsDate < rhsDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    private static func makeIssues(for files: [PhotoFile]) -> [CullingIssue] {
        var issues: [CullingIssue] = []
        let hasDisplay = files.contains { $0.kind == .display }
        let hasRaw = files.contains { $0.kind == .raw }

        if hasRaw && !hasDisplay {
            issues.append(
                CullingIssue(
                    kind: .rawOnly,
                    summary: "仅 RAW",
                    detail: "这组暂时没有同名显示图，预览速度可能较慢。",
                    confidence: 0.9
                )
            )
        }

        if let displayFile = preferredDisplayFile(in: files) {
            if let screenshotOrDocumentIssue = screenshotOrDocumentIssue(for: displayFile) {
                issues.append(screenshotOrDocumentIssue)
            }

            if let closedEyesIssue = closedEyesIssue(for: displayFile) {
                issues.append(closedEyesIssue)
            }

            if let unclearFaceIssue = unclearFaceIssue(for: displayFile) {
                issues.append(unclearFaceIssue)
            }

            if let lowResolutionIssue = lowResolutionIssue(for: displayFile) {
                issues.append(lowResolutionIssue)
            }

            if let blurIssue = blurIssue(for: displayFile) {
                issues.append(blurIssue)
            }

            if let exposureIssue = exposureIssue(for: displayFile) {
                issues.append(exposureIssue)
            }
        }

        return issues
    }

    private static func applyAutomaticGrouping(to bundles: [PhotoBundle]) -> [PhotoBundle] {
        guard bundles.count > 1 else { return bundles }

        var updated = bundles
        let originalSeeds = updated.map(\.groupKey)
        var unionFind = UnionFind(count: updated.count)

        let seededGroups = Dictionary(grouping: updated.indices, by: { originalSeeds[$0] })
        for indices in seededGroups.values where indices.count > 1 {
            guard let first = indices.first else { continue }
            for index in indices.dropFirst() {
                unionFind.union(first, index)
            }
        }

        let candidates = updated.indices.compactMap { index -> SimilarityCandidate? in
            guard
                let capturedAt = updated[index].capturedAt,
                let displayFile = preferredDisplayFile(in: updated[index].files),
                let visualHash = displayFile.visualHash
            else {
                return nil
            }

            return SimilarityCandidate(
                index: index,
                capturedAt: capturedAt,
                titlePrefix: normalizedMomentPrefix(updated[index].title),
                visualHash: visualHash,
                aspectRatio: aspectRatio(for: displayFile),
                shorterEdge: displayFile.shorterEdge ?? 0,
                gpsLatitude: displayFile.gpsLatitude,
                gpsLongitude: displayFile.gpsLongitude
            )
        }
        .sorted { $0.capturedAt < $1.capturedAt }

        for currentIndex in candidates.indices {
            let current = candidates[currentIndex]
            var nextIndex = currentIndex + 1

            while nextIndex < candidates.count {
                let next = candidates[nextIndex]
                let timeGap = next.capturedAt.timeIntervalSince(current.capturedAt)

                if timeGap > 180 {
                    break
                }

                if shouldMergeSimilarityCandidate(current, next) {
                    unionFind.union(current.index, next.index)
                }

                nextIndex += 1
            }
        }

        var membersByRoot: [Int: [Int]] = [:]
        for index in updated.indices {
            let root = unionFind.find(index)
            membersByRoot[root, default: []].append(index)
        }
        var canonicalGroupKeys: [Int: String] = [:]

        for (root, members) in membersByRoot {
            canonicalGroupKeys[root] = canonicalGroupKey(
                for: members,
                bundles: updated,
                originalSeeds: originalSeeds
            )
        }

        for index in updated.indices {
            let root = unionFind.find(index)
            let groupKey = canonicalGroupKeys[root] ?? originalSeeds[index]
            updated[index].groupKey = groupKey
            updated[index].recognizedGroupKey = groupKey
        }

        return updated
    }

    private static func applyGroupIssues(to bundles: [PhotoBundle]) -> [PhotoBundle] {
        let grouped = Dictionary(grouping: bundles) { $0.groupKey }
        var updated = bundles

        for index in updated.indices {
            let bundle = updated[index]
            guard let groupMembers = grouped[bundle.groupKey], groupMembers.count > 1 else {
                continue
            }

            let siblingCount = groupMembers.count - 1

            if !updated[index].issues.contains(where: { $0.kind == .duplicateCandidate }) {
                updated[index].issues.append(
                    CullingIssue(
                        kind: .duplicateCandidate,
                        summary: "同组还有 \(siblingCount) 张候选",
                        detail: "同一瞬间里还有 \(siblingCount) 张相近照片，适合直接进擂台快速比较。",
                        confidence: 0.72
                    )
                )
            }

            guard
                let currentDisplay = preferredDisplayFile(in: bundle.files),
                let currentArea = currentDisplay.pixelArea
            else {
                continue
            }

            let scoredGroupMembers = groupMembers.compactMap { member -> (bundle: PhotoBundle, file: PhotoFile, score: Double)? in
                guard let display = preferredDisplayFile(in: member.files) else { return nil }
                return (bundle: member, file: display, score: display.cullingQualityScore)
            }

            if
                let bestMember = scoredGroupMembers.max(by: { $0.score < $1.score }),
                let currentMember = scoredGroupMembers.first(where: { $0.bundle.id == bundle.id }),
                bestMember.bundle.id != bundle.id,
                bestMember.score - currentMember.score > 0.22,
                !updated[index].issues.contains(where: { $0.kind == .lowerQualityInGroup })
            {
                updated[index].issues.append(
                    CullingIssue(
                        kind: .lowerQualityInGroup,
                        summary: "这组里质量偏低",
                        detail: "和同组更好的候选相比，这张在清晰度、尺寸或表情状态上更吃亏，适合优先淘汰。",
                        confidence: min(0.92, max(0.62, 0.58 + (bestMember.score - currentMember.score)))
                    )
                )
            }

            let groupMaxArea = groupMembers.compactMap { member in
                preferredDisplayFile(in: member.files)?.pixelArea
            }.max() ?? currentArea

            guard groupMaxArea > 0 else { continue }

            let currentRatio = Double(currentArea) / Double(groupMaxArea)
            let currentShorterEdge = currentDisplay.shorterEdge ?? 0
            let alreadyHasLowResolutionIssue = updated[index].issues.contains(where: { $0.kind == .lowResolutionCopy })

            if !alreadyHasLowResolutionIssue, currentRatio < 0.55, currentShorterEdge < 1800 {
                updated[index].issues.append(
                    CullingIssue(
                        kind: .lowResolutionCopy,
                        summary: "这张更像低清副本",
                        detail: "同组里还有更高分辨率的版本，这张只有 \(currentDisplay.pixelSizeTitle ?? "较小尺寸")，更像压缩或转存后的副本。",
                        confidence: min(0.95, 0.62 + (0.55 - currentRatio))
                    )
                )
            }
        }

        return updated
    }

    private static func preferredDisplayFile(in files: [PhotoFile]) -> PhotoFile? {
        files.first(where: { $0.kind == .display })
    }

    private static func lowResolutionIssue(for file: PhotoFile) -> CullingIssue? {
        guard let shorterEdge = file.shorterEdge else { return nil }
        guard shorterEdge < 1400 else { return nil }

        return CullingIssue(
            kind: .lowResolutionCopy,
            summary: "分辨率偏低",
            detail: "这张显示图只有 \(file.pixelSizeTitle ?? "较小尺寸")，更像压缩版或社交平台保存回来的副本。",
            confidence: shorterEdge < 1080 ? 0.88 : 0.72
        )
    }

    private static func blurIssue(for file: PhotoFile) -> CullingIssue? {
        guard let edgeStrength = file.edgeStrength else { return nil }
        guard let shorterEdge = file.shorterEdge, shorterEdge >= 1200 else { return nil }
        guard edgeStrength < 0.05 else { return nil }

        let percent = Int((edgeStrength * 100).rounded())
        return CullingIssue(
            kind: .possibleBlur,
            summary: "疑似模糊",
            detail: "这张边缘细节偏少，清晰度指标只有 \(percent)% 左右，可能是虚焦、手抖或压缩过重。",
            confidence: min(0.92, max(0.56, 0.92 - (edgeStrength * 5)))
        )
    }

    private static func exposureIssue(for file: PhotoFile) -> CullingIssue? {
        let brightRatio = file.brightPixelRatio ?? 0
        let darkRatio = file.darkPixelRatio ?? 0
        let averageLuminance = file.averageLuminance ?? 0.5

        if brightRatio > 0.30 || averageLuminance > 0.82 {
            return CullingIssue(
                kind: .exposureRisk,
                summary: "可能过曝",
                detail: "画面里过亮区域偏多，高光占比约 \(Int((brightRatio * 100).rounded()))%，细节可能已经丢掉。",
                confidence: min(0.9, max(0.6, brightRatio + 0.35))
            )
        }

        if darkRatio > 0.42 || averageLuminance < 0.16 {
            return CullingIssue(
                kind: .exposureRisk,
                summary: "可能欠曝",
                detail: "暗部占比约 \(Int((darkRatio * 100).rounded()))%，整体偏暗，主体细节可能不够干净。",
                confidence: min(0.9, max(0.6, darkRatio + 0.28))
            )
        }

        return nil
    }

    private static func screenshotOrDocumentIssue(for file: PhotoFile) -> CullingIssue? {
        let normalizedName = normalizedStem(file.stem)
        let saturation = file.averageSaturation ?? 0.5
        let averageLuminance = file.averageLuminance ?? 0.5
        let edgeStrength = file.edgeStrength ?? 0
        let ratio = aspectRatio(for: file)
        let hasCameraInfo = file.cameraModel?.isEmpty == false

        let screenshotKeywords = ["screenshot", "screen_shot", "screen-shot", "截屏", "截图", "螢幕快照", "屏幕快照"]
        let documentKeywords = ["scan", "扫描", "receipt", "invoice", "bill", "document", "doc", "pdf", "note", "票据", "发票", "单据", "文档"]

        if !hasCameraInfo, screenshotKeywords.contains(where: normalizedName.contains) {
            return CullingIssue(
                kind: .screenshotOrDocument,
                summary: "更像截图",
                detail: "文件名和画面特征都更接近截图，通常不是拍摄原片，可以后面单独清理。",
                confidence: 0.94
            )
        }

        let looksLikeScreenRatio = ratio >= 1.7 || ratio <= 0.62
        let looksLikeScreenshot = !hasCameraInfo && looksLikeScreenRatio && saturation < 0.22 && edgeStrength > 0.07

        if looksLikeScreenshot {
            return CullingIssue(
                kind: .screenshotOrDocument,
                summary: "更像截图",
                detail: "这张没有拍摄设备信息，画面边缘很硬、颜色偏单一，比例也更像屏幕截图。",
                confidence: min(0.9, max(0.62, edgeStrength + 0.45))
            )
        }

        if !hasCameraInfo, documentKeywords.contains(where: normalizedName.contains) {
            return CullingIssue(
                kind: .screenshotOrDocument,
                summary: "更像票据或文档",
                detail: "文件名更像扫描件、票据或文档，通常不属于正式拍摄内容。",
                confidence: 0.9
            )
        }

        let looksLikeDocument = !hasCameraInfo
            && averageLuminance > 0.74
            && saturation < 0.16
            && edgeStrength > 0.055

        if looksLikeDocument {
            return CullingIssue(
                kind: .screenshotOrDocument,
                summary: "更像票据或文档",
                detail: "这张整体偏白、颜色很淡，边缘线条明显，更像票据、表格或扫描文档。",
                confidence: min(0.88, max(0.6, averageLuminance - saturation + 0.1))
            )
        }

        return nil
    }

    private static func closedEyesIssue(for file: PhotoFile) -> CullingIssue? {
        guard let faceCount = file.detectedFaceCount, faceCount > 0 else { return nil }
        guard let closedEyeFaceCount = file.closedEyeFaceCount, closedEyeFaceCount > 0 else { return nil }

        let summary = faceCount > 1 ? "疑似有人闭眼" : "疑似闭眼"
        let detail: String

        if faceCount > 1 {
            detail = "这张一共识别到 \(faceCount) 张脸，其中大约 \(closedEyeFaceCount) 张看起来像闭眼，合照时建议放大复核。"
        } else {
            detail = "这张识别到的人脸眼睛开合偏小，看起来像眨眼或闭眼，建议和同组候选对比一下。"
        }

        return CullingIssue(
            kind: .possibleClosedEyes,
            summary: summary,
            detail: detail,
            confidence: min(0.92, max(0.62, 0.58 + (Double(closedEyeFaceCount) / Double(faceCount))))
        )
    }

    private static func unclearFaceIssue(for file: PhotoFile) -> CullingIssue? {
        guard let faceCount = file.detectedFaceCount, faceCount > 0 else { return nil }
        guard let unclearFaceCount = file.unclearFaceCount, unclearFaceCount > 0 else { return nil }

        let summary = faceCount > 1 ? "有人脸不够清晰" : "主体脸部不清晰"
        let detail: String

        if faceCount > 1 {
            detail = "这张一共识别到 \(faceCount) 张脸，其中大约 \(unclearFaceCount) 张脸的细节偏软，合照时建议重点放大检查。"
        } else {
            detail = "主体脸部边缘细节偏少，看起来不够扎实，可能是轻微虚焦、运动模糊或压缩过重。"
        }

        return CullingIssue(
            kind: .unclearFace,
            summary: summary,
            detail: detail,
            confidence: min(0.9, max(0.6, 0.55 + (Double(unclearFaceCount) / Double(faceCount))))
        )
    }

    private static func aspectRatio(for file: PhotoFile) -> Double {
        guard let width = file.pixelWidth, let height = file.pixelHeight, width > 0, height > 0 else {
            return 1
        }

        return Double(width) / Double(height)
    }

    private static func makeGroupKey(from files: [PhotoFile], capturedAt: Date?, cameraModel: String?) -> String {
        let folder = files.first?.url.deletingLastPathComponent().path ?? "unknown"
        let title = files.first?.stem ?? "unknown"
        let prefix = normalizedMomentPrefix(title)
        let day = capturedAt.map { dayFormatter.string(from: $0) } ?? "unknown-day"
        let device = normalizedStem(cameraModel ?? "unknown-device")
        let location = locationBucketKey(for: files.first(where: { $0.hasGPSLocation }) ?? files.first)
        return "\(folder)|\(day)|\(device)|\(location)|\(prefix)"
    }

    private static func locationBucketKey(for file: PhotoFile?) -> String {
        guard
            let file,
            let latitude = file.gpsLatitude,
            let longitude = file.gpsLongitude
        else {
            return "location-unknown"
        }

        let latBucket = (latitude * 100).rounded() / 100
        let lonBucket = (longitude * 100).rounded() / 100
        return "location|\(latBucket)|\(lonBucket)"
    }

    private static func shouldMergeSimilarityCandidate(
        _ lhs: SimilarityCandidate,
        _ rhs: SimilarityCandidate
    ) -> Bool {
        let timeGap = abs(rhs.capturedAt.timeIntervalSince(lhs.capturedAt))

        if lhs.titlePrefix == rhs.titlePrefix, !lhs.titlePrefix.isEmpty, timeGap <= 90 {
            return true
        }

        let aspectGap = abs(lhs.aspectRatio - rhs.aspectRatio)
        guard aspectGap <= 0.18 else { return false }

        let hashDistance = hammingDistance(lhs.visualHash, rhs.visualHash)
        let isLowResolutionCopy = min(lhs.shorterEdge, rhs.shorterEdge) < 1800
        let threshold: Int

        if let distance = locationDistanceMeters(lhs, rhs), distance <= 120 {
            threshold = isLowResolutionCopy ? 12 : 10
        } else {
            threshold = isLowResolutionCopy ? 10 : 8
        }

        return hashDistance <= threshold
    }

    private static func canonicalGroupKey(
        for members: [Int],
        bundles: [PhotoBundle],
        originalSeeds: [String]
    ) -> String {
        guard members.count > 1 else {
            return originalSeeds[members[0]]
        }

        let representativeIndex = members.min { lhs, rhs in
            let lhsBundle = bundles[lhs]
            let rhsBundle = bundles[rhs]

            switch (lhsBundle.capturedAt, rhsBundle.capturedAt) {
            case let (lhsDate?, rhsDate?):
                if lhsDate != rhsDate {
                    return lhsDate < rhsDate
                }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }

            return lhsBundle.title.localizedStandardCompare(rhsBundle.title) == .orderedAscending
        } ?? members[0]

        let representative = bundles[representativeIndex]
        let displayFile = preferredDisplayFile(in: representative.files)
        let day = representative.capturedAt.map { dayFormatter.string(from: $0) } ?? "unknown-day"
        let title = normalizedMomentPrefix(representative.title)
        let hashPrefix = displayFile?.visualHash.map { String($0, radix: 16).prefix(8) } ?? "nohash"
        return "moment|\(day)|\(title)|\(hashPrefix)"
    }

    private static func normalizedStem(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func normalizedMomentPrefix(_ value: String) -> String {
        let normalized = normalizedStem(value)
        let pattern = #"[-_ ]?\d{1,4}$"#
        return normalized.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }

    private static func sortIndex(for kind: PhotoFileKind) -> Int {
        switch kind {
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

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private struct SimilarityCandidate {
        let index: Int
        let capturedAt: Date
        let titlePrefix: String
        let visualHash: UInt64
        let aspectRatio: Double
        let shorterEdge: Int
        let gpsLatitude: Double?
        let gpsLongitude: Double?
    }

    private struct UnionFind {
        private var parents: [Int]

        init(count: Int) {
            parents = Array(0..<count)
        }

        mutating func find(_ index: Int) -> Int {
            if parents[index] == index {
                return index
            }

            parents[index] = find(parents[index])
            return parents[index]
        }

        mutating func union(_ lhs: Int, _ rhs: Int) {
            let lhsRoot = find(lhs)
            let rhsRoot = find(rhs)
            guard lhsRoot != rhsRoot else { return }
            parents[rhsRoot] = lhsRoot
        }
    }

    private static func hammingDistance(_ lhs: UInt64, _ rhs: UInt64) -> Int {
        (lhs ^ rhs).nonzeroBitCount
    }

    private static func locationDistanceMeters(_ lhs: SimilarityCandidate, _ rhs: SimilarityCandidate) -> Double? {
        guard
            let lhsLatitude = lhs.gpsLatitude,
            let lhsLongitude = lhs.gpsLongitude,
            let rhsLatitude = rhs.gpsLatitude,
            let rhsLongitude = rhs.gpsLongitude
        else {
            return nil
        }

        let earthRadius = 6_371_000.0
        let lhsLatRadians = lhsLatitude * .pi / 180
        let rhsLatRadians = rhsLatitude * .pi / 180
        let latDelta = (rhsLatitude - lhsLatitude) * .pi / 180
        let lonDelta = (rhsLongitude - lhsLongitude) * .pi / 180

        let a = sin(latDelta / 2) * sin(latDelta / 2)
            + cos(lhsLatRadians) * cos(rhsLatRadians) * sin(lonDelta / 2) * sin(lonDelta / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadius * c
    }
}

private struct PhotoMetadataSnapshot {
    var capturedAt: Date?
    var cameraModel: String?
    var pixelWidth: Int?
    var pixelHeight: Int?
    var gpsLatitude: Double?
    var gpsLongitude: Double?
    var visualHash: UInt64?
    var averageLuminance: Double?
    var averageSaturation: Double?
    var brightPixelRatio: Double?
    var darkPixelRatio: Double?
    var edgeStrength: Double?
    var detectedFaceCount: Int?
    var closedEyeFaceCount: Int?
    var unclearFaceCount: Int?

    init(
        capturedAt: Date? = nil,
        cameraModel: String? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        gpsLatitude: Double? = nil,
        gpsLongitude: Double? = nil,
        visualHash: UInt64? = nil,
        averageLuminance: Double? = nil,
        averageSaturation: Double? = nil,
        brightPixelRatio: Double? = nil,
        darkPixelRatio: Double? = nil,
        edgeStrength: Double? = nil,
        detectedFaceCount: Int? = nil,
        closedEyeFaceCount: Int? = nil,
        unclearFaceCount: Int? = nil
    ) {
        self.capturedAt = capturedAt
        self.cameraModel = cameraModel
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.gpsLatitude = gpsLatitude
        self.gpsLongitude = gpsLongitude
        self.visualHash = visualHash
        self.averageLuminance = averageLuminance
        self.averageSaturation = averageSaturation
        self.brightPixelRatio = brightPixelRatio
        self.darkPixelRatio = darkPixelRatio
        self.edgeStrength = edgeStrength
        self.detectedFaceCount = detectedFaceCount
        self.closedEyeFaceCount = closedEyeFaceCount
        self.unclearFaceCount = unclearFaceCount
    }
}

private enum PhotoMetadataAnalysisMode {
    case basic
    case detailed
}

private enum PhotoMetadataReader {
    static func read(
        from url: URL,
        kind: PhotoFileKind,
        fallbackModifiedAt: Date?,
        analysisMode: PhotoMetadataAnalysisMode
    ) -> PhotoMetadataSnapshot {
        guard kind == .display || kind == .raw else {
            return PhotoMetadataSnapshot(
                capturedAt: nil,
                cameraModel: nil,
                pixelWidth: nil,
                pixelHeight: nil,
                gpsLatitude: nil,
                gpsLongitude: nil,
                visualHash: nil,
                averageLuminance: nil,
                averageSaturation: nil,
                brightPixelRatio: nil,
                darkPixelRatio: nil,
                edgeStrength: nil,
                detectedFaceCount: nil,
                closedEyeFaceCount: nil,
                unclearFaceCount: nil
            )
        }

        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else {
            return PhotoMetadataSnapshot(
                capturedAt: nil,
                cameraModel: nil,
                pixelWidth: nil,
                pixelHeight: nil,
                gpsLatitude: nil,
                gpsLongitude: nil,
                visualHash: nil,
                averageLuminance: nil,
                averageSaturation: nil,
                brightPixelRatio: nil,
                darkPixelRatio: nil,
                edgeStrength: nil,
                detectedFaceCount: nil,
                closedEyeFaceCount: nil,
                unclearFaceCount: nil
            )
        }

        let analysis = kind == .display && analysisMode == .detailed ? imageAnalysis(from: source) : nil

        return PhotoMetadataSnapshot(
            capturedAt: captureDate(from: properties) ?? fallbackModifiedAt,
            cameraModel: cameraModel(from: properties),
            pixelWidth: pixelWidth(from: properties),
            pixelHeight: pixelHeight(from: properties),
            gpsLatitude: gpsLatitude(from: properties),
            gpsLongitude: gpsLongitude(from: properties),
            visualHash: analysis?.visualHash,
            averageLuminance: analysis?.averageLuminance,
            averageSaturation: analysis?.averageSaturation,
            brightPixelRatio: analysis?.brightPixelRatio,
            darkPixelRatio: analysis?.darkPixelRatio,
            edgeStrength: analysis?.edgeStrength,
            detectedFaceCount: analysis?.detectedFaceCount,
            closedEyeFaceCount: analysis?.closedEyeFaceCount,
            unclearFaceCount: analysis?.unclearFaceCount
        )
    }

    private static func captureDate(from properties: [CFString: Any]) -> Date? {
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]

        let candidates = [
            exif?[kCGImagePropertyExifDateTimeOriginal] as? String,
            exif?[kCGImagePropertyExifDateTimeDigitized] as? String,
            tiff?[kCGImagePropertyTIFFDateTime] as? String
        ]
        .compactMap { $0 }

        for value in candidates {
            if let date = exifDateFormatter.date(from: value) {
                return date
            }
        }

        return nil
    }

    private static func cameraModel(from properties: [CFString: Any]) -> String? {
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let make = (tiff?[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = (tiff?[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        switch (make?.isEmpty == false ? make : nil, model?.isEmpty == false ? model : nil) {
        case let (make?, model?):
            if model.localizedCaseInsensitiveContains(make) {
                return model
            }
            return "\(make) \(model)"
        case let (_, model?):
            return model
        case let (make?, _):
            return make
        default:
            return nil
        }
    }

    private static func pixelWidth(from properties: [CFString: Any]) -> Int? {
        if let width = properties[kCGImagePropertyPixelWidth] as? Int {
            return width
        }

        if let width = properties[kCGImagePropertyPixelWidth] as? Double {
            return Int(width.rounded())
        }

        return nil
    }

    private static func pixelHeight(from properties: [CFString: Any]) -> Int? {
        if let height = properties[kCGImagePropertyPixelHeight] as? Int {
            return height
        }

        if let height = properties[kCGImagePropertyPixelHeight] as? Double {
            return Int(height.rounded())
        }

        return nil
    }

    private static func gpsLatitude(from properties: [CFString: Any]) -> Double? {
        gpsCoordinate(
            from: properties,
            valueKey: kCGImagePropertyGPSLatitude,
            refKey: kCGImagePropertyGPSLatitudeRef,
            positiveRef: "N"
        )
    }

    private static func gpsLongitude(from properties: [CFString: Any]) -> Double? {
        gpsCoordinate(
            from: properties,
            valueKey: kCGImagePropertyGPSLongitude,
            refKey: kCGImagePropertyGPSLongitudeRef,
            positiveRef: "E"
        )
    }

    private static func gpsCoordinate(
        from properties: [CFString: Any],
        valueKey: CFString,
        refKey: CFString,
        positiveRef: String
    ) -> Double? {
        guard let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] else {
            return nil
        }

        let value: Double?
        if let doubleValue = gps[valueKey] as? Double {
            value = doubleValue
        } else if let intValue = gps[valueKey] as? Int {
            value = Double(intValue)
        } else {
            value = nil
        }

        guard let value else { return nil }
        let ref = (gps[refKey] as? String)?.uppercased()
        return ref == nil || ref == positiveRef ? value : -value
    }

    private static func imageAnalysis(from source: CGImageSource) -> PhotoImageAnalysis? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 160
        ]

        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        return analyze(thumbnail: thumbnail)
    }

    private static func analyze(thumbnail: CGImage) -> PhotoImageAnalysis? {
        let width = thumbnail.width
        let height = thumbnail.height

        guard width > 1, height > 1 else { return nil }

        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard
            let context = CGContext(
                data: &buffer,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return nil
        }

        context.draw(thumbnail, in: CGRect(x: 0, y: 0, width: width, height: height))

        var luminanceTotal = 0.0
        var saturationTotal = 0.0
        var brightPixels = 0
        var darkPixels = 0
        var edgeTotal = 0.0
        var edgeComparisons = 0

        func color(at x: Int, _ y: Int) -> (r: Double, g: Double, b: Double) {
            let offset = (y * width + x) * bytesPerPixel
            let r = Double(buffer[offset]) / 255.0
            let g = Double(buffer[offset + 1]) / 255.0
            let b = Double(buffer[offset + 2]) / 255.0
            return (r, g, b)
        }

        func luminance(at x: Int, _ y: Int) -> Double {
            let color = color(at: x, y)
            let r = color.r
            let g = color.g
            let b = color.b
            return (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
        }

        for y in 0..<height {
            for x in 0..<width {
                let color = color(at: x, y)
                let current = luminance(at: x, y)
                luminanceTotal += current
                saturationTotal += saturation(for: color)

                if current >= 0.92 {
                    brightPixels += 1
                } else if current <= 0.08 {
                    darkPixels += 1
                }

                if x + 1 < width {
                    edgeTotal += abs(current - luminance(at: x + 1, y))
                    edgeComparisons += 1
                }

                if y + 1 < height {
                    edgeTotal += abs(current - luminance(at: x, y + 1))
                    edgeComparisons += 1
                }
            }
        }

        let totalPixels = max(width * height, 1)

        let eyeAnalysis = detectFaceEyeStates(in: thumbnail)

        return PhotoImageAnalysis(
            visualHash: averageHash(for: thumbnail),
            averageLuminance: luminanceTotal / Double(totalPixels),
            averageSaturation: saturationTotal / Double(totalPixels),
            brightPixelRatio: Double(brightPixels) / Double(totalPixels),
            darkPixelRatio: Double(darkPixels) / Double(totalPixels),
            edgeStrength: edgeComparisons > 0 ? edgeTotal / Double(edgeComparisons) : nil,
            detectedFaceCount: eyeAnalysis.faceCount,
            closedEyeFaceCount: eyeAnalysis.closedEyeFaceCount,
            unclearFaceCount: eyeAnalysis.unclearFaceCount
        )
    }

    private static func averageHash(for thumbnail: CGImage) -> UInt64? {
        let targetSize = 8
        let bytesPerPixel = 4
        let bytesPerRow = targetSize * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: targetSize * targetSize * bytesPerPixel)

        guard
            let context = CGContext(
                data: &buffer,
                width: targetSize,
                height: targetSize,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return nil
        }

        context.interpolationQuality = .low
        context.draw(thumbnail, in: CGRect(x: 0, y: 0, width: targetSize, height: targetSize))

        var values: [Double] = []
        values.reserveCapacity(targetSize * targetSize)

        for pixelIndex in 0..<(targetSize * targetSize) {
            let offset = pixelIndex * bytesPerPixel
            let r = Double(buffer[offset]) / 255.0
            let g = Double(buffer[offset + 1]) / 255.0
            let b = Double(buffer[offset + 2]) / 255.0
            values.append((0.2126 * r) + (0.7152 * g) + (0.0722 * b))
        }

        guard !values.isEmpty else { return nil }
        let average = values.reduce(0, +) / Double(values.count)

        var hash: UInt64 = 0
        for (index, value) in values.enumerated() where value >= average {
            hash |= UInt64(1) << UInt64(index)
        }

        return hash
    }

    private static func saturation(for color: (r: Double, g: Double, b: Double)) -> Double {
        let maxValue = max(color.r, color.g, color.b)
        let minValue = min(color.r, color.g, color.b)

        guard maxValue > 0 else { return 0 }
        return (maxValue - minValue) / maxValue
    }

    private static func detectFaceEyeStates(in cgImage: CGImage) -> FaceEyeAnalysis {
        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        do {
            try handler.perform([request])
        } catch {
            return FaceEyeAnalysis(faceCount: 0, closedEyeFaceCount: 0, unclearFaceCount: 0)
        }

        guard let observations = request.results, !observations.isEmpty else {
            return FaceEyeAnalysis(faceCount: 0, closedEyeFaceCount: 0, unclearFaceCount: 0)
        }

        var closedEyeFaceCount = 0
        var unclearFaceCount = 0

        for observation in observations {
            if
                let landmarks = observation.landmarks,
                let leftEye = landmarks.leftEye?.normalizedPoints,
                let rightEye = landmarks.rightEye?.normalizedPoints,
                leftEye.count >= 4,
                rightEye.count >= 4
            {
                let leftOpenRatio = eyeOpenRatio(for: leftEye)
                let rightOpenRatio = eyeOpenRatio(for: rightEye)

                if leftOpenRatio < 0.18 && rightOpenRatio < 0.18 {
                    closedEyeFaceCount += 1
                }
            }

            if let faceSharpness = faceSharpness(in: cgImage, observation: observation), faceSharpness < 0.045 {
                unclearFaceCount += 1
            }
        }

        return FaceEyeAnalysis(
            faceCount: observations.count,
            closedEyeFaceCount: closedEyeFaceCount,
            unclearFaceCount: unclearFaceCount
        )
    }

    private static func eyeOpenRatio(for points: [CGPoint]) -> CGFloat {
        guard !points.isEmpty else { return 1 }

        let xs = points.map(\.x)
        let ys = points.map(\.y)
        let width = (xs.max() ?? 0) - (xs.min() ?? 0)
        let height = (ys.max() ?? 0) - (ys.min() ?? 0)

        guard width > 0 else { return 1 }
        return height / width
    }

    private static func faceSharpness(in cgImage: CGImage, observation: VNFaceObservation) -> Double? {
        let imageRect = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let faceRect = CGRect(
            x: observation.boundingBox.minX * imageRect.width,
            y: (1 - observation.boundingBox.maxY) * imageRect.height,
            width: observation.boundingBox.width * imageRect.width,
            height: observation.boundingBox.height * imageRect.height
        )
        .intersection(imageRect)
        .integral

        guard faceRect.width > 8, faceRect.height > 8 else { return nil }
        guard let faceImage = cgImage.cropping(to: faceRect) else { return nil }

        let width = faceImage.width
        let height = faceImage.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard
            let context = CGContext(
                data: &buffer,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return nil
        }

        context.draw(faceImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        func luminance(at x: Int, _ y: Int) -> Double {
            let offset = (y * width + x) * bytesPerPixel
            let r = Double(buffer[offset]) / 255.0
            let g = Double(buffer[offset + 1]) / 255.0
            let b = Double(buffer[offset + 2]) / 255.0
            return (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
        }

        var total = 0.0
        var comparisons = 0

        for y in 0..<height {
            for x in 0..<width {
                let current = luminance(at: x, y)

                if x + 1 < width {
                    total += abs(current - luminance(at: x + 1, y))
                    comparisons += 1
                }

                if y + 1 < height {
                    total += abs(current - luminance(at: x, y + 1))
                    comparisons += 1
                }
            }
        }

        guard comparisons > 0 else { return nil }
        return total / Double(comparisons)
    }

    private static let exifDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter
    }()
}

private struct PhotoImageAnalysis {
    var visualHash: UInt64?
    var averageLuminance: Double
    var averageSaturation: Double
    var brightPixelRatio: Double
    var darkPixelRatio: Double
    var edgeStrength: Double?
    var detectedFaceCount: Int
    var closedEyeFaceCount: Int
    var unclearFaceCount: Int
}

private struct FaceEyeAnalysis {
    var faceCount: Int
    var closedEyeFaceCount: Int
    var unclearFaceCount: Int
}
