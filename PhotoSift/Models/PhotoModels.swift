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

struct PhotoFile: Identifiable, Hashable, Codable {
    let id: UUID
    var url: URL
    var kind: PhotoFileKind
    var byteSize: Int64
    var modifiedAt: Date?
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
        id: UUID = UUID(),
        url: URL,
        kind: PhotoFileKind,
        byteSize: Int64 = 0,
        modifiedAt: Date? = nil,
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
        self.id = id
        self.url = url
        self.kind = kind
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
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

    var fileName: String {
        url.lastPathComponent
    }

    var stem: String {
        url.deletingPathExtension().lastPathComponent
    }

    var byteSizeTitle: String {
        ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }

    var captureReferenceDate: Date? {
        capturedAt ?? modifiedAt
    }

    var pixelArea: Int? {
        guard let pixelWidth, let pixelHeight else { return nil }
        return pixelWidth * pixelHeight
    }

    var shorterEdge: Int? {
        guard let pixelWidth, let pixelHeight else { return nil }
        return min(pixelWidth, pixelHeight)
    }

    var pixelSizeTitle: String? {
        guard let pixelWidth, let pixelHeight else { return nil }
        return "\(pixelWidth) × \(pixelHeight)"
    }

    var hasGPSLocation: Bool {
        gpsLatitude != nil && gpsLongitude != nil
    }

    var cullingQualityScore: Double {
        let edgeScore = min(max(edgeStrength ?? 0.02, 0), 0.12) / 0.12

        let areaScore: Double
        if let area = pixelArea {
            areaScore = min(Double(area) / 24_000_000, 1)
        } else {
            areaScore = 0.45
        }

        let exposurePenalty: Double
        if let brightPixelRatio, brightPixelRatio > 0.30 {
            exposurePenalty = min((brightPixelRatio - 0.30) * 1.2, 0.25)
        } else if let darkPixelRatio, darkPixelRatio > 0.42 {
            exposurePenalty = min((darkPixelRatio - 0.42), 0.22)
        } else {
            exposurePenalty = 0
        }

        let closedEyePenalty: Double
        if let detectedFaceCount, detectedFaceCount > 0, let closedEyeFaceCount {
            closedEyePenalty = min(Double(closedEyeFaceCount) / Double(detectedFaceCount), 1) * 0.35
        } else {
            closedEyePenalty = 0
        }

        let unclearFacePenalty: Double
        if let detectedFaceCount, detectedFaceCount > 0, let unclearFaceCount {
            unclearFacePenalty = min(Double(unclearFaceCount) / Double(detectedFaceCount), 1) * 0.28
        } else {
            unclearFacePenalty = 0
        }

        let lowResolutionPenalty = (shorterEdge ?? 1800) < 1400 ? 0.14 : 0

        return (edgeScore * 0.55)
            + (areaScore * 0.45)
            - exposurePenalty
            - closedEyePenalty
            - unclearFacePenalty
            - lowResolutionPenalty
    }

