import SwiftUI

struct ProjectDashboardView: View {
    @Environment(PhotoLibraryStore.self) private var library
    @State private var showsClearConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                if library.hasBackgroundScan {
                    backgroundScanSection
                }

                if shouldShowScanStatusSection {
                    scanStatusSection
                }

                if shouldShowAttentionSection {
                    attentionSection
                }

                localProjectSection

                if library.hasRecentProjects {
                    recentProjectsSection
                }

                if !library.currentProjectFolders.isEmpty {
                    projectSourcesSection
                }

                if library.skippedFileCount > 0 {
                    skippedFilesSection
                }

                if shouldShowStandaloneTrashFailureSection {
                    standaloneTrashFailureSection
                }

                if library.bundles.isEmpty {
                    EmptyLibraryView(
                        title: library.currentProjectFolders.isEmpty
                            ? (library.hasRecentProjects ? "打开最近项目，或导入新的照片文件夹" : emptyStateTitle)
                            : "上次项目已经记住了",
                        message: library.currentProjectFolders.isEmpty
                            ? (library.hasRecentProjects
                                ? "下面可以直接重新打开最近做过的项目；如果这是新的拍摄，也可以重新导入文件夹开始。"
                                : emptyStateMessage)
                            : (library.hasPausedScan
                                ? "可以直接继续扫描 \(library.currentProjectSummary)，会从上次停下的位置往后接着扫。"
                                : "可以直接重新扫描 \(library.currentProjectSummary)，也可以重新导入别的文件夹。"),
                        actionTitle: library.currentProjectFolders.isEmpty ? importActionTitle : library.scanActionTitle,
                        actionSystemImage: library.currentProjectFolders.isEmpty ? "folder.badge.plus" : "arrow.clockwise",
                        action: library.currentProjectFolders.isEmpty ? library.presentFolderImporter : library.rescanCurrentProject
                    )
                    .frame(minHeight: 420)
                } else {
                    statsGrid
                    modeGuide
                    if let exportResult = library.lastExportResult,
                       let exportRequest = library.lastExportRequest {
                        recentExportSection(result: exportResult, request: exportRequest)
                    }
                    if let trashOperation = library.recentTrashOperationForDisplay {
                        recentTrashSection(
                            operation: trashOperation,
                            isUndoable: library.canUndoLastTrashOperation && library.lastTrashOperation?.id == trashOperation.id
                        )
                    }
                    recentSection
                }
            }
            .padding(28)
        }
        .navigationTitle("项目")
        .alert("确认清空当前项目？", isPresented: $showsClearConfirmation) {
            Button("清空项目", role: .destructive) {
                library.clearLibrary()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("这会清掉当前界面里的照片、已记住的来源权限和本地项目记录。原始照片文件不会被删除。")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                Label(library.projectMode.title, systemImage: "slider.horizontal.3")
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.tint.opacity(0.12), in: Capsule())

                Text(library.projectMode.dashboardTitle)
                    .font(.system(size: 30, weight: .bold))
                Text(library.projectMode.dashboardSubtitle)
                    .font(.title3)
                    .foregroundStyle(.secondary)

                if library.currentProjectFolders.isEmpty, library.bundles.isEmpty {
                    Text("下次新项目默认会用“\(library.defaultProjectMode.title)”。想改的话，到设置里调整。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("当前整理方式") {
                            Picker("当前整理方式", selection: Binding(
                                get: { library.projectMode },
                                set: { library.updateProjectMode($0) }
                            )) {
                                ForEach(ProjectMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 260)
                        }

                        Text("这里只改当前项目。之后新导入的项目默认方式，可以去设置里改。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("也可以直接把文件夹拖进窗口，不用每次都点导入。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if !library.currentProjectFolders.isEmpty {
                    Label(
                        library.currentProjectSummary,
                        systemImage: library.hasUnavailableProjectFolders ? "externaldrive.badge.xmark" : "externaldrive.badge.checkmark"
                    )
                        .font(.callout)
                        .foregroundStyle(library.hasUnavailableProjectFolders ? .orange : .secondary)
                }

                if library.visitedFileCount > 0 || library.importedFileCount > 0 {
                    Text("已扫 \(library.visitedFileCount) 个文件，识别出 \(library.importedFileCount) 个可用文件。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if library.stats.issueBundleCount > 0 {
                    Text("当前已有 \(library.stats.issueBundleCount) 组照片带提示，共 \(library.stats.issueCount) 条。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if let scanFailureMessage = library.lastScanFailureMessage,
                   case .failed = library.scanState {
                    Label("上次扫描中途停下了：\(scanFailureMessage)", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 10) {
                Button {
                    library.presentFolderImporter()
                } label: {
                    Label(importActionTitle, systemImage: "folder.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(library.hasRunningScan)

                HStack(spacing: 10) {
                    if library.canRescanCurrentProject {
                        Button {
                            library.rescanCurrentProject()
                        } label: {
                            Label(library.scanActionTitle, systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                    }

                    if library.canPauseScan {
                        Button {
                            library.pauseScan()
                        } label: {
                            Label("暂停", systemImage: "pause.circle")
                        }
                        .buttonStyle(.bordered)
                    }

                    if library.canCancelScan {
                        Button {
                            library.cancelScan()
                        } label: {
                            Label("取消", systemImage: "stop.circle")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .padding(24)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var importActionTitle: String {
        library.projectMode == .travel ? "导入旅行照片" : "导入拍摄项目"
    }

    private var emptyStateTitle: String {
        library.defaultProjectMode == .travel ? "导入一个旅行照片文件夹开始" : "导入一个拍摄项目开始"
    }

    private var emptyStateMessage: String {
        switch library.defaultProjectMode {
        case .travel:
            return "先扫描本地文件，再按日期、设备和问题提示去时间线粗看一遍。也可以直接把文件夹拖进窗口。"
        case .photographer:
            return "先识别 RAW、JPG 和 XMP 的关系，再进入同一瞬间和擂台快速挑片。也可以直接把文件夹拖进窗口。"
        }
    }

    private var projectSourcesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                SectionTitle(
                    title: "项目来源",
                    subtitle: library.hasUnavailableProjectFolders
                        ? "\(library.availableProjectFolderCount) 个在线 · \(library.unavailableProjectFolderCount) 个暂时不在线"
                        : "所有来源都在线"
                )

                if library.canRepairUnavailableProjectFolders {
                    Button {
                        library.repairUnavailableProjectFolders()
                    } label: {
                        Label("重新连接离线来源", systemImage: "externaldrive.badge.plus")
                    }
                    .buttonStyle(.bordered)
                }
            }

            Text(
                library.projectSourceAvailabilitySummary
            )
            .font(.callout)
            .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
                ForEach(library.projectFolderStatuses) { status in
                    ProjectSourceTile(status: status)
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var shouldShowScanStatusSection: Bool {
        !library.currentProjectFolders.isEmpty
            || library.visitedFileCount > 0
            || library.importedFileCount > 0
            || library.skippedFileCount > 0
            || library.lastScanFailureMessage != nil
    }

    private var backgroundScanSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "后台还有扫描在继续",
                subtitle: "你现在可以先看别的项目，只是暂时不能再导入新的文件夹。"
            )

            HStack(alignment: .top, spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Text(library.backgroundScanTitle ?? "另一个项目")
                        .font(.headline)

                    Text(library.backgroundScanDetail ?? "后台还在继续处理之前打开过的项目。")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Text("等它跑完后，你再导入新项目会更稳；如果想回去看进度，可以直接从下面“最近项目”里打开它。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var scanStatusSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "扫描状态",
                subtitle: scanStatusSubtitle
            )

            if library.scanState.isScanning {
                ProgressView()
                    .controlSize(.small)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                LocalProjectTile(
                    title: "当前状态",
                    value: library.scanState.title,
                    detail: scanStatusDetail,
                    systemImage: library.scanState.iconName
                )

                LocalProjectTile(
                    title: "已扫文件",
                    value: "\(library.visitedFileCount)",
                    detail: "当前已识别出 \(library.importedFileCount) 个可用文件",
                    systemImage: "doc.text.magnifyingglass"
                )

                LocalProjectTile(
                    title: "照片单元",
                    value: "\(library.stats.totalBundles)",
                    detail: library.stats.issueBundleCount > 0
                        ? "\(library.stats.issueBundleCount) 组带提示，共 \(library.stats.issueCount) 条"
                        : "当前还没有风险提示",
                    systemImage: "photo.on.rectangle.angled"
                )

                LocalProjectTile(
                    title: "跳过文件",
                    value: "\(library.skippedFileCount)",
                    detail: library.skippedFileSummaryText ?? "当前还没有跳过不支持文件",
                    systemImage: "exclamationmark.circle"
                )
            }

            if let scanFailureMessage = library.lastScanFailureMessage,
               case .failed = library.scanState {
                Label("上次扫描中途停下了：\(scanFailureMessage)", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 10) {
                if library.canRescanCurrentProject {
                    Button(library.scanActionTitle) {
                        library.rescanCurrentProject()
                    }
                    .buttonStyle(.borderedProminent)
                }

                if library.canPauseScan {
                    Button("暂停扫描") {
                        library.pauseScan()
                    }
                    .buttonStyle(.bordered)
                }

                if library.canCancelScan {
                    Button("取消扫描") {
                        library.cancelScan()
                    }
                    .buttonStyle(.bordered)
                }
            }

            if !library.scanState.isScanning, !library.bundles.isEmpty {
                Divider()

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scanNextStepTitle)
                            .font(.callout.weight(.semibold))
                        Text(scanNextStepMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(scanNextStepActionTitle) {
                        library.openRecommendedLandingTab()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var scanStatusSubtitle: String {
        if library.scanState.isScanning {
            return "扫描过程中也可以先开始看图和做标记。"
        }

        if library.hasPausedScan {
            return "当前项目还保留着断点，可以直接从上次停下的位置往后接着扫。"
        }

        if library.lastScanFailureMessage != nil {
            return "上次扫描没有完整跑完，修好来源后可以继续或重扫。"
        }

        return "这里会集中显示当前项目的扫描进度、识别结果和跳过情况。"
    }

    private var scanStatusDetail: String {
        if library.scanState.isScanning, let currentScanningFolderName = library.currentScanningFolderName {
            return "当前正在处理 \(currentScanningFolderName)"
        }

        if library.hasPausedScan {
            return "可以直接点“继续扫描”，从上次停下的位置往后接着扫。"
        }

        if library.lastScanFailureMessage != nil {
            return "这次扫描中途出过问题，建议先看下面的提示再决定继续还是重扫。"
        }

        return library.currentProjectFolders.isEmpty
            ? "导入文件夹后，这里会持续显示扫描进度。"
            : "当前这批来源已经扫完，后面可以继续整理或重新扫描。"
    }

    private var scanNextStepTitle: String {
        switch library.projectMode {
        case .travel:
            return "这批照片已经可以开始整理了"
        case .photographer:
            return library.hasComparableMomentGroups ? "可以直接开始收窄候选了" : "可以先开始第一轮筛选了"
        }
    }

    private var scanNextStepMessage: String {
        switch library.projectMode {
        case .travel:
            return "建议先去时间线按天粗看一遍，把明显不要的内容先打上拒绝。"
        case .photographer:
            return library.hasComparableMomentGroups
                ? "建议先去同一瞬间收窄候选；如果已经有想比的两张，也可以直接进擂台。"
                : "当前还没形成足够多的相似候选，先去时间线看第一轮会更顺。"
        }
    }

    private var scanNextStepActionTitle: String {
        switch library.recommendedLandingTab {
        case .timeline:
            return "去时间线"
        case .moments:
            return "去同一瞬间"
        case .arena:
            return "去擂台"
        case .trash:
            return "去删除篮"
        case .project:
            return "继续整理"
        case .settings:
            return "去设置"
        }
    }

    private var shouldShowAttentionSection: Bool {
        library.hasUnavailableProjectFolders
            || library.lastScanFailureMessage != nil
            || library.skippedFileCount > 0
    }

    private var attentionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "现在需要留意",
                subtitle: attentionSubtitle
            )

            VStack(alignment: .leading, spacing: 12) {
                if library.hasUnavailableProjectFolders {
                    AttentionActionCard(
                        title: unavailableSourcesAttentionTitle,
                        message: library.projectSourceAvailabilitySummary,
                        footnote: unavailableSourcesAttentionFootnote,
                        actionTitle: library.canRepairUnavailableProjectFolders ? "重新连接来源" : nil,
                        action: library.canRepairUnavailableProjectFolders ? { library.repairUnavailableProjectFolders() } : nil
                    )
                }

                if let scanFailureMessage = library.lastScanFailureMessage {
                    AttentionActionCard(
                        title: "上次扫描中途停下了",
                        message: scanFailureMessage,
                        footnote: library.hasPausedScan
                            ? "当前项目还保留了断点。来源都在线后，可以直接继续扫下去。"
                            : "这次没有保留下断点。来源恢复后，需要重新扫描当前项目。",
                        actionTitle: library.canRescanCurrentProject ? library.scanActionTitle : nil,
                        action: library.canRescanCurrentProject ? { library.rescanCurrentProject() } : nil
                    )
                }

                if library.skippedFileCount > 0 {
                    AttentionActionCard(
                        title: "有一些文件这次没导入",
                        message: skippedFilesAttentionMessage,
                        footnote: "这不会影响已经识别出来的照片；常见照片、RAW、XMP 和视频附件仍会正常导入。",
                        actionTitle: nil,
                        action: nil
                    )
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var attentionSubtitle: String {
        let count = [
            library.hasUnavailableProjectFolders,
            library.lastScanFailureMessage != nil,
            library.skippedFileCount > 0
        ]
        .filter { $0 }
        .count

        if count == 1 {
            return "把这一项处理掉，后面的整理会更顺。"
        }

        return "这里集中放恢复项目和继续整理前最容易卡住的事。"
    }

    private var unavailableSourcesAttentionTitle: String {
        switch (library.unavailableOfflineFolderCount > 0, library.unavailablePermissionFolderCount > 0) {
        case (true, true):
            return "有些来源没连上，还有些需要重新授权"
        case (true, false):
            return "有来源对应的设备还没连上"
        case (false, true):
            return "有来源需要重新授权"
        case (false, false):
            return "有一部分来源暂时不可用"
        }
    }

    private var unavailableSourcesAttentionFootnote: String {
        if let recoveryDetail = library.lastScanFailureMessage == nil ? nil : unavailableSourceRecoveryFootnote {
            return recoveryDetail
        }

        return "处理好这些来源后，当前项目的恢复、重扫和继续整理都会更顺。"
    }

    private var unavailableSourceRecoveryFootnote: String {
        library.hasPausedScan
            ? "这也会影响断点续扫。把来源接回后，就能从上次停下的位置继续。"
            : "如果你打算重新扫描当前项目，最好先把这些来源恢复好。"
    }

    private var skippedFilesAttentionMessage: String {
        if let summary = library.skippedFileSummaryText {
            return "这次一共跳过了 \(library.skippedFileCount) 个文件，主要是：\(summary)。"
        }

        return "这次一共跳过了 \(library.skippedFileCount) 个文件。"
    }

    private var recentProjectsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "最近项目",
                subtitle: "最近在这台 Mac 上整理过的项目"
            )

            Text("点开后会直接恢复当时记住的来源、标记状态和暂停进度，不用重新完整扫描。")
                .font(.callout)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                ForEach(library.recentProjects) { project in
                    RecentProjectTile(
                        project: project,
                        isCurrent: library.currentProjectID == project.id,
                        isScanning: library.activeScanProjectID == project.id,
                        onOpen: { library.openRecentProject(project.record) }
                    )
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var localProjectSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "本地项目记录",
                subtitle: library.hasProjectSnapshotRecord ? "已经保存到本机，下次可继续打开" : "当前还没建立本地项目记录"
            )

            Text(
                library.hasProjectSnapshotRecord
                    ? "当前项目会持续写入本地记录。重开 App 后，来源、标记状态和未完成扫描都能接着恢复。"
                    : "导入文件夹后，App 会自动在本机生成项目记录，方便下次继续整理。"
            )
            .font(.callout)
            .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                LocalProjectTile(
                    title: "记录状态",
                    value: library.hasProjectSnapshotRecord ? "已保存" : "未建立",
                    detail: library.hasPausedScan ? "当前还保留了断点续扫进度" : "当前没有暂停中的扫描",
                    systemImage: library.hasProjectSnapshotRecord ? "internaldrive.fill" : "tray"
                )

                LocalProjectTile(
                    title: "最后更新",
                    value: library.projectSnapshotSavedAt.map(Self.savedAtFormatter.string(from:)) ?? "还没有",
                    detail: library.hasProjectSnapshotRecord ? "每次标记、扫描或设置变化都会自动更新" : "导入后才会生成",
                    systemImage: "clock"
                )

                LocalProjectTile(
                    title: "项目记录",
                    value: library.hasProjectSnapshotRecord ? "已保存在本机" : "暂时还没有",
                    detail: library.hasProjectSnapshotRecord ? library.projectSnapshotFileSizeTitle : "导入后会自动建立",
                    systemImage: "doc.text"
                )

                LocalProjectTile(
                    title: "清理记录",
                    value: library.currentProjectTrashLogTitle,
                    detail: library.currentProjectTrashLogDetail,
                    systemImage: "list.bullet.rectangle"
                )
            }

            Text(
                library.hasProjectSnapshotRecord
                    ? "项目记录已经保存在本机；如果要排查恢复问题，可以直接在访达里打开。"
                    : "导入后，项目记录会自动保存在本机，方便你下次继续整理。"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if let persistenceError = library.lastProjectPersistenceError {
                Label("本地项目记录这次没写成功：\(persistenceError)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                }

            if library.canRevealCurrentProjectTrashLog {
                Text("如果要回看上次清理的完整清单，可以直接在访达里打开日志文件。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button("关闭当前项目") {
                    library.closeCurrentProject()
                }
                .buttonStyle(.bordered)
                .disabled(!library.canCloseCurrentProject)

                Button("打开项目记录") {
                    library.revealProjectSnapshotFile()
                }
                .buttonStyle(.bordered)
                .disabled(!library.hasProjectSnapshotRecord)

                Button("打开日志文件") {
                    library.revealTrashLogFile()
                }
                .buttonStyle(.bordered)
                .disabled(!library.canRevealCurrentProjectTrashLog)

                Button("清空当前项目") {
                    showsClearConfirmation = true
                }
                .buttonStyle(.bordered)
                .disabled(!library.canClearCurrentProject)
            }

            Text("“关闭当前项目”只会把它先收起来，最近项目记录还在；“清空当前项目”会连本地项目记录一起删掉。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var skippedFilesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "这次主要跳过", subtitle: "\(library.skippedFileCount) 个不支持文件")

            Text("这些类型当前不会导入。通常是文档、系统文件、缓存文件，或者当前还不支持的格式。常见照片、RAW、XMP 和视频附件会正常识别。")
                .font(.callout)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                ForEach(library.skippedFileTypeSummaries.prefix(6)) { item in
                    SkippedTypeTile(summary: item)
                }
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var modeGuide: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "推荐入口", subtitle: library.projectMode.title)

            HStack(spacing: 12) {
                ModeActionCard(
                    title: library.projectMode == .travel ? "第一步：时间线" : "第一步：同一瞬间",
                    message: library.projectMode == .travel
                        ? "按天和设备粗看一遍，先把明显不要的内容打上拒绝。"
                        : "先把连拍和同角度照片折叠起来，尽快缩小候选范围。",
                    footnote: library.projectMode == .travel
                        ? "适合先把旅行里的截图、票据和重复照片快速筛掉。"
                        : "当前已经识别出 \(library.comparableMomentGroupCount) 组可比较内容。",
                    actionTitle: library.projectMode == .travel ? "打开时间线" : "打开同一瞬间",
                    action: library.openRecommendedLandingTab
                )

                ModeActionCard(
                    title: library.projectMode == .travel
                        ? "第二步：删除篮"
                        : (library.canOpenArenaMeaningfully ? "第二步：擂台快选" : "第二步：准备擂台"),
                    message: library.projectMode == .travel
                        ? "删之前统一核对 RAW、XMP 和低清副本会不会被联动。"
                        : (library.canOpenArenaMeaningfully
                            ? "把相似候选两两对比，用键盘很快就能定下来。"
                            : "当前还没形成可对比的一组，先去同一瞬间挑出候选。"),
                    footnote: library.projectMode == .travel
                        ? "当前删除篮里已经有 \(library.stats.rejectedBundles) 组内容。"
                        : (library.canOpenArenaMeaningfully
                            ? "现在可以直接进入擂台，不用再回头翻列表。"
                            : "只要有一组里出现 2 张以上候选，就能直接进擂台。"),
                    actionTitle: library.projectMode == .travel
                        ? "打开删除篮"
                        : (library.canOpenArenaMeaningfully ? "进入擂台" : "先看同一瞬间"),
                    action: library.openRecommendedNextStep
                )
            }

            Text(library.projectMode == .travel ? library.shortcutOverviewText : "\(library.shortcutOverviewText) \(library.arenaShortcutOverviewText)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var statsGrid: some View {
        let stats = library.stats
        let columns = [GridItem(.adaptive(minimum: 168), spacing: 12)]

        return LazyVGrid(columns: columns, spacing: 12) {
            StatTile(title: "照片单元", value: "\(stats.totalBundles)", systemImage: "photo.stack")
            StatTile(title: "含 RAW", value: "\(stats.rawBundles)", systemImage: "r.square")
            StatTile(title: "相似组", value: "\(stats.groupedMoments)", systemImage: "rectangle.stack")
            StatTile(title: "带提示", value: "\(stats.issueBundleCount)", systemImage: "exclamationmark.triangle")
            StatTile(title: "删除篮", value: "\(stats.rejectedBundles)", systemImage: "trash")
            StatTile(title: "已收藏", value: "\(stats.favoriteBundles)", systemImage: "heart")
            StatTile(title: "已处理", value: "\(stats.processedBundles)", systemImage: "checkmark.circle")
            StatTile(title: "带颜色标记", value: "\(stats.colorTaggedBundles)", systemImage: "paintpalette")
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "最近导入",
                subtitle: library.projectMode == .travel ? "先从这里粗看一遍" : "先找出最值得留的候选"
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                ForEach(library.bundles.prefix(8)) { bundle in
                    PhotoBundleCard(
                        bundle: bundle,
                        isSelected: library.selectedBundleID == bundle.id,
                        onSelect: { library.selectBundle(bundle.id) },
                        onKeep: { library.updateDecision(for: bundle.id, decision: .keep) },
                        onReject: { library.updateDecision(for: bundle.id, decision: .reject) },
                        onRate: { library.updateRating(for: bundle.id, rating: $0) }
                    )
                }
            }
        }
    }

    private func recentExportSection(result: ExportResult, request: ExportRequest) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "最近一次导出",
                subtitle: request.target.title
            )

            Text(recentExportSummary(result: result, request: request))
                .font(.callout)
                .foregroundStyle(.secondary)

            RecentExportCard(
                request: request,
                result: result,
                onReveal: {
                    library.revealExportFolder(result.exportFolderURL)
                },
                onOpenExport: {
                    library.presentExportSheet()
                }
            )

            if let failureSnapshot = exportFailureSnapshot(for: result) {
                FailureInspectionCard(snapshot: failureSnapshot, tint: .orange)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func recentExportSummary(result: ExportResult, request: ExportRequest) -> String {
        if request.target.usesFileCopy {
            return result.failures.isEmpty
                ? "这次已经把挑好的内容导出到新文件夹里了，后面可以直接去后期、交付，或者继续回到这里整理下一批。"
                : "导出文件夹已经建好，成功部分可以先用；没成功的文件也已经记出来了，方便回头补一次。"
        }

        return "这次导出的是清单，更适合留档、复核，或者交给后期继续处理。"
    }

    private func recentTrashSection(operation: TrashOperationLog, isUndoable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "最近一次清理",
                subtitle: isUndoable
                    ? "这次整理里最后一次移入废纸篓的结果"
                    : (library.canRevealCurrentProjectTrashLog ? "来自本机日志文件的最近记录" : "当前项目记住的最近一次清理")
            )

            Text(
                isUndoable
                    ? "删掉的文件、当时使用的策略和是否还能撤销，都可以在这里直接回看。"
                    : (library.canRevealCurrentProjectTrashLog
                        ? "这条记录主要用来回看当时删了什么；如果还想恢复，先确认这些文件现在是不是还在废纸篓里。"
                        : "这条记录是当前项目自己记住的最近一次清理。即使没额外写日志文件，你也还能回看当时删了什么。")
            )
                .font(.callout)
                .foregroundStyle(.secondary)

            RecentTrashCard(
                operation: operation,
                canUndo: isUndoable,
                canRevealLog: library.canRevealCurrentProjectTrashLog,
                onUndo: library.undoLastTrashOperation,
                onRevealLog: library.revealTrashLogFile
            )

            if let failureSnapshot = library.lastTrashFailureSnapshot {
                FailureInspectionCard(snapshot: failureSnapshot, tint: .orange)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var shouldShowStandaloneTrashFailureSection: Bool {
        library.lastTrashFailureSnapshot != nil && library.recentTrashOperationForDisplay == nil
    }

    private var standaloneTrashFailureSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(
                title: "最近一次清理还有未完成项",
                subtitle: "上次没处理完的文件仍然保留在这里"
            )

            Text("这次没有完整的最近清理记录可回看，但失败文件和原因已经保留下来了。你可以按路径回去检查，再决定是否重试。")
                .font(.callout)
                .foregroundStyle(.secondary)

            if let failureSnapshot = library.lastTrashFailureSnapshot {
                FailureInspectionCard(snapshot: failureSnapshot, tint: .orange)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func exportFailureSnapshot(for result: ExportResult) -> FailureInspectionSnapshot? {
        guard !result.failures.isEmpty else { return nil }

        return FailureInspectionSnapshot(
            title: "这次没导成功的文件",
            summary: "导出文件夹已经建好，成功的部分可以先用；下面这些文件可以按原路径再补一次。",
            notes: [],
            items: result.failures.map { failure in
                FailureInspectionItem(
                    title: failure.fileURL.lastPathComponent,
                    reason: "\(failure.bundleTitle) · \(failure.reason)",
                    path: failure.fileURL.path
                )
            }
        )
    }
}

private extension ProjectDashboardView {
    static let savedAtFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()
}

private struct RecentProjectTile: View {
    let project: RecentProjectStatus
    let isCurrent: Bool
    let isScanning: Bool
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.record.title)
                        .font(.headline)
                        .lineLimit(1)

                    Text(project.record.sourceSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Text(badgeTitle)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(badgeColor.opacity(0.12), in: Capsule())
                    .foregroundStyle(badgeColor)
            }

            HStack(spacing: 12) {
                recentMetric("照片单元", "\(project.record.bundleCount)")
                recentMetric("识别文件", "\(project.record.fileCount)")
                recentMetric("扫描状态", scanStateTitle)
            }

            HStack(alignment: .top, spacing: 8) {
                Label(project.statusTitle, systemImage: project.statusSystemImage)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(statusTint)

                Text(isScanning ? "这个项目还在后台继续扫描。打开后可以立刻看到最新进度和新识别出来的结果。" : project.statusDetail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Text("最近更新：\(ProjectDashboardView.savedAtFormatter.string(from: project.record.savedAt))")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(isCurrent ? "当前正在整理" : (isScanning ? "打开扫描中的项目" : project.openActionTitle)) {
                onOpen()
            }
            .buttonStyle(.bordered)
            .disabled(isCurrent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }

    private var statusTint: Color {
        if isScanning {
            return .orange
        }

        switch project.state {
        case .ready:
            return project.hadScanFailure ? .orange : .green
        case let .sourcesNeedAttention(_, offlineCount, permissionCount):
            if permissionCount > 0 {
                return .red
            }
            if offlineCount > 0 {
                return .orange
            }
            return .orange
        case .recordError:
            return .red
        }
    }

    private var scanStateTitle: String {
        if isScanning {
            return "后台扫描中"
        }
        if project.hadScanFailure, project.record.hasPausedScan {
            return "中断后可续扫"
        }
        if project.hadScanFailure {
            return "上次中断"
        }
        return project.record.hasPausedScan ? "可续扫" : "已保存"
    }

    private var badgeTitle: String {
        if isCurrent {
            return "当前项目"
        }
        if isScanning {
            return "后台扫描中"
        }
        return project.record.projectMode.title
    }

    private var badgeColor: Color {
        if isCurrent {
            return .green
        }
        if isScanning {
            return .orange
        }
        return .accentColor
    }

    private func recentMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RecentExportCard: View {
    let request: ExportRequest
    let result: ExportResult
    let onReveal: () -> Void
    let onOpenExport: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.exportFolderURL.lastPathComponent)
                        .font(.headline)
                        .lineLimit(1)

                    Text(result.manifestFileURL.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(result.failures.isEmpty ? "已完成" : "部分完成")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((result.failures.isEmpty ? Color.green : Color.orange).opacity(0.12), in: Capsule())
                    .foregroundStyle(result.failures.isEmpty ? Color.green : Color.orange)
            }

            HStack(spacing: 12) {
                exportMetric("导出内容", request.target.title)
                exportMetric("照片单元", "\(result.exportedBundleCount)")
                exportMetric("复制文件", request.target.usesFileCopy ? "\(result.copiedFileCount)" : "清单模式")
            }

            if request.target.usesFileCopy {
                HStack(spacing: 12) {
                    exportMetric("显示图", "\(result.displayCopiedFileCount)")
                    exportMetric("RAW", "\(result.rawCopiedFileCount)")
                    exportMetric("XMP", "\(result.sidecarCopiedFileCount)")
                    exportMetric("视频", "\(result.videoCopiedFileCount)")
                }
            }

            if !result.failures.isEmpty {
                Text("有 \(result.failures.count) 个文件没处理成功，打开导出位置后可以先看已经成功的部分。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button("打开导出位置") {
                    onReveal()
                }
                .buttonStyle(.bordered)

                Button("重新打开导出设置") {
                    onOpenExport()
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }

    private func exportMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RecentTrashCard: View {
    let operation: TrashOperationLog
    let canUndo: Bool
    let canRevealLog: Bool
    let onUndo: () -> Void
    let onRevealLog: () -> Void

    private var rawCount: Int {
        operation.items.filter { $0.kind == .raw }.count
    }

    private var sidecarCount: Int {
        operation.items.filter { $0.kind == .sidecar }.count
    }

    private var displayCount: Int {
        operation.items.filter { $0.kind == .display }.count
    }

    private var videoCount: Int {
        operation.items.filter { $0.kind == .video }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ProjectDashboardView.savedAtFormatter.string(from: operation.createdAt))
                        .font(.headline)

                    Text("共移入 \(operation.items.count) 个文件 · \(operation.bundles.count) 组照片")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(operation.policy.title)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.12), in: Capsule())
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 12) {
                trashMetric("显示图", "\(displayCount)")
                trashMetric("RAW", "\(rawCount)")
                trashMetric("XMP", "\(sidecarCount)")
                trashMetric("视频", "\(videoCount)")
            }

            HStack(spacing: 10) {
                if canUndo {
                    Button("撤销这次清理") {
                        onUndo()
                    }
                    .buttonStyle(.borderedProminent)
                }

                if canRevealLog {
                    Button("打开日志文件") {
                        onRevealLog()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }

    private func trashMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ProjectSourceTile: View {
    let status: ProjectFolderStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(statusTitle, systemImage: statusIcon)
                .font(.callout.weight(.semibold))
                .foregroundStyle(statusTint)

            Text(status.folder.displayName)
                .font(.headline)
                .lineLimit(1)

            Text(statusDetail)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text(status.folder.pathHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(statusTint.opacity(0.2), lineWidth: 1)
        }
    }

    private var statusTitle: String {
        switch status.unavailableReason {
        case nil:
            return "当前在线"
        case .offline:
            return "设备暂时没连上"
        case .needsPermission:
            return "需要重新授权"
        }
    }

    private var statusDetail: String {
        switch status.unavailableReason {
        case nil:
            return "来源权限已经记住，下次打开还能继续用。"
        case .offline:
            return "把移动硬盘、存储卡或外置 SSD 接回后，就能继续扫描。"
        case .needsPermission:
            return "上次记住的访问权限失效了，重新选一次这个文件夹就能修复。"
        }
    }

    private var statusIcon: String {
        switch status.unavailableReason {
        case nil:
            return "checkmark.circle.fill"
        case .offline:
            return "externaldrive.badge.xmark"
        case .needsPermission:
            return "key.slash"
        }
    }

    private var statusTint: Color {
        switch status.unavailableReason {
        case nil:
            return .green
        case .offline:
            return .orange
        case .needsPermission:
            return .red
        }
    }

}

private struct LocalProjectTile: View {
    let title: String
    let value: String
    let detail: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

private struct SkippedTypeTile: View {
    let summary: SkippedFileTypeSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary.title)
                .font(.headline)
            Text("跳过 \(summary.count) 个")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

private struct AttentionActionCard: View {
    let title: String
    let message: String
    let footnote: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

private struct ModeActionCard: View {
    let title: String
    let message: String
    let footnote: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 156, alignment: .leading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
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
