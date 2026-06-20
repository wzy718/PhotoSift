import SwiftUI

struct SettingsView: View {
    @Environment(PhotoLibraryStore.self) private var library

    var body: some View {
        Form {
            Section("工作模式") {
                Picker("新项目默认方式", selection: Binding(
                    get: { library.defaultProjectMode },
                    set: { library.updateDefaultProjectMode($0) }
                )) {
                    ForEach(ProjectMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(library.defaultProjectMode.detail)
                    .foregroundStyle(.secondary)

                Text("这里只影响你之后新导入的项目，不会改掉当前正在整理的项目。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                LabeledContent("当前项目方式", value: library.projectMode.title)

                Text("如果想切换眼前这个项目的整理方式，到“项目”页顶部直接切。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("模式联动建议") {
                if library.hasActiveProject {
                    ModeLinkedRecommendationCard(
                        title: "当前删除建议",
                        detail: library.recommendedRawDeletionPolicy.detail,
                        footnote: "当前项目模式：\(library.projectMode.title)；当前实际策略：\(library.rawDeletionPolicy.title)。",
                        actionTitle: "套用推荐删除策略",
                        action: { library.updateRawDeletionPolicy(library.recommendedRawDeletionPolicy) }
                    )

                    ModeLinkedRecommendationCard(
                        title: "当前导出建议",
                        detail: library.recommendedExportSummaryText,
                        footnote: "这只影响你这次打开导出弹窗时的默认建议，不会直接导出。",
                        actionTitle: "打开导出设置",
                        action: { library.presentExportSheet() }
                    )

                    Text("这些只是当前模式下更顺手的默认建议，不会偷偷改掉你已经做过的标记和筛选结果。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("先导入一个项目，这里才会根据当前项目的整理方式，给出删图和导出的建议。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Section("预览") {
                LabeledContent("滚轮缩放速度", value: library.previewScrollZoomSpeedTitle)

                Slider(
                    value: Binding(
                        get: { library.previewScrollZoomSpeed },
                        set: { library.updatePreviewScrollZoomSpeed($0) }
                    ),
                    in: PhotoLibraryStore.previewScrollZoomSpeedRange,
                    step: 0.25
                ) {
                    Text("滚轮缩放速度")
                } minimumValueLabel: {
                    Text("慢")
                } maximumValueLabel: {
                    Text("快")
                }

                Text("只影响预览大图里的鼠标滚轮缩放，触控板双指缩放不受影响。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("恢复默认缩放速度") {
                    library.updatePreviewScrollZoomSpeed(PhotoLibraryStore.defaultPreviewScrollZoomSpeed)
                }
            }

            Section("扫描") {
                Picker("扫描强度", selection: Binding(
                    get: { library.scanPerformanceMode },
                    set: { library.updateScanPerformanceMode($0) }
                )) {
                    ForEach(ScanPerformanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(library.scanPerformanceMode.detail)
                    .foregroundStyle(.secondary)

                Picker("缩略图缓存位置", selection: Binding(
                    get: { library.thumbnailCacheLocation },
                    set: { library.updateThumbnailCacheLocation($0) }
                )) {
                    ForEach(ThumbnailCacheLocation.allCases) { location in
                        Text(location.title).tag(location)
                    }
                }

                Text(library.thumbnailCacheLocation.detail)
                    .foregroundStyle(.secondary)

                LabeledContent("当前缓存目录", value: library.thumbnailCachePathHint)

                Button {
                    library.clearThumbnailCache()
                } label: {
                    Label("清空缩略图缓存", systemImage: "trash")
                }
            }

            Section("快捷键") {
                Text("1.0 先开放常用字母键。固定键暂时不改：← / → 切换照片，Space 预览，Delete 放入删除篮，1-5 星，0 清空星级。")
                    .foregroundStyle(.secondary)

                ForEach(library.customizableShortcutActions) { action in
                    LabeledContent(action.title) {
                        Picker(action.title, selection: Binding(
                            get: { library.shortcutKey(for: action) },
                            set: { library.updateShortcutKey($0, for: action) }
                        )) {
                            ForEach(ShortcutAction.supportedKeys, id: \.self) { key in
                                Text(key.uppercased()).tag(key)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 96)
                    }
                }

                Text("如果你选中了已经被别的动作占用的字母，系统会自动互换，不会留下冲突。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("恢复默认快捷键") {
                    library.resetShortcutBindings()
                }
            }

            Section("删除策略") {
                if library.hasActiveProject {
                    Picker("RAW 处理", selection: Binding(
                        get: { library.rawDeletionPolicy },
                        set: { library.updateRawDeletionPolicy($0) }
                    )) {
                        ForEach(RawDeletionPolicy.allCases) { policy in
                            Text(policy.title).tag(policy)
                        }
                    }
                    .pickerStyle(.radioGroup)

                    Text(library.rawDeletionPolicy.detail)
                        .foregroundStyle(.secondary)

                    Toggle("额外保存日志文件", isOn: Binding(
                        get: { library.savesTrashLog },
                        set: { library.updateSavesTrashLog($0) }
                    ))

                    Text(library.savesTrashLog
                        ? "每次移入废纸篓都会把清单额外写成日志文件，方便长期回看这次动了哪些文件。"
                        : "关闭后不会继续累计外部删除日志，但当前项目仍会记住最近一次清理，方便继续撤销和回看。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("这里管的是当前项目的删图策略。先导入项目，再决定要不要保护 RAW、要不要额外生成日志文件。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Section("废片提示") {
                if library.hasActiveProject {
                    ForEach(CullingIssue.Kind.allCases, id: \.self) { kind in
                        Toggle(kind.title, isOn: Binding(
                            get: { library.enabledIssueKinds.contains(kind) },
                            set: { library.setIssueKind(kind, isEnabled: $0) }
                        ))
                    }

                    Text("关闭后，这类提示会从网格、详情栏和删除判断里一起隐藏。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("先导入项目，这里才会显示当前项目启用中的废片提示。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Section("当前项目") {
                if library.hasActiveProject {
                    LabeledContent("照片单元", value: "\(library.stats.totalBundles)")
                    LabeledContent("已扫文件", value: "\(library.visitedFileCount)")
                    LabeledContent("识别文件", value: "\(library.importedFileCount)")
                    LabeledContent("含 RAW", value: "\(library.stats.rawBundles)")
                    LabeledContent("带提示照片", value: "\(library.stats.issueBundleCount)")
                    LabeledContent("提示总数", value: "\(library.stats.issueCount)")
                    LabeledContent("删除篮", value: "\(library.stats.rejectedBundles)")
                    LabeledContent("已收藏", value: "\(library.stats.favoriteBundles)")
                    LabeledContent("已处理", value: "\(library.stats.processedBundles)")
                    LabeledContent("带颜色标记", value: "\(library.stats.colorTaggedBundles)")
                    LabeledContent("跳过文件", value: "\(library.skippedFileCount)")
                    LabeledContent("来源文件夹", value: library.currentProjectSummary)
                    LabeledContent("在线来源", value: "\(library.availableProjectFolderCount)")
                    LabeledContent("离线来源", value: "\(library.unavailableProjectFolderCount)")

                    if library.hasUnavailableProjectFolders {
                        Text(library.projectSourceAvailabilitySummary)
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        if library.canRepairUnavailableProjectFolders {
                            Button {
                                library.repairUnavailableProjectFolders()
                            } label: {
                                Label("重新连接离线来源", systemImage: "externaldrive.badge.plus")
                            }
                        }
                    }
                } else {
                    Text("还没有打开项目。导入照片后，这里会显示当前项目的体量、来源状态和删图准备情况。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(28)
        .navigationTitle("设置")
    }
}

private struct ModeLinkedRecommendationCard: View {
    let title: String
    let detail: String
    let footnote: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
        }
        .padding(.vertical, 6)
    }
}

#Preview {
    SettingsView()
        .environment(PhotoLibraryStore.preview)
}
