import SwiftUI

struct ExportSelectionSheet: View {
    @Environment(PhotoLibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var request = ExportRequest()
    @State private var exportResult: ExportResult?
    @State private var exportError: String?
    @State private var hasLoadedRecommendedRequest = false

    private var preview: ExportPreviewSummary {
        library.exportPreview(for: request)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            recommendedExportGuide

            Form {
                Section("导出内容") {
                    Picker("要导出什么", selection: $request.target) {
                        ForEach(ExportTarget.allCases) { target in
                            Text(target.title).tag(target)
                        }
                    }

                    Text(request.target.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if request.target == .copyRatedFiles {
                    Section("星级条件") {
                        Stepper("至少 \(request.minimumRating) 星", value: $request.minimumRating, in: 1...5)
                        Text("会复制达到这个星级及以上的整组文件。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                if request.target.usesFileCopy {
                    Section("文件整理方式") {
                        Picker("复制后怎么摆放", selection: $request.folderLayout) {
                            ForEach(ExportFolderLayout.allCases) { layout in
                                Text(layout.title).tag(layout)
                            }
                        }

                        Text(request.folderLayout.detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        Text("复制时会把这组照片里的显示图、RAW、XMP 和视频附件一起带上。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("本次会命中的内容") {
                    LabeledContent("照片单元", value: "\(preview.bundleCount)")
                    LabeledContent("关联文件", value: "\(preview.fileCount)")
                    LabeledContent("预计体积", value: preview.byteSizeTitle)

                    if request.target.usesFileCopy {
                        LabeledContent("显示图", value: "\(preview.displayFileCount)")
                        LabeledContent("RAW", value: "\(preview.rawFileCount)")
                        LabeledContent("XMP", value: "\(preview.sidecarFileCount)")
                        LabeledContent("视频", value: "\(preview.videoFileCount)")

                        Text("这次会把命中照片单元里的关联文件一起复制出去，方便直接接到后期流程。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("这次只会生成清单文件，不会复制原始照片。更适合留档、复核，或者先交给别人确认。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            if let exportError {
                ExportMessageCard(
                    title: "这次导出没成功",
                    detail: exportError,
                    tint: .red
                )
            } else if let exportResult {
                VStack(alignment: .leading, spacing: 12) {
                    ExportResultCard(
                        request: request,
                        result: exportResult,
                        onReveal: {
                            library.revealExportFolder(exportResult.exportFolderURL)
                        }
                    )

                    if let failureSnapshot = failureSnapshot(for: exportResult) {
                        FailureInspectionCard(snapshot: failureSnapshot, tint: .orange)
                    }
                }
            }

            HStack {
                Button(exportResult == nil ? "取消" : "关闭") {
                    library.dismissExportSheet()
                    dismiss()
                }

                Spacer()

                if exportResult == nil {
                    Button("选择位置并导出") {
                        startExport()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(preview.bundleCount == 0)
                }
            }
        }
        .padding(24)
        .frame(width: 620, height: 620, alignment: .topLeading)
        .onChange(of: request) {
            exportError = nil
            exportResult = nil
        }
        .task {
            applyRecommendedRequestIfNeeded()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("导出筛选结果")
                .font(.title2.weight(.semibold))
            Text(headerSubtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var headerSubtitle: String {
        switch library.projectMode {
        case .travel:
            return "旅行模式下更适合先导出清单，或者按日期整理复制，方便留档和后续慢慢回看。"
        case .photographer:
            return "摄影师模式下更适合把 keeper 或高星照片整组复制出去，直接进入后期流程。"
        }
    }

    private var recommendedExportGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(library.projectMode == .travel ? "当前更适合的导出方式" : "当前更适合的交付方式")
                .font(.headline)

            Text(recommendedRequestSummary)
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button("使用推荐导出设置") {
                    request = library.recommendedExportRequest
                    exportError = nil
                    exportResult = nil
                }
                .buttonStyle(.bordered)

                if library.projectMode == .travel {
                    Button("回删除篮核对") {
                        library.navigateToTab(.trash)
                        library.dismissExportSheet()
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var recommendedRequestSummary: String {
        let recommended = library.recommendedExportRequest
        let layout = recommended.target.usesFileCopy ? "，并且默认\(recommended.folderLayout.title)" : ""

        switch library.projectMode {
        case .travel:
            return "推荐先用“\(recommended.target.title)”\(layout)，这样更适合按日期留档，不急着复制整批原片。"
        case .photographer:
            return "推荐用“\(recommended.target.title)”\(layout)，把已经挑出的内容直接送进后期。"
        }
    }

    private func startExport() {
        exportError = nil
        exportResult = nil

        switch library.runExport(request) {
        case .cancelled:
            return
        case let .failed(message):
            exportError = message
        case let .succeeded(result):
            exportResult = result
        }
    }

    private func applyRecommendedRequestIfNeeded() {
        guard !hasLoadedRecommendedRequest else { return }
        hasLoadedRecommendedRequest = true
        request = library.recommendedExportRequest
    }

    private func failureSnapshot(for result: ExportResult) -> FailureInspectionSnapshot? {
        guard !result.failures.isEmpty else { return nil }

        return FailureInspectionSnapshot(
            title: "这次没复制成功的文件",
            summary: "导出文件夹已经建好，成功的部分可以先用；下面这些文件可以按路径回头补一次。",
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

private struct ExportMessageCard: View {
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(tint)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 1)
        }
    }
}

private struct ExportResultCard: View {
    let request: ExportRequest
    let result: ExportResult
    let onReveal: () -> Void

    private var title: String {
        if result.failures.isEmpty {
            return "导出完成"
        }

        return "导出完成，但有一部分文件没复制成功"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .foregroundStyle(result.failures.isEmpty ? .green : .orange)

            LabeledContent("命中照片单元", value: "\(result.exportedBundleCount)")
            LabeledContent("清单文件", value: result.manifestFileURL.lastPathComponent)

            if request.target.usesFileCopy {
                LabeledContent("已复制文件", value: "\(result.copiedFileCount)")

                HStack(spacing: 12) {
                    exportMetric("显示图", "\(result.displayCopiedFileCount)")
                    exportMetric("RAW", "\(result.rawCopiedFileCount)")
                    exportMetric("XMP", "\(result.sidecarCopiedFileCount)")
                    exportMetric("视频", "\(result.videoCopiedFileCount)")
                }
            }

            LabeledContent("导出位置", value: result.exportFolderURL.path)

            if !result.failures.isEmpty {
                Text("有 \(result.failures.count) 个文件没复制成功，下面会把失败文件和原路径列出来。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("在访达里打开") {
                onReveal()
            }
            .buttonStyle(.bordered)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((result.failures.isEmpty ? Color.green : Color.orange).opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke((result.failures.isEmpty ? Color.green : Color.orange).opacity(0.18), lineWidth: 1)
        }
    }

    private func exportMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
        }
    }
}

#Preview {
    ExportSelectionSheet()
        .environment(PhotoLibraryStore.preview)
}
