import AppKit
import SwiftUI

@main
struct MakeDMGBackground {
    static let canvasWidth: CGFloat = 640
    static let canvasHeight: CGFloat = 380

    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count == 1 else {
            fail("usage: make_dmg_background <output-folder>")
        }
        let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        try MainActor.assumeIsolated {
            var renderError: Error?
            let render = {
                let view = DMGBackgroundView()
                    .frame(width: canvasWidth, height: canvasHeight)
                    .environment(\.colorScheme, .light)
                do {
                    try write(view, scale: 1, to: folder.appending(path: "background.png"))
                    try write(view, scale: 2, to: folder.appending(path: "background@2x.png"))
                } catch {
                    renderError = error
                }
            }
            if let light = NSAppearance(named: .aqua) {
                light.performAsCurrentDrawingAppearance(render)
            } else {
                render()
            }
            if let renderError {
                throw renderError
            }
        }
    }

    @MainActor
    static func write(_ view: some View, scale: CGFloat, to file: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        guard let cgImage = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        else {
            fail("could not render \(file.lastPathComponent)")
        }
        try png.write(to: file)
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}

private struct DMGBackgroundView: View {
    private let canvasColor = Color.white
    private let laneWidth: CGFloat = 248
    private let laneHeight: CGFloat = 340
    private let gapWidth: CGFloat = 104

    var body: some View {
        ZStack {
            canvasColor

            HStack(spacing: 0) {
                LanePanel(
                    symbol: "circle.dashed",
                    symbolColor: Color.black.opacity(0.45),
                    title: "Backlog",
                    count: 1,
                    isDropZone: false
                )
                .frame(width: laneWidth, height: laneHeight)

                MigrationArrow()
                    .frame(width: gapWidth, height: laneHeight)

                LanePanel(
                    symbol: "checkmark.circle.fill",
                    symbolColor: Color(red: 0.16, green: 0.72, blue: 0.32),
                    title: "Done",
                    count: 0,
                    isDropZone: true
                )
                .frame(width: laneWidth, height: laneHeight)
            }
        }
    }
}

private struct LanePanel: View {
    let symbol: String
    let symbolColor: Color
    let title: String
    let count: Int
    let isDropZone: Bool

    private let laneColor = Color(red: 0.945, green: 0.945, blue: 0.955)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(symbolColor)

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.86))

                Text("\(count)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.black.opacity(0.54))
                    .padding(.horizontal, 6)
                    .frame(minWidth: 20, minHeight: 18)
                    .background(Capsule().fill(Color.black.opacity(0.075)))

                Spacer(minLength: 4)

                HeaderCircleButton(symbol: "plus")
                HeaderCircleButton(symbol: "ellipsis")
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Group {
                if isDropZone {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.35))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    Color.black.opacity(0.18),
                                    style: StrokeStyle(lineWidth: 1.25, dash: [5, 5])
                                )
                        )
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.075), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.045), radius: 4, y: 1.5)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 236)
            .padding(.horizontal, 10)

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                Text("New task")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(Color.black.opacity(0.38))
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(laneColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
                )
        )
    }
}

private struct HeaderCircleButton: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.black.opacity(0.54))
            .frame(width: 22, height: 22)
            .background(
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.09), lineWidth: 0.75))
            )
    }
}

private struct MigrationArrow: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 150)
            ArrowShape()
                .stroke(
                    LinearGradient(
                        colors: [Color.black.opacity(0.16), Color.black.opacity(0.52)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 3.25, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 44, height: 24)
            Spacer()
        }
    }
}

private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        path.move(to: CGPoint(x: rect.minX, y: midY))
        path.addLine(to: CGPoint(x: rect.maxX - 2, y: midY))
        path.move(to: CGPoint(x: rect.maxX - 12, y: rect.minY + 2))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: midY))
        path.addLine(to: CGPoint(x: rect.maxX - 12, y: rect.maxY - 2))
        return path
    }
}
