import Foundation

extension PhotoBundle {
    static var sampleData: [PhotoBundle] {
        let base = URL(fileURLWithPath: "/Sample")
        let now = Date()

        return [
            PhotoBundle(
                title: "IMG_4821",
                files: [
                    PhotoFile(url: base.appendingPathComponent("IMG_4821.JPG"), kind: .display, byteSize: 4_200_000, modifiedAt: now, capturedAt: now, cameraModel: "Canon EOS R6"),
                    PhotoFile(url: base.appendingPathComponent("IMG_4821.CR3"), kind: .raw, byteSize: 38_000_000, modifiedAt: now, capturedAt: now, cameraModel: "Canon EOS R6"),
                    PhotoFile(url: base.appendingPathComponent("IMG_4821.XMP"), kind: .sidecar, byteSize: 8_000, modifiedAt: now)
                ],
                capturedAt: now,
                cameraModel: "Canon EOS R6",
                groupKey: "sample-moment-1",
                decision: .keep,
                rating: 4,
                isFavorite: true,
                colorLabel: .green,
                processedAt: now,
                issues: []
            ),
            PhotoBundle(
                title: "IMG_4822",
                files: [
                    PhotoFile(url: base.appendingPathComponent("IMG_4822.JPG"), kind: .display, byteSize: 4_100_000, modifiedAt: now, capturedAt: now.addingTimeInterval(2), cameraModel: "Canon EOS R6"),
                    PhotoFile(url: base.appendingPathComponent("IMG_4822.CR3"), kind: .raw, byteSize: 37_000_000, modifiedAt: now, capturedAt: now.addingTimeInterval(2), cameraModel: "Canon EOS R6")
                ],
                capturedAt: now.addingTimeInterval(2),
                cameraModel: "Canon EOS R6",
                groupKey: "sample-moment-1",
                decision: .undecided,
                rating: 0,
                colorLabel: .yellow,
                issues: [
                    CullingIssue(
                        kind: .possibleBlur,
                        summary: "疑似模糊",
                        detail: "同组里有更清晰的候选。",
                        confidence: 0.68
                    )
                ]
            ),
            PhotoBundle(
                title: "iPhone_Trip_094",
                files: [
                    PhotoFile(url: base.appendingPathComponent("iPhone_Trip_094.HEIC"), kind: .display, byteSize: 2_300_000, modifiedAt: now, capturedAt: now.addingTimeInterval(3600), cameraModel: "Apple iPhone 15 Pro")
                ],
                capturedAt: now.addingTimeInterval(3600),
                cameraModel: "Apple iPhone 15 Pro",
                groupKey: "sample-moment-2",
                decision: .reject,
                rating: 0,
                colorLabel: .red,
                issues: [
                    CullingIssue(
                        kind: .lowResolutionCopy,
                        summary: "低清副本",
                        detail: "这张更像社交平台保存图。",
                        confidence: 0.72
                    )
                ]
            )
        ]
    }
}
