import AppKit
import ImageIO
import SwiftUI

struct EmptyLibraryView: View {
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            Button(action: action) {
                Label(actionTitle, systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct PhotoBundleCard: View {
    let bundle: PhotoBundle
    var onKeep: () -> Void
    var onReject: () -> Void
    var onRate: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PhotoThumbnailView(url: bundle.previewURL)
                .frame(height: 136)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 6) {
                        DecisionBadge(decision: bundle.decision)

                        if bundle.isLocked {
                            Image(systemName: "lock.fill")
                                .font(.caption.weight(.semibold))
                                .padding(6)
                                .background(.regularMaterial, in: Circle())
                        }
                    }
                    .padding(8)
                }

            VStack(alignment: .leading, spacing: 5) {
                Text(bundle.title)
                    .font(.headline)
                    .lineLimit(1)

                Text(bundle.fileSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !bundle.issues.isEmpty {
                HStack(spacing: 6) {
                    ForEach(bundle.issues.prefix(2)) { issue in
                        IssueBadge(issue: issue)
                    }
                }
            }

            HStack(spacing: 8) {
                Button(action: onKeep) {
                    Label("保留", systemImage: "checkmark")
                }
                .labelStyle(.iconOnly)
                .help("保留")

                Button(action: onReject) {
                    Label("拒绝", systemImage: "xmark")
                }
                .labelStyle(.iconOnly)
                .disabled(bundle.isLocked)
                .help(bundle.isLocked ? "已锁定，不能拒绝" : "拒绝")

                Spacer()

                StarRatingView(rating: bundle.rating, onRate: onRate)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.separator.opacity(0.55), lineWidth: 1)
        }
    }
}

struct PhotoThumbnailView: View {
    let url: URL?
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color(nsColor: .controlBackgroundColor))

            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "photo")
                        .font(.system(size: 34))
                    Text(url?.pathExtension.uppercased() ?? "PHOTO")
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(.secondary)
            }
        }
        .clipped()
        .onAppear(perform: loadImage)
        .onChange(of: url) {
            loadImage()
        }
    }

    private func loadImage() {
        image = ThumbnailRenderer.image(for: url, maxPixelSize: 520)
    }
}

private enum ThumbnailRenderer {
    static func image(for url: URL?, maxPixelSize: Int) -> NSImage? {
        guard let url else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]

        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            return nil
        }

        return NSImage(cgImage: thumbnail, size: .zero)
    }
}

struct DecisionBadge: View {
    let decision: PhotoDecision

    var body: some View {
        Label(decision.title, systemImage: decision.systemImage)
            .font(.caption.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(decision.color, in: Capsule())
    }
}

struct IssueBadge: View {
    let issue: CullingIssue

    var body: some View {
        Label(issue.summary, systemImage: "exclamationmark.triangle")
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.orange.opacity(0.13), in: Capsule())
            .foregroundStyle(.orange)
            .help(issue.detail)
    }
}

struct StarRatingView: View {
    let rating: Int
    var onRate: (Int) -> Void

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { value in
                Button {
                    onRate(value == rating ? 0 : value)
                } label: {
                    Image(systemName: value <= rating ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(value <= rating ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .help("\(value) 星")
            }
        }
    }
}

struct SectionTitle: View {
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

extension PhotoDecision {
    var color: Color {
        switch self {
        case .undecided:
            return .gray
        case .keep:
            return .green
        case .reject:
            return .red
        }
    }
}

extension ScanState {
    var tint: Color {
        switch self {
        case .idle:
            return .secondary
        case .scanning:
            return .blue
        case .completed:
            return .green
        case .failed:
            return .red
        }
    }
}

