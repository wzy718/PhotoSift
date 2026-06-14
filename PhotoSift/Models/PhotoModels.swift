import Foundation

enum PhotoFileKind: String, CaseIterable, Codable, Hashable {
    case display
    case raw
    case sidecar
    case video

    var title: String {
        switch self {
        case .display:
            return "显示图"
        case .raw:
            return "RAW"
        case .sidecar:
            return "XMP"
        case .video:
            return "视频"
        }
    }

    static func kind(forExtension fileExtension: String) -> PhotoFileKind? {
        let value = fileExtension.lowercased()

        if ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp"].contains(value) {
            return .display
        }

        if ["cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "dng", "pef", "srw"].contains(value) {
            return .raw
        }

        if value == "xmp" {
            return .sidecar
        }

        if ["mov", "mp4", "m4v"].contains(value) {
            return .video
        }

        return nil
    }
}

struct PhotoFile: Identifiable, Hashable {
    let id: UUID
    var url: URL
    var kind: PhotoFileKind
    var byteSize: Int64
    var modifiedAt: Date?

    init(id: UUID = UUID(), url: URL, kind: PhotoFileKind, byteSize: Int64 = 0, modifiedAt: Date? = nil) {
        self.id = id
        self.url = url
        self.kind = kind
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
    }

    var fileName: String {
        url.lastPathComponent
    }

    var stem: String {
        url.deletingPathExtension().lastPathComponent
    }
}

enum PhotoDecision: String, CaseIterable, Codable, Hashable {
    case undecided
    case keep
    case reject

    var title: String {
        switch self {
        case .undecided:
            return "未决定"
        case .keep:
            return "保留"
        case .reject:
            return "拒绝"
        }
    }

    var systemImage: String {
        switch self {
        case .undecided:
            return "circle"
        case .keep:
            return "checkmark.circle.fill"
        case .reject:
            return "xmark.circle.fill"
        }
    }
}

struct CullingIssue: Identifiable, Hashable {
    enum Kind: String, CaseIterable, Codable, Hashable {
        case possibleBlur
        case possibleClosedEyes
        case exposureRisk
        case duplicateCandidate
        case lowResolutionCopy
        case rawOnly

        var title: String {
            switch self {
            case .possibleBlur:
                return "疑似模糊"
            case .possibleClosedEyes:
                return "疑似闭眼"
            case .exposureRisk:
                return "曝光风险"
            case .duplicateCandidate:
                return "可能重复"
            case .lowResolutionCopy:
                return "低清副本"
            case .rawOnly:
                return "仅 RAW"
            }
        }
    }

    let id: UUID
    var kind: Kind
    var summary: String
    var detail: String
    var confidence: Double

    init(id: UUID = UUID(), kind: Kind, summary: String, detail: String, confidence: Double) {
        self.id = id
        self.kind = kind
        self.summary = summary
        self.detail = detail
        self.confidence = confidence
    }
}

struct PhotoBundle: Identifiable, Hashable {
    let id: UUID
    var title: String
    var files: [PhotoFile]
    var capturedAt: Date?
    var groupKey: String
    var decision: PhotoDecision
    var rating: Int
    var isLocked: Bool
    var issues: [CullingIssue]

    init(
        id: UUID = UUID(),
        title: String,
        files: [PhotoFile],
        capturedAt: Date? = nil,
        groupKey: String,
        decision: PhotoDecision = .undecided,
        rating: Int = 0,
        isLocked: Bool = false,
        issues: [CullingIssue] = []
    ) {
        self.id = id
        self.title = title
        self.files = files
        self.capturedAt = capturedAt
        self.groupKey = groupKey
        self.decision = decision
        self.rating = rating
        self.isLocked = isLocked
        self.issues = issues
    }

    var previewURL: URL? {
        files.first(where: { $0.kind == .display })?.url ?? files.first?.url
    }

    var hasRaw: Bool {
        files.contains { $0.kind == .raw }
    }

    var hasSidecar: Bool {
        files.contains { $0.kind == .sidecar }
    }

    var rawCount: Int {
        files.filter { $0.kind == .raw }.count
    }

    var sidecarCount: Int {
        files.filter { $0.kind == .sidecar }.count
    }

    var dayTitle: String {
        guard let capturedAt else { return "未识别日期" }
        return Self.dayFormatter.string(from: capturedAt)
    }

    var fileSummary: String {
        let displayCount = files.filter { $0.kind == .display }.count
        let parts = [
            displayCount > 0 ? "\(displayCount) 显示图" : nil,
            rawCount > 0 ? "\(rawCount) RAW" : nil,
            sidecarCount > 0 ? "\(sidecarCount) XMP" : nil
        ].compactMap { $0 }

        return parts.isEmpty ? "\(files.count) 个文件" : parts.joined(separator: " · ")
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }()
}

enum RawDeletionPolicy: String, CaseIterable, Identifiable, Hashable {
    case protectRaw
    case deleteLinkedRaw
    case keepSmallJpeg
    case onlyCertainWaste

    var id: String { rawValue }

    var title: String {
        switch self {
        case .protectRaw:
            return "永远保护 RAW"
        case .deleteLinkedRaw:
            return "删除时联动 RAW/XMP"
        case .keepSmallJpeg:
            return "保留小 JPG 回忆"
        case .onlyCertainWaste:
            return "只处理明确废片"
        }
    }

    var detail: String {
        switch self {
        case .protectRaw:
            return "默认策略。拒绝项也不会自动带走 RAW。"
        case .deleteLinkedRaw:
            return "适合清理明确不要的整组照片。"
        case .keepSmallJpeg:
            return "适合旅行整理，减少原片体积。"
        case .onlyCertainWaste:
            return "只对重复、低清副本等高置信项联动。"
        }
    }
}

struct LibraryStats: Equatable {
    var totalBundles: Int
    var rawBundles: Int
    var rejectedBundles: Int
    var keptBundles: Int
    var issueCount: Int
    var groupedMoments: Int
}

