import Foundation

enum ExportTarget: String, CaseIterable, Identifiable, Hashable, Codable {
    case keepList
    case rejectList
    case copyKeptFiles
    case copyRejectedFiles
    case copyRatedFiles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keepList:
            return "导出保留清单"
        case .rejectList:
            return "导出拒绝清单"
        case .copyKeptFiles:
            return "复制保留照片"
        case .copyRejectedFiles:
            return "复制拒绝照片"
        case .copyRatedFiles:
            return "按星级复制照片"
        }
    }

    var detail: String {
        switch self {
        case .keepList:
            return "导出当前标记为“保留”的照片单元清单，方便交给后期或留档。"
        case .rejectList:
            return "导出当前标记为“拒绝”的照片单元清单，方便复核或归档。"
        case .copyKeptFiles:
            return "把保留照片整组复制出去，会带上 JPG、RAW、XMP 等关联文件。"
        case .copyRejectedFiles:
            return "把拒绝照片整组复制出去，适合单独复查或交给别人确认。"
        case .copyRatedFiles:
            return "把达到指定星级的照片整组复制出去，方便进入后期流程。"
        }
    }

    var usesFileCopy: Bool {
        switch self {
        case .keepList, .rejectList:
            return false
        case .copyKeptFiles, .copyRejectedFiles, .copyRatedFiles:
            return true
        }
    }

    var manifestName: String {
        switch self {
        case .keepList:
            return "保留清单"
        case .rejectList:
            return "拒绝清单"
        case .copyKeptFiles:
            return "保留照片导出"
        case .copyRejectedFiles:
            return "拒绝照片导出"
        case .copyRatedFiles:
            return "星级照片导出"
        }
    }
}

enum ExportFolderLayout: String, CaseIterable, Identifiable, Hashable, Codable {
    case keepOriginalFolders
    case organizeByDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keepOriginalFolders:
            return "保留原目录结构"
        case .organizeByDate:
            return "按日期整理"
        }
    }

    var detail: String {
        switch self {
        case .keepOriginalFolders:
            return "尽量保留原来的文件夹层级，方便回到拍摄项目。"
        case .organizeByDate:
            return "按拍摄日期整理，每组照片放到当天目录里。"
        }
    }
}

struct ExportRequest: Hashable, Codable {
    var target: ExportTarget = .keepList
    var minimumRating: Int = 3
    var folderLayout: ExportFolderLayout = .keepOriginalFolders

    static func recommended(
        for mode: ProjectMode,
        hasRatedSelection: Bool
    ) -> ExportRequest {
        switch mode {
        case .travel:
            return ExportRequest(
                target: .keepList,
                minimumRating: 3,
                folderLayout: .organizeByDate
            )
        case .photographer:
            return ExportRequest(
                target: hasRatedSelection ? .copyRatedFiles : .copyKeptFiles,
                minimumRating: 3,
                folderLayout: .keepOriginalFolders
            )
        }
    }
}

struct ExportPreviewSummary {
    var bundleCount: Int
    var fileCount: Int
    var totalBytes: Int64
    var displayFileCount: Int
    var rawFileCount: Int
    var sidecarFileCount: Int
    var videoFileCount: Int

    var byteSizeTitle: String {
        ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
}

struct ExportFailure: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var bundleTitle: String
    var fileURL: URL
    var reason: String
}

struct ExportResult: Codable {
    var exportFolderURL: URL
    var manifestFileURL: URL
    var exportedBundleCount: Int
    var copiedFileCount: Int
    var displayCopiedFileCount: Int
    var rawCopiedFileCount: Int
    var sidecarCopiedFileCount: Int
    var videoCopiedFileCount: Int
    var failures: [ExportFailure]

    init(
        exportFolderURL: URL,
        manifestFileURL: URL,
        exportedBundleCount: Int,
        copiedFileCount: Int,
        displayCopiedFileCount: Int = 0,
        rawCopiedFileCount: Int = 0,
        sidecarCopiedFileCount: Int = 0,
        videoCopiedFileCount: Int = 0,
        failures: [ExportFailure]
    ) {
        self.exportFolderURL = exportFolderURL
        self.manifestFileURL = manifestFileURL
        self.exportedBundleCount = exportedBundleCount
        self.copiedFileCount = copiedFileCount
        self.displayCopiedFileCount = displayCopiedFileCount
        self.rawCopiedFileCount = rawCopiedFileCount
        self.sidecarCopiedFileCount = sidecarCopiedFileCount
        self.videoCopiedFileCount = videoCopiedFileCount
        self.failures = failures
    }

