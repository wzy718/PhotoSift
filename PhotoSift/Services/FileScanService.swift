import Foundation

struct ScanResult: Equatable {
    var bundles: [PhotoBundle]
    var skippedFileCount: Int
}

struct FileScanService {
    func scan(folders: [URL]) async throws -> ScanResult {
        try await Task.detached(priority: .userInitiated) {
            var files: [PhotoFile] = []
            var skipped = 0

            for folder in folders {
                try Task.checkCancellation()

                let canAccess = folder.startAccessingSecurityScopedResource()
                defer {
                    if canAccess {
                        folder.stopAccessingSecurityScopedResource()
                    }
                }

                guard let enumerator = FileManager.default.enumerator(
                    at: folder,
                    includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else {
                    continue
                }

                while let fileURL = enumerator.nextObject() as? URL {
                    try Task.checkCancellation()

                    let fileExtension = fileURL.pathExtension
                    guard let kind = PhotoFileKind.kind(forExtension: fileExtension) else {
                        skipped += 1
                        continue
                    }

                    let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey])
                    guard values?.isRegularFile == true else {
                        continue
                    }

                    files.append(
                        PhotoFile(
                            url: fileURL,
                            kind: kind,
                            byteSize: Int64(values?.fileSize ?? 0),
                            modifiedAt: values?.contentModificationDate
                        )
                    )
                }
            }

            return ScanResult(
                bundles: PhotoBundleBuilder.makeBundles(from: files),
                skippedFileCount: skipped
            )
        }.value
    }
}

private enum PhotoBundleBuilder {
    static func makeBundles(from files: [PhotoFile]) -> [PhotoBundle] {
        let grouped = Dictionary(grouping: files) { file in
            "\(file.url.deletingLastPathComponent().path)|\(normalizedStem(file.stem))"
        }

        return grouped.values.map { files in
            let sortedFiles = files.sorted { lhs, rhs in
                sortIndex(for: lhs.kind) < sortIndex(for: rhs.kind)
            }

            let first = sortedFiles.first
            let title = first?.stem ?? "未命名照片"
            let capturedAt = sortedFiles.compactMap(\.modifiedAt).min()
            let groupKey = makeGroupKey(from: sortedFiles, capturedAt: capturedAt)

            return PhotoBundle(
                title: title,
                files: sortedFiles,
                capturedAt: capturedAt,
                groupKey: groupKey,
                issues: makeIssues(for: sortedFiles)
            )
        }
        .sorted { lhs, rhs in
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
        let hasDisplay = files.contains { $0.kind == .display }
        let hasRaw = files.contains { $0.kind == .raw }

        if hasRaw && !hasDisplay {
            return [
                CullingIssue(
                    kind: .rawOnly,
                    summary: "仅 RAW",
                    detail: "这组暂时没有同名显示图，预览速度可能较慢。",
                    confidence: 0.9
                )
            ]
        }

        return []
    }

    private static func makeGroupKey(from files: [PhotoFile], capturedAt: Date?) -> String {
        let folder = files.first?.url.deletingLastPathComponent().path ?? "unknown"
        let title = files.first?.stem ?? "unknown"
        let prefix = normalizedMomentPrefix(title)
        let day = capturedAt.map { dayFormatter.string(from: $0) } ?? "unknown-day"
        return "\(folder)|\(day)|\(prefix)"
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
}
