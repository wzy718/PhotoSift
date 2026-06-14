import SwiftUI

struct TimelineView: View {
    @Environment(PhotoLibraryStore.self) private var library

    private var groups: [(day: String, bundles: [PhotoBundle])] {
        Dictionary(grouping: library.bundles, by: \.dayTitle)
            .map { (day: $0.key, bundles: $0.value.sortedByCaptureDate()) }
            .sorted { lhs, rhs in
                (lhs.bundles.first?.capturedAt ?? .distantPast) < (rhs.bundles.first?.capturedAt ?? .distantPast)
            }
    }

    var body: some View {
        Group {
            if library.bundles.isEmpty {
                EmptyLibraryView(
                    title: "还没有照片",
                    message: "导入文件夹后，这里会按日期整理照片。",
                    actionTitle: "导入照片",
                    action: library.presentFolderImporter
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        ForEach(groups, id: \.day) { group in
                            VStack(alignment: .leading, spacing: 14) {
                                SectionTitle(title: group.day, subtitle: "\(group.bundles.count) 个照片单元")

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 205), spacing: 14)], spacing: 14) {
                                    ForEach(group.bundles) { bundle in
                                        PhotoBundleCard(
                                            bundle: bundle,
                                            onKeep: { library.updateDecision(for: bundle.id, decision: .keep) },
                                            onReject: { library.updateDecision(for: bundle.id, decision: .reject) },
                                            onRate: { library.updateRating(for: bundle.id, rating: $0) }
                                        )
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