    enum CodingKeys: String, CodingKey {
        case exportFolderURL
        case manifestFileURL
        case exportedBundleCount
        case copiedFileCount
        case displayCopiedFileCount
        case rawCopiedFileCount
        case sidecarCopiedFileCount
        case videoCopiedFileCount
        case failures
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exportFolderURL = try container.decode(URL.self, forKey: .exportFolderURL)
        manifestFileURL = try container.decode(URL.self, forKey: .manifestFileURL)
        exportedBundleCount = try container.decodeIfPresent(Int.self, forKey: .exportedBundleCount) ?? 0
        copiedFileCount = try container.decodeIfPresent(Int.self, forKey: .copiedFileCount) ?? 0
        displayCopiedFileCount = try container.decodeIfPresent(Int.self, forKey: .displayCopiedFileCount) ?? 0
        rawCopiedFileCount = try container.decodeIfPresent(Int.self, forKey: .rawCopiedFileCount) ?? 0
        sidecarCopiedFileCount = try container.decodeIfPresent(Int.self, forKey: .sidecarCopiedFileCount) ?? 0
        videoCopiedFileCount = try container.decodeIfPresent(Int.self, forKey: .videoCopiedFileCount) ?? 0
        failures = try container.decodeIfPresent([ExportFailure].self, forKey: .failures) ?? []
    }
}

enum ExportRunOutcome {
    case cancelled
    case succeeded(ExportResult)
    case failed(String)
}

struct ExportService {
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func export(
        request: ExportRequest,
        bundles: [PhotoBundle],
        projectFolders: [PersistedProjectFolder],
        destinationFolder: URL
    ) throws -> ExportResult {
        let exportFolderURL = try makeExportFolder(in: destinationFolder, target: request.target)
        let manifestFileURL = exportFolderURL.appendingPathComponent("\(request.target.manifestName).csv")

        try writeManifest(for: bundles, target: request.target, to: manifestFileURL)

        var copiedFileCount = 0
        var displayCopiedFileCount = 0
        var rawCopiedFileCount = 0
        var sidecarCopiedFileCount = 0
        var videoCopiedFileCount = 0
        var failures: [ExportFailure] = []

        if request.target.usesFileCopy {
            let copiedFilesFolderURL = exportFolderURL.appendingPathComponent("文件", isDirectory: true)
            try fileManager.createDirectory(at: copiedFilesFolderURL, withIntermediateDirectories: true, attributes: nil)

            let sortedProjectFolders = projectFolders.sorted { $0.pathHint.count > $1.pathHint.count }

            for bundle in bundles {
                for file in bundle.files {
                    do {
                        guard fileManager.fileExists(atPath: file.url.path) else {
                            failures.append(
                                ExportFailure(
                                    bundleTitle: bundle.title,
                                    fileURL: file.url,
                                    reason: "原文件已经不存在了。"
                                )
                            )
                            continue
                        }

                        let targetURL = try copyDestinationURL(
                            for: file,
                            bundle: bundle,
                            request: request,
                            exportFilesFolder: copiedFilesFolderURL,
                            projectFolders: sortedProjectFolders
                        )
                        try fileManager.createDirectory(
                            at: targetURL.deletingLastPathComponent(),
                            withIntermediateDirectories: true,
                            attributes: nil
                        )

                        let availableURL = availableFileURL(for: targetURL)
                        try fileManager.copyItem(at: file.url, to: availableURL)
                        copiedFileCount += 1

                        switch file.kind {
                        case .display:
                            displayCopiedFileCount += 1
                        case .raw:
                            rawCopiedFileCount += 1
                        case .sidecar:
                            sidecarCopiedFileCount += 1
                        case .video:
                            videoCopiedFileCount += 1
                        }
                    } catch {
                        failures.append(
                            ExportFailure(
                                bundleTitle: bundle.title,
                                fileURL: file.url,
                                reason: error.localizedDescription
                            )
                        )
                    }
                }
            }
        }

        return ExportResult(
            exportFolderURL: exportFolderURL,
            manifestFileURL: manifestFileURL,
            exportedBundleCount: bundles.count,
            copiedFileCount: copiedFileCount,
            displayCopiedFileCount: displayCopiedFileCount,
            rawCopiedFileCount: rawCopiedFileCount,
            sidecarCopiedFileCount: sidecarCopiedFileCount,
            videoCopiedFileCount: videoCopiedFileCount,
            failures: failures
        )
    }

