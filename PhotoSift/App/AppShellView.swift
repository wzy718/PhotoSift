import SwiftUI

struct AppShellView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var selection: AppTab? = .project

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(AppTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.systemImage)
                        .tag(tab as AppTab?)
                }
            }
            .navigationTitle("PhotoSift")
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .safeAreaInset(edge: .bottom) {
                ScanStatusFooter(state: library.scanState, count: library.bundles.count)
            }
        } detail: {
            Group {
                (selection ?? .project).content()
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        library.presentFolderImporter()
                    } label: {
                        Label("导入", systemImage: "folder.badge.plus")
                    }
                    .disabled(library.scanState.isScanning)

                    Button {
                        library.clearLibrary()
                    } label: {
                        Label("清空", systemImage: "trash")
                    }
                    .disabled(library.bundles.isEmpty || library.scanState.isScanning)
                }
            }
        }
        .frame(minWidth: 1120, minHeight: 720)
    }
}

private struct ScanStatusFooter: View {
    let state: ScanState
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: state.iconName)
                    .foregroundStyle(state.tint)
                Text(state.title)
                    .font(.callout)
                    .lineLimit(1)
            }

            Text("\(count) 个照片单元")
                .font(.caption)
                .foregroundStyle(.secondary)

            if state.isScanning {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}

#Preview {
    AppShellView()
        .environment(PhotoLibraryStore.preview)
}

