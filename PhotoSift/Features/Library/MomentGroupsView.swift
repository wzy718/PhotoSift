import SwiftUI

struct MomentGroupsView: View {
    @Environment(PhotoLibraryStore.self) private var library

    private var groups: [[PhotoBundle]] {
        library.momentGroups.filter { $0.count > 1 }
    }

    var body: some View {
        Group {
            if groups.isEmpty {
                EmptyLibraryView(
                    title: "还没有可折叠的相似组",
                    message: "导入连拍或同角度照片后，这里会把它们放在同一组里。",
                    actionTitle: "导入照片",
                    action: library.presentFolderImporter
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(groups, id: \.self) { group in
                            MomentGroupRow(group: group)
                        }
                    }
                    .padding(28)
                }
            }
        }
        .navigationTitle("同一瞬间")
    }
}

private struct MomentGroupRow: View {
    @Environment(PhotoLibraryStore.self) private var library
    let group: [PhotoBundle]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.first?.title ?? "相似组")
                        .font(.headline)
                    Text("\(group.count) 张候选 · \(group.filter(\.hasRaw).count) 张含 RAW")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    if let first = group.first {
                        library.updateDecision(for: first.id, decision: .keep)
                    }
                } label: {
                    Label("保留第一张", systemImage: "checkmark.circle")
                }
                .buttonStyle(.bordered)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(group) { bundle in
                        PhotoBundleCard(
                            bundle: bundle,
                            onKeep: { library.updateDecision(for: bundle.id, decision: .keep) },
                            onReject: { library.updateDecision(for: bundle.id, decision: .reject) },
                            onRate: { library.updateRating(for: bundle.id, rating: $0) }
                        )
                        .frame(width: 220)
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

#Preview {
    MomentGroupsView()
        .environment(PhotoLibraryStore.preview)
}

