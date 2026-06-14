import SwiftUI

struct ReviewTrashView: View {
    @Environment(PhotoLibraryStore.self) private var library

    private var rejected: [PhotoBundle] {
        library.rejectedBundles
    }

    private var rawCount: Int {
        rejected.reduce(0) { $0 + $1.rawCount }
    }

    private var sidecarCount: Int {
        rejected.reduce(0) { $0 + $1.sidecarCount }
    }

    var body: some View {
        Group {
            if rejected.isEmpty {
                EmptyLibraryView(
                    title: "删除篮是空的",
                    message: "先把不要的照片标记为拒绝，再到这里核对会影响哪些文件。",
                    actionTitle: "回到项目",
                    action: library.presentFolderImporter
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        summary

                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(rejected) { bundle in
                                TrashBundleRow(bundle: bundle)
                            }
                        }
                    }
                    .padding(28)
                }
            }
        }
        .navigationTitle("删除篮")
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("删除前核对")
                        .font(.title2.weight(.semibold))
                    Text("当前只生成删除计划。真正移动到废纸篓前，还需要再次确认。")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                } label: {
                    Label("移入废纸篓", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .disabled(true)
                .help("真实删除会在删除日志和撤销流程完成后接入。")
            }

            HStack(spacing: 12) {
                ImpactTile(title: "拒绝照片单元", value: "\(rejected.count)", systemImage: "xmark.circle")
                ImpactTile(title: "涉及 RAW", value: "\(rawCount)", systemImage: "r.square")
                ImpactTile(title: "涉及 XMP", value: "\(sidecarCount)", systemImage: "doc.badge.gearshape")
                ImpactTile(title: "当前策略", value: library.rawDeletionPolicy.title, systemImage: "shield")
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct ImpactTile: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
            Text(value)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct TrashBundleRow: View {
    @Environment(PhotoLibraryStore.self) private var library
    let bundle: PhotoBundle

    var body: some View {
        HStack(spacing: 14) {
            PhotoThumbnailView(url: bundle.previewURL)
                .frame(width: 112, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(bundle.title)
                        .font(.headline)
                    if bundle.hasRaw {
                        Label("RAW 默认保护", systemImage: "shield.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }

                Text(bundle.fileSummary)
                    .foregroundStyle(.secondary)

                Text(bundle.files.map(\.fileName).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                library.updateDecision(for: bundle.id, decision: .undecided)
            } label: {
                Label("移出", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

#Preview {
    ReviewTrashView()
        .environment(PhotoLibraryStore.preview)
}

