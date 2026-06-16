import SwiftUI

struct TimelineView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var filter: TimelineFilter = .all
    @State private var sortOrder: TimelineSortOrder = .newestFirst
    @State private var thumbnailDensity: Double = 0.45
    @State private var preparedProjectID: UUID?

    private var filteredBundles: [PhotoBundle] {
        timelineSortedBundles(from: library.bundles.filter(matchesFilter))
    }

    private var daySections: [TimelineDaySection] {
        buildDaySections(from: filteredBundles)
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: cardMinimumWidth), spacing: 12)]
    }

    private var cardMinimumWidth: CGFloat {
        150 + (thumbnailDensity * 110)
    }

    private var cardThumbnailHeight: CGFloat {
        max(116, cardMinimumWidth * 0.72)
    }

    private var keptCount: Int {
        library.bundles.filter { $0.decision == .keep }.count
    }

    private var undecidedCount: Int {
        library.bundles.filter { $0.decision == .undecided }.count
    }

    private var issueBundleCount: Int {
        library.bundles.filter { !library.visibleIssues(for: $0).isEmpty }.count
    }

    private var visibleCountSummary: String {
        if filteredBundles.count == library.bundles.count {
            return "当前显示 \(filteredBundles.count) 张"
        }

        return "当前显示 \(filteredBundles.count) / 全部 \(library.bundles.count) 张"
    }

    private var densityTitle: String {
        switch thumbnailDensity {
        case ..<0.25:
            return "更密"
        case ..<0.7:
            return "标准"
        default:
            return "更大"
        }
    }

    var body: some View {
        Group {
            if library.bundles.isEmpty {
                EmptyLibraryView(
                    title: library.hasActiveProject ? "继续扫描后就能看时间线" : "还没有照片",
                    message: library.hasActiveProject
                        ? "当前项目来源已经记住了。继续扫描后，这里会按日期排开，方便你先粗看再做取舍。"
                        : "导入文件夹后，这里会先按日期排开，方便你一屏多看几张，再决定保留还是拒绝。",
                    actionTitle: library.hasActiveProject ? library.scanActionTitle : "导入照片",
                    actionSystemImage: library.hasActiveProject ? "arrow.clockwise" : "folder.badge.plus",
                    action: library.hasActiveProject ? library.rescanCurrentProject : library.presentFolderImporter
                )
            } else {
                VStack(spacing: 0) {
                    timelineControlBar

                    Divider()
                        .padding(.horizontal, 18)

                    if daySections.isEmpty {
                        TimelineFilterEmptyState(
                            title: filter.emptyTitle,
                            message: filter.emptyMessage,
                            resetTitle: "看全部照片"
                        ) {
                            filter = .all
                        }
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 18) {
                                ForEach(daySections) { daySection in
                                    TimelineDayGroup(section: daySection) {
                                        LazyVGrid(columns: gridColumns, spacing: 12) {
                                            ForEach(daySection.bundles) { bundle in
                                                PhotoBundleCard(
                                                    bundle: bundle,
                                                    isSelected: library.selectedBundleID == bundle.id,
                                                    thumbnailHeight: cardThumbnailHeight,
                                                    onSelect: { library.selectBundle(bundle.id) },
                                                    onKeep: { library.updateDecision(for: bundle.id, decision: .keep) },
                                                    onReject: { library.updateDecision(for: bundle.id, decision: .reject) },
                                                    onRate: { library.updateRating(for: bundle.id, rating: $0) }
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(18)
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    TimelineStatusBar(
                        visibleCountSummary: visibleCountSummary,
                        keptCount: keptCount,
                        undecidedCount: undecidedCount,
                        issueBundleCount: issueBundleCount
                    )
                }
            }
        }
        .navigationTitle("时间线")
        .onAppear {
            syncSelectionToVisibleTimelineIfNeeded()
        }
        .onChange(of: library.currentProjectID) {
            preparedProjectID = nil
            syncSelectionToVisibleTimelineIfNeeded()
        }
        .onChange(of: library.bundles.count) {
            syncSelectionToVisibleTimelineIfNeeded()
        }
        .onChange(of: filter) {
            syncSelectionToVisibleTimelineIfNeeded()
        }
    }

    private var timelineControlBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TimelineFilter.allCases) { currentFilter in
                        TimelineFilterChip(
                            title: currentFilter.title,
                            count: bundleCount(for: currentFilter),
                            isSelected: filter == currentFilter
                        ) {
                            filter = currentFilter
                        }
                    }
                }
            }

            HStack(alignment: .center, spacing: 16) {
                Picker("排序", selection: $sortOrder) {
                    ForEach(TimelineSortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 134)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("缩略图大小")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(densityTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $thumbnailDensity, in: 0...1)
                        .frame(maxWidth: 220)
                }

                Spacer(minLength: 12)

                Button {
                    library.toggleInspectorVisibility()
                } label: {
                    Label(library.isInspectorVisible ? "收起信息" : "信息", systemImage: "sidebar.right")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("i", modifiers: [])
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private func matchesFilter(_ bundle: PhotoBundle) -> Bool {
        switch filter {
        case .all:
            return true
        case .undecided:
            return bundle.decision == .undecided
        case .keep:
            return bundle.decision == .keep
        case .reject:
            return bundle.decision == .reject
        case .issues:
            return !library.visibleIssues(for: bundle).isEmpty
        }
    }

    private func bundleCount(for filter: TimelineFilter) -> Int {
        library.bundles.filter {
            switch filter {
            case .all:
                return true
            case .undecided:
                return $0.decision == .undecided
            case .keep:
                return $0.decision == .keep
            case .reject:
                return $0.decision == .reject
            case .issues:
                return !library.visibleIssues(for: $0).isEmpty
            }
        }.count
    }

    private func syncSelectionToVisibleTimelineIfNeeded() {
        guard !library.bundles.isEmpty else {
            preparedProjectID = nil
            library.selectBundle(nil)
            return
        }

        guard let firstVisibleID = daySections.first?.bundles.first?.id else {
            library.selectBundle(nil)
            return
        }

        let isNewProjectContext = preparedProjectID != library.currentProjectID
        let visibleIDs = Set(filteredBundles.map(\.id))

        if isNewProjectContext {
            preparedProjectID = library.currentProjectID
            if library.selectedBundleID != firstVisibleID {
                library.selectBundle(firstVisibleID)
            }
            return
        }

        if let selectedBundleID = library.selectedBundleID, visibleIDs.contains(selectedBundleID) {
            return
        }

        library.selectBundle(firstVisibleID)
    }

    private func deviceSummary(for bundles: [PhotoBundle]) -> String {
        let knownDevices = bundles.compactMap { bundle in
            bundle.cameraModel?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }

        let distinctDevices = Array(NSOrderedSet(array: knownDevices)) as? [String] ?? []

        guard let first = distinctDevices.first else {
            return "设备未识别"
        }

        if distinctDevices.count == 1 {
            return first
        }

        return "\(first) 等 \(distinctDevices.count) 台设备"
    }

    private func locationSummary(for bundles: [PhotoBundle]) -> String? {
        let knownLocations = Array(NSOrderedSet(array: bundles.filter(\.hasLocation).map(\.locationTitle))) as? [String] ?? []

        guard let first = knownLocations.first else {
            return nil
        }

        if knownLocations.count == 1 {
            return first
        }

        return "\(first) 等 \(knownLocations.count) 个位置"
    }

    private func timeRangeTitle(for bundles: [PhotoBundle]) -> String {
        let times = bundles.compactMap(\.capturedAt).sorted()
        guard let first = times.first else { return "" }
        guard let last = times.last else { return "" }

        let firstTitle = Self.timeFormatter.string(from: first)
        let lastTitle = Self.timeFormatter.string(from: last)

        if firstTitle == lastTitle {
            return firstTitle
        }

        return "\(firstTitle)-\(lastTitle)"
    }

    private func bucketSummary(for bundles: [PhotoBundle]) -> String {
        let groupedByBucket = Dictionary(grouping: bundles, by: \.timeBucket)
        let segments = groupedByBucket.keys
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { bucket -> String? in
                guard let bucketBundles = groupedByBucket[bucket] else { return nil }
                let range = timeRangeTitle(for: bucketBundles)

                if range.isEmpty {
                    return bucket.title
                }

                return "\(bucket.title) \(range)"
            }

        return segments.joined(separator: " · ")
    }

    private func daySectionSummary(for bundles: [PhotoBundle]) -> String {
        let issueCount = visibleIssueCount(in: bundles)
        let parts: [String?] = [
            "\(bundles.count) 张",
            deviceSummary(for: bundles),
            locationSummary(for: bundles),
            issueCount > 0 ? "\(issueCount) 张带提示" : nil
        ]

        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func visibleIssueCount(in bundles: [PhotoBundle]) -> Int {
        bundles.filter { !library.visibleIssues(for: $0).isEmpty }.count
    }

    private func buildDaySections(from bundles: [PhotoBundle]) -> [TimelineDaySection] {
        let groupedByDay = Dictionary(grouping: bundles, by: \.dayTitle)

        return groupedByDay.map { dayTitle, dayBundles in
            let sortedBundles = timeSortedBundles(from: dayBundles)
            return TimelineDaySection(
                dayTitle: dayTitle,
                dayDate: sortedBundles.compactMap(\.capturedAt).first,
                bundles: sortedBundles,
                summaryLine: daySectionSummary(for: sortedBundles),
                timeSummary: bucketSummary(for: sortedBundles)
            )
        }
        .sorted { lhs, rhs in
            switch (lhs.dayDate, rhs.dayDate) {
            case let (lhsDate?, rhsDate?):
                if lhsDate == rhsDate {
                    return lhs.dayTitle.localizedStandardCompare(rhs.dayTitle) == .orderedAscending
                }
                switch sortOrder {
                case .newestFirst:
                    return lhsDate > rhsDate
                case .oldestFirst:
                    return lhsDate < rhsDate
                }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.dayTitle.localizedStandardCompare(rhs.dayTitle) == .orderedAscending
            }
        }
    }

    private func timelineSortedBundles(from bundles: [PhotoBundle]) -> [PhotoBundle] {
        timeSortedBundles(from: bundles)
    }

    private func timeSortedBundles(from bundles: [PhotoBundle]) -> [PhotoBundle] {
        bundles.sorted { lhs, rhs in
            switch (lhs.capturedAt, rhs.capturedAt) {
            case let (lhsDate?, rhsDate?):
                if lhsDate == rhsDate {
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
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

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

private struct TimelineDaySection: Identifiable {
    var id: String { dayTitle }
    let dayTitle: String
    let dayDate: Date?
    let bundles: [PhotoBundle]
    let summaryLine: String
    let timeSummary: String
}

private enum TimelineFilter: String, CaseIterable, Identifiable {
    case all
    case undecided
    case keep
    case reject
    case issues

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return "全部"
        case .undecided:
            return "未决定"
        case .keep:
            return "保留"
        case .reject:
            return "拒绝"
        case .issues:
            return "有提示"
        }
    }

    var emptyTitle: String {
        switch self {
        case .all:
            return "这里暂时还没有照片。"
        case .undecided:
            return "现在没有未决定的照片了。"
        case .keep:
            return "现在还没有标成保留的照片。"
        case .reject:
            return "现在还没有放进删除篮的照片。"
        case .issues:
            return "现在没有带提示的照片。"
        }
    }

    var emptyMessage: String {
        switch self {
        case .all:
            return "可以先导入照片，或者继续扫描当前项目。"
        case .undecided:
            return "可以切回全部照片，或者去看保留和拒绝结果。"
        case .keep:
            return "按 P 保留，或者先从未决定照片开始过一遍。"
        case .reject:
            return "按 X 或 Delete 才会把照片放进删除篮。"
        case .issues:
            return "可以切回全部照片，或者去同一瞬间里继续筛。"
        }
    }
}

private enum TimelineSortOrder: String, CaseIterable, Identifiable {
    case newestFirst
    case oldestFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newestFirst:
            return "最近在前"
        case .oldestFirst:
            return "最早在前"
        }
    }
}

private struct TimelineFilterChip: View {
    let title: String
    let count: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text("\(count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? .white.opacity(0.88) : .secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(backgroundColor, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(borderColor, lineWidth: isSelected ? 0 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private var backgroundColor: Color {
        isSelected ? .accentColor : Color(nsColor: .controlBackgroundColor)
    }

    private var borderColor: Color {
        Color(nsColor: .separatorColor).opacity(0.5)
    }
}

private struct TimelineDayGroup<Content: View>: View {
    let section: TimelineDaySection
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(section.dayTitle)
                    .font(.title3.weight(.semibold))

                Text(section.summaryLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if !section.timeSummary.isEmpty {
                    Text(section.timeSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            content
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.separator.opacity(0.35), lineWidth: 1)
        }
    }
}

private struct TimelineFilterEmptyState: View {
    let title: String
    let message: String
    let resetTitle: String
    let resetAction: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.title3.weight(.semibold))

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Button(resetTitle, action: resetAction)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

private struct TimelineStatusBar: View {
    let visibleCountSummary: String
    let keptCount: Int
    let undecidedCount: Int
    let issueBundleCount: Int

    var body: some View {
        HStack(spacing: 12) {
            Text(visibleCountSummary)
            Text("已选 \(keptCount) 张")
            Text("未决定 \(undecidedCount) 张")

            if issueBundleCount > 0 {
                Text("有提示 \(issueBundleCount) 张")
            }

            Spacer(minLength: 12)

            Text("P 保留")
            Text("X 拒绝")
            Text("1-5 星")
            Text("Space 大图")
            Text("C 对比")
            Text("I 信息")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

#Preview {
    TimelineView()
        .environment(PhotoLibraryStore.preview)
}
