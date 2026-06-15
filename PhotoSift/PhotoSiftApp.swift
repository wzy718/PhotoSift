import SwiftUI

@main
struct PhotoSiftApp: App {
    @State private var library = PhotoLibraryStore()

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environment(library)
                .task {
                    library.restoreLastProjectIfNeeded()
                }
        }
        .commands {
            CommandMenu("项目") {
                Button("导入文件夹...") {
                    library.presentFolderImporter()
                }
                .disabled(library.scanState.isScanning)

                Button("关闭当前项目") {
                    library.closeCurrentProject()
                }
                .disabled(!library.canCloseCurrentProject)

                Divider()

                if library.recentProjects.isEmpty {
                    Button("最近项目还没有记录") {}
                        .disabled(true)
                } else {
                    ForEach(Array(library.recentProjects.prefix(8))) { project in
                        Button(project.id == library.currentProjectID ? "当前项目：\(project.record.title)" : menuTitle(for: project)) {
                            library.openRecentProject(project.record)
                        }
                        .disabled(project.id == library.currentProjectID || library.scanState.isScanning)
                    }
                }
            }

            CommandGroup(after: .newItem) {
                Button("导入文件夹...") {
                    library.presentFolderImporter()
                }
                .keyboardShortcut("i", modifiers: [.command])

                Button("\(library.scanActionTitle)当前项目") {
                    library.rescanCurrentProject()
                }
                .disabled(!library.canRescanCurrentProject)
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("暂停扫描") {
                    library.pauseScan()
                }
                .disabled(!library.canPauseScan)

                Button("取消扫描") {
                    library.cancelScan()
                }
                .disabled(!library.canCancelScan)

                Button("关闭当前项目") {
                    library.closeCurrentProject()
                }
                .disabled(!library.canCloseCurrentProject)
            }

            CommandGroup(after: .saveItem) {
                Button("导出筛选结果...") {
                    library.presentExportSheet()
                }
                .disabled(!library.canExportLibrary)
                .keyboardShortcut("e", modifiers: [.command])
            }

            CommandMenu("挑片") {
                Button(library.undoMenuTitle) {
                    library.undoMostRecentAction()
                }
                .disabled(!library.canUndoMostRecentAction)
                .keyboardShortcut("z", modifiers: [.command])

                Divider()

                Button(library.canChooseArenaDisplayedPair ? "擂台选左图" : "上一张") {
                    if library.canChooseArenaDisplayedPair {
                        library.requestArenaDisplayedBundleChoice(at: 0)
                    } else {
                        library.selectPreviousBundle()
                    }
                }
                .disabled(library.canChooseArenaDisplayedPair ? false : !library.canSelectPreviousBundle)
                .keyboardShortcut(.leftArrow, modifiers: [])

                Button(library.canChooseArenaDisplayedPair ? "擂台选右图" : "下一张") {
                    if library.canChooseArenaDisplayedPair {
                        library.requestArenaDisplayedBundleChoice(at: 1)
                    } else {
                        library.selectNextBundle()
                    }
                }
                .disabled(library.canChooseArenaDisplayedPair ? false : !library.canSelectNextBundle)
                .keyboardShortcut(.rightArrow, modifiers: [])

                Divider()

                Button("保留当前照片") {
                    library.keepSelectedBundle()
                }
                .disabled(!library.hasSelectedBundle)
                .keyboardShortcut(library.shortcutKeyEquivalent(for: .keep), modifiers: [])

                Button(library.canRejectSelectedBundle ? "拒绝当前照片" : (library.selectedBundleTrashProtectionSummary.map { "当前照片已\($0)保护" } ?? "拒绝当前照片")) {
                    library.rejectSelectedBundle()
                }
                .disabled(!library.canRejectSelectedBundle)
                .keyboardShortcut(library.shortcutKeyEquivalent(for: .reject), modifiers: [])

                Button(library.canRejectSelectedBundle ? "放入删除篮" : (library.selectedBundleTrashProtectionSummary.map { "当前照片已\($0)保护" } ?? "放入删除篮")) {
                    library.rejectSelectedBundle()
                }
                .disabled(!library.canRejectSelectedBundle)
                .keyboardShortcut(.delete, modifiers: [])

                Divider()

                Button("放大预览") {
                    library.openSelectedPreview()
                }
                .disabled(!library.hasSelectedBundle)
                .keyboardShortcut(.space, modifiers: [])

                Button(library.selectedBundle.flatMap { library.compareSelectionIndex(for: $0.id) } == nil ? "加入对比" : "移出对比") {
                    library.toggleSelectedCompareSelection()
                }
                .disabled(!library.hasSelectedBundle)
                .keyboardShortcut(library.shortcutKeyEquivalent(for: .compare), modifiers: [])

                Button("清空手动对比") {
                    library.clearCompareSelection()
                }
                .disabled(library.compareSelectionBundles.isEmpty)

                Button(library.selectedBundle?.isProcessed == true ? "取消已处理" : "标记为已处理") {
                    library.toggleSelectedProcessed()
                }
                .disabled(!library.hasSelectedBundle)
                .keyboardShortcut(library.shortcutKeyEquivalent(for: .processed), modifiers: [])

                Divider()

                Button("打 1 星") { library.rateSelectedBundle(1) }
                    .disabled(!library.hasSelectedBundle)
                    .keyboardShortcut("1", modifiers: [])
                Button("打 2 星") { library.rateSelectedBundle(2) }
                    .disabled(!library.hasSelectedBundle)
                    .keyboardShortcut("2", modifiers: [])
                Button("打 3 星") { library.rateSelectedBundle(3) }
                    .disabled(!library.hasSelectedBundle)
                    .keyboardShortcut("3", modifiers: [])
                Button("打 4 星") { library.rateSelectedBundle(4) }
                    .disabled(!library.hasSelectedBundle)
                    .keyboardShortcut("4", modifiers: [])
                Button("打 5 星") { library.rateSelectedBundle(5) }
                    .disabled(!library.hasSelectedBundle)
                    .keyboardShortcut("5", modifiers: [])
                Button("清除星级") {
                    library.clearSelectedRating()
                }
                .disabled(!library.hasSelectedBundle)
                .keyboardShortcut("0", modifiers: [])
            }
        }
    }
}

private extension PhotoSiftApp {
    func menuTitle(for project: RecentProjectStatus) -> String {
        switch project.state {
        case .ready:
            if project.hadScanFailure, project.record.hasPausedScan {
                return "打开：\(project.record.title)（中断后可续扫）"
            }
            if project.hadScanFailure {
                return "打开：\(project.record.title)（上次扫描中断）"
            }
            return "打开：\(project.record.title)"
        case .sourcesNeedAttention:
            if project.hadScanFailure, project.record.hasPausedScan {
                return "打开：\(project.record.title)（需修来源后续扫）"
            }
            if project.hadScanFailure {
                return "打开：\(project.record.title)（需修来源后重扫）"
            }
            return "打开：\(project.record.title)（需修来源）"
        case .recordError:
            return "打开：\(project.record.title)（记录异常）"
        }
    }
}
