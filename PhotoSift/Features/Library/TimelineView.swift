import SwiftUI

struct TimelineView: View {
    @Environment(PhotoLibraryStore.self) private var library

    private var daySections: [TimelineDaySection] {
        buildDaySections().sorted { lhs, rhs in
                (lhs.bundles.first?.capturedAt ?? .distantPast) > (rhs.bundles.first?.capturedAt ?? .distantPast)
            }
    }

    var body: some View {
        Group {
            if library.bundles.isEmpty {
                EmptyLibraryView(
                    title: library.hasActiveProject ? "继续扫描后就能看时间线" : "还没有照片",
                    message: library.hasActiveProject
                        ? "当前项目来源已经记住了。把照片继续扫出来后，这里会按日期、时间段和设备排开。"
                        : "导入文件夹后，这里会按日期、时间段和设备把照片排开。",
                    actionTitle: library.hasActiveProject ? library.scanActionTitle : "导入照片",
                    actionSystemImage: library.hasActiveProject ? "arrow.clockwise" : "folder.badge.plus",
                    action: library.hasActiveProject ? library.rescanCurrentProject : library.presentFolderImporter
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        timelineModeGuide

                        ForEach(daySections) { daySection in
                            VStack(alignment: .leading, spacing: 16) {
                                SectionTitle(
                                    title: daySection.dayTitle,
                                    subtitle: daySectionSubtitle(for: daySection)
                                )

                                ForEach(daySection.timeSections) { timeSection in
                                    VStack(alignment: .leading, spacing: 12) {
                                        TimelineTimeSectionHeader(
                                            title: timeSection.bucket.title,
                                            subtitle: timeSectionSubtitle(for: timeSection)
                                        )

                                        ForEach(timeSection.deviceSections) { deviceSection in
                                            VStack(alignment: .leading, spacing: 10) {
                                                TimelineDeviceSectionHeader(
                                                    title: deviceSection.deviceTitle,
                                                    subtitle: deviceSectionSubtitle(for: deviceSection)
                                                )

                                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 14)], spacing: 14) {
                                                    ForEach(deviceSection.bundles) { bundle in
                                                        PhotoBundleCard(
                                                            bundle: bundle,
                                                            isSelected: library.selectedBundleID == bundle.id,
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
                                }
                            }
                        }
                    }
                    .padding(28)
                }
            }
        }
        .navigationTitle("时间线")
    }

    private var timelineModeGuide: some View {
        ModeGuideBanner(
            title: library.projectMode == .travel ? "先按天粗看，再统一清理" : "时间线更适合补看全局",
            message: library.projectMode == .travel
                ? "这里会把每天的照片拆开排好，适合先筛掉截图、票据、低清副本和明显失误。"
                : "如果你已经在同一瞬间里挑过一轮，这里更适合回来看整体节奏、设备切换和漏网照片。",
            detail: library.projectMode == .travel
                ? "当前共有 \(daySections.count) 天内容，先从最近一天开始看会更顺手。"
                : "摄影师模式下，未决定且带提示的照片会排在每个时间段前面。",
            primaryActionTitle: library.projectMode == .travel ? "打开删除篮" : "打开同一瞬间",
            primaryAction: {
                library.navigateToTab(library.projectMode == .travel ? .trash : .moments)
            },
            secondaryActionTitle: library.projectMode == .travel ? "继续按天看" : (library.canOpenArenaMeaningfully ? "直接进擂台" : nil),
            secondaryAction: library.projectMode == .travel
                ? nil
                : { library.navigateToTab(library.canOpenArenaMeaningfully ? .arena : .moments) }
        )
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

    private func daySectionSubtitle(for section: TimelineDaySection) -> String {
        let parts: [String?] = [
            "\(section.bundles.count) 个照片单元",
            deviceSummary(for: section.bundles),
            locationSummary(for: section.bundles),
            visibleIssueCount(in: section.bundles) > 0 ? "\(visibleIssueCount(in: section.bundles)) 条提示" : nil
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func timeSectionSubtitle(for section: TimelineTimeSection) -> String {
        let parts: [String?] = [
            "\(section.bundles.count) 个照片单元",
            timeRangeTitle(for: section.bundles),
            section.deviceSections.count > 1 ? "\(section.deviceSections.count) 台设备" : deviceSummary(for: section.bundles),
            locationSummary(for: section.bundles),
            visibleIssueCount(in: section.bundles) > 0 ? "\(visibleIssueCount(in: section.bundles)) 条提示" : nil
        ]

        return parts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func deviceSectionSubtitle(for section: TimelineDeviceSection) -> String {
        let parts: [String?] = [
            "\(section.bundles.count) 个照片单元",
            timeRangeTitle(for: section.bundles),
            locationSummary(for: section.bundles),
            visibleIssueCount(in: section.bundles) > 0 ? "\(visibleIssueCount(in: section.bundles)) 条提示" : nil
        ]

        return parts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func visibleIssueCount(in bundles: [PhotoBundle]) -> Int {
        bundles.reduce(0) { $0 + library.visibleIssues(for: $1).count }
    }

    private func buildDaySections() -> [TimelineDaySection] {
        let groupedByDay = Dictionary(grouping: library.bundles, by: \.dayTitle)

        return groupedByDay.map { dayTitle, bundles in
            let sortedBundles = timelineSortedBundles(from: bundles)
            return TimelineDaySection(
                dayTitle: dayTitle,
                bundles: sortedBundles,
                timeSections: buildTimeSections(from: sortedBundles)
            )
        }
    }

    private func buildTimeSections(from bundles: [PhotoBundle]) -> [TimelineTimeSection] {
        let groupedByTime = Dictionary(grouping: bundles, by: \.timeBucket)

        return groupedByTime.map { bucket, sectionBundles in
            let sortedSectionBundles = timelineSortedBundles(from: sectionBundles)
            return TimelineTimeSection(
                bucket: bucket,
                bundles: sortedSectionBundles,
                deviceSections: buildDeviceSections(from: sortedSectionBundles)
            )
        }
        .sorted { lhs, rhs in
            lhs.bucket.sortOrder < rhs.bucket.sortOrder
        }
    }

    private func buildDeviceSections(from bundles: [PhotoBundle]) -> [TimelineDeviceSection] {
        let groupedByDevice = Dictionary(grouping: bundles, by: \.deviceTitle)

        return groupedByDevice.map { deviceTitle, deviceBundles in
            TimelineDeviceSection(
                deviceTitle: deviceTitle,
                bundles: timelineSortedBundles(from: deviceBundles)
            )
        }
        .sorted(by: sortDeviceSections(lhs:rhs:))
    }

    private func timelineSortedBundles(from bundles: [PhotoBundle]) -> [PhotoBundle] {
        switch library.projectMode {
        case .travel:
            return bundles.sortedByCaptureDate()
        case .photographer:
            return bundles.sorted { lhs, rhs in
                let lhsScore = photographerTimelineScore(for: lhs)
                let rhsScore = photographerTimelineScore(for: rhs)

                if lhsScore == rhsScore {
                    return (lhs.capturedAt ?? .distantPast) < (rhs.capturedAt ?? .distantPast)
                }

                return lhsScore > rhsScore
            }
        }
    }

    private func photographerTimelineScore(for bundle: PhotoBundle) -> Int {
        let undecidedWeight = bundle.decision == .undecided ? 100 : 0
        let issueWeight = library.visibleIssues(for: bundle).count * 10
        let rawWeight = bundle.hasRaw ? 4 : 0
        let favoritePenalty = bundle.isFavorite ? -3 : 0
        return undecidedWeight + issueWeight + rawWeight + favoritePenalty
    }

    private func sortDeviceSections(lhs: TimelineDeviceSection, rhs: TimelineDeviceSection) -> Bool {
        let lhsFirstDate = lhs.bundles.compactMap(\.capturedAt).first ?? .distantPast
        let rhsFirstDate = rhs.bundles.compactMap(\.capturedAt).first ?? .distantPast

        if lhsFirstDate != rhsFirstDate {
            switch library.projectMode {
            case .travel:
                return lhsFirstDate < rhsFirstDate
            case .photographer:
                return lhsFirstDate > rhsFirstDate
            }
        }

        return lhs.deviceTitle.localizedStandardCompare(rhs.deviceTitle) == .orderedAscending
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
    let bundles: [PhotoBundle]
    let timeSections: [TimelineTimeSection]
}

private struct TimelineTimeSection: Identifiable {
    var id: String { bucket.rawValue }
    let bucket: PhotoTimeBucket
    let bundles: [PhotoBundle]
    let deviceSections: [TimelineDeviceSection]
}

private struct TimelineDeviceSection: Identifiable {
    var id: String { deviceTitle }
    let deviceTitle: String
    let bundles: [PhotoBundle]
}

private struct TimelineTimeSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)

            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct TimelineDeviceSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "camera")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(title)
                    .font(.callout.weight(.semibold))
            }

            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ModeGuideBanner: View {
    let title: String
    let message: String
    let detail: String
    let primaryActionTitle: String
    let primaryAction: () -> Void
    let secondaryActionTitle: String?
    let secondaryAction: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.semibold))

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("如果发现自动分组不对，或者某条提示其实是误判，右键照片卡片就能直接处理。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button(primaryActionTitle, action: primaryAction)
                    .buttonStyle(.borderedProminent)

                if let secondaryActionTitle, let secondaryAction {
                    Button(secondaryActionTitle, action: secondaryAction)
                        .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private extension Array where Element == PhotoBundle {
    func sortedByCaptureDate() -> [PhotoBundle] {
        sorted { lhs, rhs in
            (lhs.capturedAt ?? .distantPast) < (rhs.capturedAt ?? .distantPast)
        }
    }
}

#Preview {
    TimelineView()
        .environment(PhotoLibraryStore.preview)
}
