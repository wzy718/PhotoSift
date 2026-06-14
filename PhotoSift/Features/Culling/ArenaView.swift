import SwiftUI

struct ArenaView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var groupIndex = 0

    private var groups: [[PhotoBundle]] {
        library.momentGroups.filter { $0.count > 1 }
    }

    private var activeGroup: [PhotoBundle]? {
        guard !groups.isEmpty else { return nil }
        return groups[min(groupIndex, groups.count - 1)]
    }

    var body: some View {
        Group {
            if let group = activeGroup, group.count >= 2 {
                arena(for: group)
            } else {
                EmptyLibraryView(
                    title: "还没有可对比的照片",
                    message: "同一瞬间里至少需要两张照片，才能进入左右对比。",
                    actionTitle: "导入照片",
                    action: library.presentFolderImporter
                )
            }
        }
        .navigationTitle("擂台")
    }

    private func arena(for group: [PhotoBundle]) -> some View {
        let left = group[0]
        let right = group[1]

        return VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("快速比较")
                        .font(.title2.weight(.semibold))
                    Text("从同一瞬间里先选出更值得保留的一张。")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Stepper("第 \(min(groupIndex + 1, groups.count)) / \(groups.count) 组", value: $groupIndex, in: 0...max(groups.count - 1, 0))
                    .frame(width: 190)
            }

            HStack(spacing: 18) {
                ArenaCandidateView(
                    title: "A",
                    bundle: left,
                    keepAction: {
                        library.updateDecision(for: left.id, decision: .keep)
                        library.updateDecision(for: right.id, decision: .reject)
                    },
                    rejectAction: {
                        library.updateDecision(for: left.id, decision: .reject)
                    }
                )

                ArenaCandidateView(
                    title: "B",
                    bundle: right,
                    keepAction: {
                        library.updateDecision(for: right.id, decision: .keep)
                        library.updateDecision(for: left.id, decision: .reject)
                    },
                    rejectAction: {
                        library.updateDecision(for: right.id, decision: .reject)
                    }
                )
            }

            HStack {
                Button {
                    library.updateDecision(for: left.id, decision: .keep)
                    library.updateDecision(for: right.id, decision: .reject)
                } label: {
                    Label("选 A", systemImage: "a.square")
                }
                .keyboardShortcut("a", modifiers: [])

                Button {
                    library.updateDecision(for: right.id, decision: .keep)
                    library.updateDecision(for: left.id, decision: .reject)
                } label: {
                    Label("选 B", systemImage: "b.square")
                }
                .keyboardShortcut("d", modifiers: [])

                Spacer()

                Button {
                    groupIndex = min(groupIndex + 1, max(groups.count - 1, 0))
                } label: {
                    Label("下一组", systemImage: "arrow.right")
                }
                .disabled(groupIndex >= groups.count - 1)
            }
            .buttonStyle(.bordered)
        }
        .padding(28)
    }
}

private struct ArenaCandidateView: View {
    let title: String
    let bundle: PhotoBundle
    let keepAction: () -> Void
    let rejectAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.title.weight(.bold))
                DecisionBadge(decision: bundle.decision)
                Spacer()
            }

            PhotoThumbnailView(url: bundle.previewURL)
                .aspectRatio(1.35, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(bundle.title)
                    .font(.headline)
                Text(bundle.fileSummary)
                    .foregroundStyle(.secondary)
            }

            if !bundle.issues.isEmpty {
                ForEach(bundle.issues) { issue in
                    IssueBadge(issue: issue)
                }
            }

            HStack {
                Button(action: keepAction) {
                    Label("保留", systemImage: "checkmark.circle")
                }
                .buttonStyle(.borderedProminent)

                Button(action: rejectAction) {
                    Label("拒绝", systemImage: "xmark.circle")
                }
                .buttonStyle(.bordered)
                .disabled(bundle.isLocked)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

#Preview {
    ArenaView()
        .environment(PhotoLibraryStore.preview)
}

