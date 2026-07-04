import SwiftUI
import UniformTypeIdentifiers

/// Development helper: `VUMeter --preview out.png [theme-name]` renders the
/// meter pair to a PNG and exits, so the design can be checked without
/// routing audio.
enum PreviewRenderer {
    @MainActor
    static func runIfRequested() {
        renderIconIfRequested()
        let args = CommandLine.arguments
        guard let flagIndex = args.firstIndex(of: "--preview"),
              args.count > flagIndex + 1 else { return }

        let path = args[flagIndex + 1]
        let theme = args.count > flagIndex + 2 ? VUTheme.named(args[flagIndex + 2]) : .retro

        let scene = ZStack {
            CabinetBackground(theme: theme)
            MeterPairView(
                theme: theme,
                leftPosition: 0.52,
                rightPosition: 0.78,
                leftLamp: 0.0,
                rightLamp: 1.0
            )
            .padding(30)
        }
        .frame(width: 980, height: 420)

        let renderer = ImageRenderer(content: scene)
        renderer.scale = 2.0
        write(renderer, to: path)
        exit(0)
    }

    /// `VUMeter --icon out.png [theme-name]`: renders a 1024×1024 app icon —
    /// one meter set into a macOS-style squircle of cabinet material.
    @MainActor
    private static func renderIconIfRequested() {
        let args = CommandLine.arguments
        guard let flagIndex = args.firstIndex(of: "--icon"),
              args.count > flagIndex + 1 else { return }

        let path = args[flagIndex + 1]
        let theme = args.count > flagIndex + 2 ? VUTheme.named(args[flagIndex + 2]) : .retro

        // Apple's icon grid: an 824-point squircle centered on a 1024-point
        // transparent canvas, with the drop shadow baked in.
        let squircle = RoundedRectangle(cornerRadius: 185, style: .continuous)
        let scene = ZStack {
            squircle
                .fill(
                    LinearGradient(
                        colors: [theme.cabinetTop, theme.cabinetBottom],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .overlay(
                    RadialGradient(
                        colors: [.clear, .black.opacity(0.4)],
                        center: .center, startRadius: 150, endRadius: 620
                    )
                    .clipShape(squircle)
                )
                .overlay(
                    squircle.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.20), .white.opacity(0.02)],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 5
                    )
                )
                .shadow(color: .black.opacity(0.35), radius: 22, y: 12)
                .frame(width: 824, height: 824)

            VUMeterFace(theme: theme, position: 0.62, lamp: 0)
                .frame(width: 660)
                .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
        }
        .frame(width: 1024, height: 1024)

        let renderer = ImageRenderer(content: scene)
        renderer.isOpaque = false
        write(renderer, to: path)
        exit(0)
    }

    @MainActor
    private static func write(_ renderer: ImageRenderer<some View>, to path: String) {
        guard let cgImage = renderer.cgImage,
              let destination = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil
              ) else {
            FileHandle.standardError.write(Data("render failed\n".utf8))
            exit(1)
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        CGImageDestinationFinalize(destination)
    }
}
