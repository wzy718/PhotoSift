import SwiftUI

struct SettingsView: View {
    @Environment(PhotoLibraryStore.self) private var library

    var body: some View {
        @Bindable var library = library

        Form {
            Section("删除策略") {
                Picker("RAW 处理", selection: $library.rawDeletionPolicy) {
                    ForEach(RawDeletionPolicy.allCases) { policy in
                        Text(policy.title).tag(policy)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(library.rawDeletionPolicy.detail)
                    .foregroundStyle(.secondary)
            }

            Section("废片提示") {
                ForEach(CullingIssue.Kind.allCases, id: \.self) { kind in
                    Toggle(kind.title, isOn: Binding(
                        get: { library.enabledIssueKinds.contains(kind) },
                        set: { isOn in
                            if isOn {
                                library.enabledIssueKinds.insert(kind)
                            } else {
                                library.enabledIssueKinds.remove(kind)
                            }
                        }
                    ))
                }
            }

            Section("当前项目") {
                LabeledContent("照片单元", value: "\(library.stats.totalBundles)")
                LabeledContent("含 RAW", value: "\(library.stats.rawBundles)")
                LabeledContent("删除篮", value: "\(library.stats.rejectedBundles)")
            }
        }
        .formStyle(.grouped)
        .padding(28)
        .navigationTitle("设置")
    }
}

#Preview {
    SettingsView()
        .environment(PhotoLibraryStore.preview)
}

