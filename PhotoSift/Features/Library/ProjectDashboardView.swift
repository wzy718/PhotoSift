import SwiftUI

struct ProjectDashboardView: View {
    @Environment(PhotoLibraryStore.self) private var library

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                if library.bundles.isEmpty {
                    EmptyLibraryView(
                        title: "导入一个照片文件夹开始",
                        message: "先扫描本地文件，识别 RAW、JPG 和 XMP 的关系，再进入时间线或擂台挑片。",
                        actionTitle: "选择文件夹",
                        action: library.presentFolderImporter
                    )
                    .frame(minHeight: 420)
                } else {
                    statsGrid
                    recentSection
                }
            }
            .padding(28)
        }
        .navigationTitle("项目")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                Text("PhotoSift")
                    .font(.system(size: 34, weight: .bold))
                Text("快速分组、快速挑片、放心删除。")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                library.presentFolderImporter()
            } label: {
                Label("导入照片", systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(library.scanState.isScanning)
        }
        .padding(24)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var statsGrid: some View {
        let stats = library.stats
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

        return LazyVGrid(columns: columns, spacing: 12) {
            StatTile(title: "照片单元", value: "\(stats.totalBundles)", systemImage: "photo.stack")
            StatTile(title: "含 RAW", value: "\(stats.rawBundles)", systemImage: "r.square")
            StatTile(title: "相似组", value: "\(stats.groupedMoments)", systemImage: "rectangle.stack")
            StatTile(title: "删除篮", value: "\(stats.rejectedBundles)", systemImage: "trash")
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "最近导入", subtitle: "先从这里粗看一遍")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                ForEach(library.bundles.prefix(8)) { bundle in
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

private struct StatTile: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
            Text(value)
                .font(.system(size: 30, weight: .bold))
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

#Preview {
    ProjectDashboardView()
        .environment(PhotoLibraryStore.preview)
}