    enum CodingKeys: String, CodingKey {
        case id
        case url
        case kind
        case byteSize
        case modifiedAt
        case capturedAt
        case cameraModel
        case pixelWidth
        case pixelHeight
        case gpsLatitude
        case gpsLongitude
        case visualHash
        case averageLuminance
        case averageSaturation
        case brightPixelRatio
        case darkPixelRatio
        case edgeStrength
        case detectedFaceCount
        case closedEyeFaceCount
        case unclearFaceCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        url = try container.decode(URL.self, forKey: .url)
        kind = try container.decode(PhotoFileKind.self, forKey: .kind)
        byteSize = try container.decodeIfPresent(Int64.self, forKey: .byteSize) ?? 0
        modifiedAt = try container.decodeIfPresent(Date.self, forKey: .modifiedAt)
        capturedAt = try container.decodeIfPresent(Date.self, forKey: .capturedAt)
        cameraModel = try container.decodeIfPresent(String.self, forKey: .cameraModel)
        pixelWidth = try container.decodeIfPresent(Int.self, forKey: .pixelWidth)
        pixelHeight = try container.decodeIfPresent(Int.self, forKey: .pixelHeight)
        gpsLatitude = try container.decodeIfPresent(Double.self, forKey: .gpsLatitude)
        gpsLongitude = try container.decodeIfPresent(Double.self, forKey: .gpsLongitude)
        visualHash = try container.decodeIfPresent(UInt64.self, forKey: .visualHash)
        averageLuminance = try container.decodeIfPresent(Double.self, forKey: .averageLuminance)
        averageSaturation = try container.decodeIfPresent(Double.self, forKey: .averageSaturation)
        brightPixelRatio = try container.decodeIfPresent(Double.self, forKey: .brightPixelRatio)
        darkPixelRatio = try container.decodeIfPresent(Double.self, forKey: .darkPixelRatio)
        edgeStrength = try container.decodeIfPresent(Double.self, forKey: .edgeStrength)
        detectedFaceCount = try container.decodeIfPresent(Int.self, forKey: .detectedFaceCount)
        closedEyeFaceCount = try container.decodeIfPresent(Int.self, forKey: .closedEyeFaceCount)
        unclearFaceCount = try container.decodeIfPresent(Int.self, forKey: .unclearFaceCount)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(url, forKey: .url)
        try container.encode(kind, forKey: .kind)
        try container.encode(byteSize, forKey: .byteSize)
        try container.encodeIfPresent(modifiedAt, forKey: .modifiedAt)
        try container.encodeIfPresent(capturedAt, forKey: .capturedAt)
        try container.encodeIfPresent(cameraModel, forKey: .cameraModel)
        try container.encodeIfPresent(pixelWidth, forKey: .pixelWidth)
        try container.encodeIfPresent(pixelHeight, forKey: .pixelHeight)
        try container.encodeIfPresent(gpsLatitude, forKey: .gpsLatitude)
        try container.encodeIfPresent(gpsLongitude, forKey: .gpsLongitude)
        try container.encodeIfPresent(visualHash, forKey: .visualHash)
        try container.encodeIfPresent(averageLuminance, forKey: .averageLuminance)
        try container.encodeIfPresent(averageSaturation, forKey: .averageSaturation)
        try container.encodeIfPresent(brightPixelRatio, forKey: .brightPixelRatio)
        try container.encodeIfPresent(darkPixelRatio, forKey: .darkPixelRatio)
        try container.encodeIfPresent(edgeStrength, forKey: .edgeStrength)
        try container.encodeIfPresent(detectedFaceCount, forKey: .detectedFaceCount)
        try container.encodeIfPresent(closedEyeFaceCount, forKey: .closedEyeFaceCount)
        try container.encodeIfPresent(unclearFaceCount, forKey: .unclearFaceCount)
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

enum PhotoColorLabel: String, CaseIterable, Codable, Hashable, Identifiable {
    case red
    case yellow
    case green
    case blue
    case purple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .red:
            return "红色"
        case .yellow:
            return "黄色"
        case .green:
            return "绿色"
        case .blue:
            return "蓝色"
        case .purple:
            return "紫色"
        }
    }

    var shortTitle: String {
        "\(title)标"
    }
}

struct CullingIssue: Identifiable, Hashable, Codable {
    enum Kind: String, CaseIterable, Codable, Hashable {
        case possibleBlur
        case possibleClosedEyes
        case unclearFace
        case exposureRisk
        case duplicateCandidate
        case lowerQualityInGroup
        case lowResolutionCopy
        case screenshotOrDocument
        case rawOnly