    private func makeExportFolder(in destinationFolder: URL, target: ExportTarget) throws -> URL {
        let folderName = "PhotoSift \(target.manifestName) \(Self.timestampFormatter.string(from: Date()))"
        let folderURL = destinationFolder.appendingPathComponent(folderName, isDirectory: true)
        try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true, attributes: nil)
        return folderURL
    }

    private func writeManifest(for bundles: [PhotoBundle], target: ExportTarget, to url: URL) throws {
        let header = [
            "照片单元",
            "导出类型",
            "当前状态",
            "星级",
            "颜色标签",
            "已锁定",
            "已处理",
            "拍摄时间",
            "拍摄设备",
            "文件数量",
            "文件摘要",
            "风险提示",
            "文件路径"
        ]

        let rows = bundles.map { bundle in
            [
                bundle.title,
                target.title,
                bundle.decision.title,
                "\(bundle.rating)",
                bundle.colorLabel?.title ?? "",
                bundle.isLocked ? "是" : "否",
                bundle.isProcessed ? "是" : "否",
                bundle.capturedAtTitle,
                bundle.deviceTitle,
                "\(bundle.files.count)",
                bundle.fileSummary,
                bundle.issues.map(\.summary).joined(separator: " | "),
                bundle.files.map(\.url.path).joined(separator: " | ")
            ]
        }

        let csv = ([header] + rows)
            .map { row in row.map(Self.csvField).joined(separator: ",") }
            .joined(separator: "\n")

        guard let data = csv.data(using: .utf8) else {
            throw CocoaError(.fileWriteUnknown)
        }

        try data.write(to: url, options: .atomic)
    }

    private func copyDestinationURL(
        for file: PhotoFile,
        bundle: PhotoBundle,
        request: ExportRequest,
        exportFilesFolder: URL,
        projectFolders: [PersistedProjectFolder]
    ) throws -> URL {
        switch request.folderLayout {
        case .keepOriginalFolders:
            if let match = projectFolders.first(where: { Self.isFile(file.url, inside: $0.pathHint) }) {
                let rootURL = URL(fileURLWithPath: match.pathHint, isDirectory: true)
                let relativeURL = file.url.path.removingPrefix(rootURL.path).trimmingLeadingSlash
                return exportFilesFolder
                    .appendingPathComponent(match.displayName, isDirectory: true)
                    .appendingPathComponent(relativeURL)
            }

            return exportFilesFolder
                .appendingPathComponent("未归类", isDirectory: true)
                .appendingPathComponent(bundle.title, isDirectory: true)
                .appendingPathComponent(file.fileName)

        case .organizeByDate:
            let dayFolderName = bundle.capturedAt.map { Self.dayFormatter.string(from: $0) } ?? "未识别日期"
            return exportFilesFolder
                .appendingPathComponent(dayFolderName, isDirectory: true)
                .appendingPathComponent(bundle.title, isDirectory: true)
                .appendingPathComponent(file.fileName)
        }
    }

    private func availableFileURL(for desiredURL: URL) -> URL {
        guard fileManager.fileExists(atPath: desiredURL.path) else {
            return desiredURL
        }

        let baseURL = desiredURL.deletingPathExtension()
        let pathExtension = desiredURL.pathExtension

        for index in 2...10_000 {
            var candidate = baseURL
                .deletingLastPathComponent()
                .appendingPathComponent("\(baseURL.lastPathComponent) \(index)")

            if !pathExtension.isEmpty {
                candidate.appendPathExtension(pathExtension)
            }

            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        return desiredURL
    }

    private static func csvField(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private static func isFile(_ fileURL: URL, inside rootPath: String) -> Bool {
        let root = URL(fileURLWithPath: rootPath).standardizedFileURL.path
        let file = fileURL.standardizedFileURL.path

        return file == root || file.hasPrefix(root + "/")
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private extension String {
    func removingPrefix(_ prefix: String) -> String {
        guard hasPrefix(prefix) else { return self }
        return String(dropFirst(prefix.count))
    }

    var trimmingLeadingSlash: String {
        var value = self
        while value.hasPrefix("/") {
            value.removeFirst()
        }
        return value
    }
}
