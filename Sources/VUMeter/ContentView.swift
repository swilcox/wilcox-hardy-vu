import SwiftUI
import CoreAudio

/// The two meters set into the cabinet. Kept free of live state so the
/// preview renderer can reuse it.
struct MeterPairView: View {
    let theme: VUTheme
    let leftPosition: Double
    let rightPosition: Double
    let leftLamp: Double
    let rightLamp: Double

    var body: some View {
        HStack(spacing: 26) {
            meterUnit(label: "LEFT", position: leftPosition, lamp: leftLamp)
            meterUnit(label: "RIGHT", position: rightPosition, lamp: rightLamp)
        }
    }

    private func meterUnit(label: String, position: Double, lamp: Double) -> some View {
        VStack(spacing: 10) {
            VUMeterFace(theme: theme, position: position, lamp: lamp)
                .shadow(color: .black.opacity(0.55), radius: 14, x: 0, y: 8)
            Text(label)
                .font(.custom(theme.scaleFont, size: 13))
                .kerning(4)
                .foregroundColor(theme.plateText)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: -1)
        }
    }
}

struct CabinetBackground: View {
    let theme: VUTheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.cabinetTop, theme.cabinetBottom],
                startPoint: .top, endPoint: .bottom
            )
            // Vignette so the corners fall away like a lit console.
            RadialGradient(
                colors: [.clear, .black.opacity(0.45)],
                center: .center, startRadius: 120, endRadius: 700
            )
        }
        .ignoresSafeArea()
    }
}

struct ContentView: View {
    @StateObject private var capture = CaptureEngine()
    @StateObject private var meters = MeterModel()

    @AppStorage("themeName") private var themeName = VUTheme.retro.name
    @AppStorage("referenceDBFS") private var referenceDBFS = -6.0
    @State private var showSettings = false

    private let frameTimer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common)
        .autoconnect()

    private var theme: VUTheme { VUTheme.named(themeName) }

    var body: some View {
        ZStack {
            CabinetBackground(theme: theme)

            MeterPairView(
                theme: theme,
                leftPosition: meters.leftPosition,
                rightPosition: meters.rightPosition,
                leftLamp: meters.leftLamp,
                rightLamp: meters.rightLamp
            )
            .padding(.horizontal, 30)
            .padding(.top, 26)
            .padding(.bottom, 40)
        }
        .overlay(alignment: .bottomTrailing) {
            settingsButton
                .padding(.trailing, 14)
                .padding(.bottom, 12)
        }
        .overlay(alignment: .bottom) {
            if showSettings {
                controls
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let message = capture.statusMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                    .padding(.leading, 16)
                    .padding(.bottom, 14)
            }
        }
        .frame(minWidth: 700, minHeight: 380)
        .onAppear {
            // Migrate a stored theme name that no longer exists.
            if !VUTheme.all.contains(where: { $0.name == themeName }) {
                themeName = VUTheme.retro.name
            }
            capture.begin()
        }
        .onReceive(frameTimer) { _ in
            meters.referenceDBFS = referenceDBFS
            meters.tick(levels: capture.mailbox.read())
        }
        .preferredColorScheme(.dark)
    }

    private var controls: some View {
        HStack(spacing: 18) {
            Picker("Input", selection: Binding(
                get: { capture.selectedDeviceID },
                set: { capture.select(deviceID: $0) }
            )) {
                ForEach(capture.devices) { device in
                    Text(device.name).tag(device.id)
                }
            }
            .frame(maxWidth: 260)

            Picker("Theme", selection: $themeName) {
                ForEach(VUTheme.all) { theme in
                    Text(theme.name).tag(theme.name)
                }
            }
            .frame(maxWidth: 240)

            HStack(spacing: 8) {
                Text("0 VU")
                Slider(value: $referenceDBFS, in: -20...0)
                    .frame(width: 120)
                Text("\(Int(referenceDBFS)) dBFS")
                    .monospacedDigit()
                    .frame(width: 64, alignment: .leading)
            }
        }
        .controlSize(.small)
        .font(.system(size: 11))
        .foregroundColor(theme.plateText.opacity(0.9))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.black.opacity(0.45))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.18), .white.opacity(0.03)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
        )
    }

    /// An engraved cabinet plate, screwed in at each end, that presses in
    /// while the settings drawer is out.
    private var settingsButton: some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                showSettings.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                plateScrew
                Text("ADJUST")
                    .font(.custom(theme.scaleFont, size: 10))
                    .kerning(2.5)
                    .foregroundColor(theme.plateText.opacity(showSettings ? 1.0 : 0.85))
                    .shadow(color: .black.opacity(0.8), radius: 0, y: -1)
                plateScrew
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        LinearGradient(
                            colors: [theme.bezelLight, theme.bezelDark],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.22), .black.opacity(0.65)],
                                    startPoint: .top, endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
            )
            // Pressed in while the drawer is open, proud of the cabinet otherwise.
            .shadow(color: .black.opacity(showSettings ? 0.25 : 0.55),
                    radius: showSettings ? 1 : 3, y: showSettings ? 1 : 2)
            .scaleEffect(showSettings ? 0.97 : 1.0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Settings")
    }

    private var plateScrew: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color(white: 0.65), Color(white: 0.30)],
                    center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 0, endRadius: 5
                )
            )
            .frame(width: 5, height: 5)
            .overlay(
                Rectangle()
                    .fill(.black.opacity(0.7))
                    .frame(width: 4, height: 0.8)
                    .rotationEffect(.degrees(showSettings ? 90 : 25))
            )
    }
}