        var title: String {
            switch self {
            case .possibleBlur:
                return "疑似模糊"
            case .possibleClosedEyes:
                return "疑似闭眼"
            case .unclearFace:
                return "脸部不清晰"
            case .exposureRisk:
                return "曝光风险"
            case .duplicateCandidate:
                return "可能重复"
            case .lowerQualityInGroup:
                return "同组质量较低"
            case .lowResolutionCopy:
                return "低清副本"
            case .screenshotOrDocument:
                return "截图/文档"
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

struct PhotoBundle: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    var files: [PhotoFile]
    var capturedAt: Date?
    var cameraModel: String?
    var recognizedGroupKey: String
    var groupKey: String
    var decision: PhotoDecision
    var rating: Int
    var isFavorite: Bool
    var colorLabel: PhotoColorLabel?
    var isLocked: Bool
    var processedAt: Date?
    var dismissedIssueKinds: Set<CullingIssue.Kind>
    var issues: [CullingIssue]

    init(
        id: UUID = UUID(),
        title: String,
        files: [PhotoFile],
        capturedAt: Date? = nil,
        cameraModel: String? = nil,
        groupKey: String,
        recognizedGroupKey: String? = nil,
        decision: PhotoDecision = .undecided,
        rating: Int = 0,
        isFavorite: Bool = false,
        colorLabel: PhotoColorLabel? = nil,
        isLocked: Bool = false,
        processedAt: Date? = nil,
        dismissedIssueKinds: Set<CullingIssue.Kind> = [],
        issues: [CullingIssue] = []
    ) {
        self.id = id
        self.title = title
        self.files = files
        self.capturedAt = capturedAt
        self.cameraModel = cameraModel ?? files.compactMap(\.cameraModel).first
        self.recognizedGroupKey = recognizedGroupKey ?? groupKey
        self.groupKey = groupKey
        self.decision = decision
        self.rating = rating
        self.isFavorite = isFavorite
        self.colorLabel = colorLabel
        self.isLocked = isLocked
        self.processedAt = processedAt
        self.dismissedIssueKinds = dismissedIssueKinds
        self.issues = issues
    }

    var previewURL: URL? {
        files.first(where: { $0.kind == .display })?.url ?? files.first?.url
    }

    var preferredDisplayFile: PhotoFile? {
        files.first(where: { $0.kind == .display })
    }

    var locationFile: PhotoFile? {
        preferredDisplayFile?.hasGPSLocation == true
            ? preferredDisplayFile
            : files.first(where: \.hasGPSLocation)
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

    var displayCount: Int {
        files.filter { $0.kind == .display }.count
    }

    var sidecarCount: Int {
        files.filter { $0.kind == .sidecar }.count
    }

    var videoCount: Int {
        files.filter { $0.kind == .video }.count
    }

    var dayTitle: String {
        guard let capturedAt else { return "未识别日期" }
        return Self.dayFormatter.string(from: capturedAt)
    }

    var deviceTitle: String {
        cameraModel?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "未识别设备"
    }

    var hasLocation: Bool {
        locationFile != nil
    }

    var locationClusterKey: String {
        guard let locationFile, let latitude = locationFile.gpsLatitude, let longitude = locationFile.gpsLongitude else {
            return "location-unknown"
        }

        let latBucket = (latitude * 100).rounded() / 100
        let lonBucket = (longitude * 100).rounded() / 100
        return "location|\(latBucket)|\(lonBucket)"
    }

    var locationTitle: String {
        guard let locationFile, let latitude = locationFile.gpsLatitude, let longitude = locationFile.gpsLongitude else {
            return "地点未识别"
        }

        return "附近位置 \(Self.coordinateLabel(latitude, positive: "北纬", negative: "南纬")) · \(Self.coordinateLabel(longitude, positive: "东经", negative: "西经"))"
    }

    var timeBucket: PhotoTimeBucket {
        PhotoTimeBucket(date: capturedAt)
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

    var totalByteSize: Int64 {
        files.reduce(0) { $0 + $1.byteSize }
    }

    var totalByteSizeTitle: String {
        ByteCountFormatter.string(fromByteCount: totalByteSize, countStyle: .file)
    }

    var capturedAtTitle: String {
        guard let capturedAt else { return "未识别拍摄时间" }
        return Self.timestampFormatter.string(from: capturedAt)
    }

    var isProcessed: Bool {
        processedAt != nil
    }

    var isProtectedFromTrash: Bool {
        isFavorite || rating >= 5 || isLocked
    }

    var protectionReasons: [String] {
        var reasons: [String] = []

        if isFavorite {
            reasons.append("收藏")
        }

        if rating >= 5 {
            reasons.append("五星")
        }

        if isLocked {
            reasons.append("锁定")
        }

        return reasons
    }

    var trashProtectionSummary: String? {
        let reasons = protectionReasons
        guard !reasons.isEmpty else { return nil }
        return reasons.joined(separator: "、")
    }

    var isManuallyGrouped: Bool {
        groupKey != recognizedGroupKey
    }

    var cullingRecommendationScore: Double {
        let baseScore = preferredDisplayFile?.cullingQualityScore ?? 0.35
        let rawBonus = hasRaw ? 0.03 : 0
        let issuePenalty = issues.reduce(0.0) { total, issue in
            total + issueRecommendationPenalty(for: issue.kind)
        }
        return baseScore + rawBonus - issuePenalty
    }

    private func issueRecommendationPenalty(for kind: CullingIssue.Kind) -> Double {
        switch kind {
        case .possibleBlur:
            return 0.12
        case .possibleClosedEyes:
            return 0.12
        case .unclearFace:
            return 0.10
        case .exposureRisk:
            return 0.08
        case .lowerQualityInGroup:
            return 0.18
        case .lowResolutionCopy:
            return 0.08
        case .screenshotOrDocument:
            return 0.06
        case .duplicateCandidate, .rawOnly:
            return 0
        }
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case files
        case capturedAt
        case cameraModel
        case recognizedGroupKey
        case groupKey
        case decision
        case rating
        case isFavorite
        case colorLabel
        case isLocked
        case processedAt
        case dismissedIssueKinds
        case issues
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "未命名照片"
        files = try container.decodeIfPresent([PhotoFile].self, forKey: .files) ?? []
        capturedAt = try container.decodeIfPresent(Date.self, forKey: .capturedAt)
        cameraModel = try container.decodeIfPresent(String.self, forKey: .cameraModel) ?? files.compactMap(\.cameraModel).first
        let decodedGroupKey = try container.decodeIfPresent(String.self, forKey: .groupKey) ?? "unknown-group"
        recognizedGroupKey = try container.decodeIfPresent(String.self, forKey: .recognizedGroupKey) ?? decodedGroupKey
        groupKey = decodedGroupKey
        decision = try container.decodeIfPresent(PhotoDecision.self, forKey: .decision) ?? .undecided
        rating = try container.decodeIfPresent(Int.self, forKey: .rating) ?? 0
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        colorLabel = try container.decodeIfPresent(PhotoColorLabel.self, forKey: .colorLabel)
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        processedAt = try container.decodeIfPresent(Date.self, forKey: .processedAt)
        dismissedIssueKinds = try container.decodeIfPresent(Set<CullingIssue.Kind>.self, forKey: .dismissedIssueKinds) ?? []
        issues = try container.decodeIfPresent([CullingIssue].self, forKey: .issues) ?? []
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }()

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    private static func coordinateLabel(_ value: Double, positive: String, negative: String) -> String {
        let prefix = value >= 0 ? positive : negative
        return "\(prefix)\(String(format: "%.2f", abs(value)))"
    }
}

enum PhotoTimeBucket: String, CaseIterable, Hashable, Identifiable {
    case earlyMorning
    case morning
    case noon
    case afternoon
    case evening
    case unknown

    var id: String { rawValue }

    init(date: Date?) {
        guard let date else {
            self = .unknown
            return
        }

        let hour = Calendar.current.component(.hour, from: date)

        switch hour {
        case 0..<5:
            self = .earlyMorning
        case 5..<11:
            self = .morning
        case 11..<14:
            self = .noon
        case 14..<18:
            self = .afternoon
        default:
            self = .evening
        }
    }

    var title: String {
        switch self {
        case .earlyMorning:
            return "凌晨"
        case .morning:
            return "上午"
        case .noon:
            return "中午"
        case .afternoon:
            return "下午"
        case .evening:
            return "晚上"
        case .unknown:
            return "时间未识别"
        }
    }

    var sortOrder: Int {
        switch self {
        case .earlyMorning:
            return 0
        case .morning:
            return 1
        case .noon:
            return 2
        case .afternoon:
            return 3
        case .evening:
            return 4
        case .unknown:
            return 5
        }
    }
}

enum ProjectMode: String, CaseIterable, Identifiable, Hashable, Codable {
    case travel
    case photographer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .travel:
            return "旅行整理"
        case .photographer:
            return "摄影师快选"
        }
    }

    var detail: String {
        switch self {
        case .travel:
            return "更适合按天、按设备先粗整理，再统一进删除篮。"
        case .photographer:
            return "更适合同一瞬间和擂台连着用，尽快挑出 keeper。"
        }
    }

    var dashboardTitle: String {
        switch self {
        case .travel:
            return "先按时间线过一遍，再集中删废片。"
        case .photographer:
            return "先折叠相似组，再用擂台快速做决定。"
        }
    }

    var dashboardSubtitle: String {
        switch self {
        case .travel:
            return "适合旅行照片、手机和相机混在一起的整理方式。"
        case .photographer:
            return "适合连拍、活动和项目交付前的快速筛选方式。"
        }
    }
}

enum ScanPerformanceMode: String, CaseIterable, Identifiable, Hashable, Codable {
    case powerSaving
    case balanced
    case highSpeed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .powerSaving:
            return "省电"
        case .balanced:
            return "均衡"
        case .highSpeed:
            return "高速"
        }
    }

