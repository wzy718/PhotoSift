import AppKit
import Foundation
import Observation

enum ScanState: Equatable {
    case idle
    case scanning(String)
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
        case .completed:
            return "checkmark.circle.fill"
        case .failed:
            return "exclamationmark.triangle.fill"
        }
    }
}

@MainActor
@Observable
final class PhotoLibraryStore {
    @ObservationIgnored private let scanner: FileScanService

    var bundles: [PhotoBundle]
    var selectedBundleID: PhotoBundle.ID?
    var scanState: ScanState
    var rawDeletionPolicy: RawDeletionPolicy
    var enabledIssueKinds: Set<CullingIssue.Kind>
    var lastError: String?

    init(scanner: FileScanService = FileScanService(), bundles: [PhotoBundle] = []) {
        self.scanner = scanner
        self.bundles = bundles
        self.selectedBundleID = bundles.first?.id
        self.scanState = .idle
        self.rawDeletionPolicy = .protectRaw
        self.enabledIssueKinds = Set(CullingIssue.Kind.allCases)
        self.lastError = nil
    }

    var stats: LibraryStats {
        let groupedMoments = Dictionary(grouping: bundles, by: \.groupKey).filter { $0.value.count > 1 }.count

        return LibraryStats(
            totalBundles: bundles.count,
            rawBundles: bundles.filter(\.hasRaw).count,
            rejectedBundles: rejectedBundles.count,
            keptBundles: bundles.filter { $0.decision == .keep }.count,
            issueCount: bundles.reduce(0) { $0 + $1.issues.count },
            groupedMoments: groupedMoments
        )
    }

    var rejectedBundles: [PhotoBundle] {
        bundles.filter { $0.decision == .reject }
    }

    var momentGroups: [[PhotoBundle]] {
        Dictionary(grouping: bundles, by: \.groupKey)
            .values
            .map { $0.sortedByCaptureDate() }
            .sorted { lhs, rhs in
                (lhs.first?.capturedAt ?? .distantPast) < (rhs.first?.capturedAt ?? .distantPast)
            }
    }

    func presentFolderImporter() {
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

    func importFolders(_ urls: [URL]) {
        guard !urls.isEmpty else { return }

        scanState = .scanning("正在扫描照片")
        lastError = nil

        Task {
            do {
                let result = try await scanner.scan(folders: urls)
                bundles = result.bundles
                selectedBundleID = bundles.first?.id

                if result.bundles.isEmpty {
                    scanState = .completed("没有找到可导入照片")
                } else {
                    scanState = .completed("扫描完成")
                }
            } catch {
                lastError = error.localizedDescription
                scanState = .failed("扫描失败")
            }
        }
    }

    func updateDecision(for id: PhotoBundle.ID, decision: PhotoDecision) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else { return }
        guard !(bundles[index].isLocked && decision == .reject) else { return }
        bundles[index].decision = decision
    }

    func updateRating(for id: PhotoBundle.ID, rating: Int) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else { return }
        bundles[index].rating = max(0, min(5, rating))

        if rating >= 5 {
            bundles[index].isLocked = true
        }
    }

    func toggleLock(for id: PhotoBundle.ID) {
        guard let index = bundles.firstIndex(where: { $0.id == id }) else { return }
        bundles[index].isLocked.toggle()
    }

    func clearLibrary() {
        bundles = []
        selectedBundleID = nil
        scanState = .idle
        lastError = nil
    }

    static var preview: PhotoLibraryStore {
        PhotoLibraryStore(bundles: PhotoBundle.sampleData)
    }
}

private extension Array where Element == PhotoBundle {
    func sortedByCaptureDate() -> [PhotoBundle] {
        sorted { lhs, rhs in
            (lhs.capturedAt ?? .distantPast) < (rhs.capturedAt ?? .distantPast)
        }
    }
}