    var detail: String {
        switch self {
        case .powerSaving:
            return "一次只处理很少的文件，CPU 占用更低，适合边整理边做别的事。"
        case .balanced:
            return "默认推荐。速度和机器负载更均衡，适合大多数项目。"
        case .highSpeed:
            return "会更积极地并发读取元数据，适合接电源时快速扫完整个项目。"
        }
    }

    var metadataBatchSize: Int {
        switch self {
        case .powerSaving:
            return 1
        case .balanced:
            return 4
        case .highSpeed:
            return 8
        }
    }

    var analysisBatchSize: Int {
        switch self {
        case .powerSaving:
            return 1
        case .balanced:
            return 3
        case .highSpeed:
            return 6
        }
    }

    var progressEmitEveryVisitedFiles: Int {
        switch self {
        case .powerSaving:
            return 20
        case .balanced:
            return 40
        case .highSpeed:
            return 60
        }
    }

    var projectPersistenceMinimumInterval: TimeInterval {
        switch self {
        case .powerSaving:
            return 2.5
        case .balanced:
            return 1.5
        case .highSpeed:
            return 1.0
        }
    }
}

enum ShortcutAction: String, CaseIterable, Identifiable, Hashable, Codable {
    case keep
    case reject
    case compare
    case processed
    case arenaPickLeft
    case arenaPickRight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keep:
            return "保留"
        case .reject:
            return "拒绝"
        case .compare:
            return "加入对比"
        case .processed:
            return "标记已处理"
        case .arenaPickLeft:
            return "擂台选 A"
        case .arenaPickRight:
            return "擂台选 B"
        }
    }

    var defaultKey: String {
        switch self {
        case .keep:
            return "p"
        case .reject:
            return "x"
        case .compare:
            return "c"
        case .processed:
            return "m"
        case .arenaPickLeft:
            return "a"
        case .arenaPickRight:
            return "d"
        }
    }

    static let supportedKeys = Array("abcdefghijklmnopqrstuvwxyz").map { String($0) }
}

enum ThumbnailCacheLocation: String, CaseIterable, Identifiable, Hashable, Codable {
    case appSupport
    case temporaryDirectory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appSupport:
            return "App 本地缓存"
        case .temporaryDirectory:
            return "系统临时目录"
        }
    }

    var detail: String {
        switch self {
        case .appSupport:
            return "更稳定，重开 App 后通常还能继续复用，适合常用项目。"
        case .temporaryDirectory:
            return "更轻量，系统可能会自动清掉，适合临时整理项目。"
        }
    }
}

enum RawDeletionPolicy: String, CaseIterable, Identifiable, Hashable, Codable {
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
    var favoriteBundles: Int
    var processedBundles: Int
    var colorTaggedBundles: Int
    var issueBundleCount: Int
    var issueCount: Int
    var groupedMoments: Int
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
