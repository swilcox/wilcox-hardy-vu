# VU Meter

A macOS app that displays photorealistic analog VU meters for the left and
right channels of any audio input device — point it at BlackHole, Loopback,
or an Audio Hijack virtual device to meter whatever you route into it.

![Retro theme](docs/retro.png)

## Build & run

```sh
./build.sh --run
```

This compiles the SwiftPM package and assembles `build/VUMeter.app` (a real
bundle is required so macOS shows the microphone-permission prompt and
remembers the grant). Requires macOS 13+ and Xcode command-line tools.

## Usage

- **Input** — pick the capture device. On launch the app auto-selects a
  virtual loopback device (BlackHole / Loopback / Soundflower) if one is
  installed, otherwise the system default input.
- **Theme** — switch meter faces. Themes are plain data (`Theme.swift`);
  add a `VUTheme` instance and append it to `VUTheme.all` to create one.
- **0 VU** — calibration: which dBFS level reads 0 VU (default −14 dBFS).
- The **PEAK** lamp lights when a channel crosses 0 VU and fades out.

## How it works

- `AudioCapture.swift` — CoreAudio device enumeration + an `AVAudioEngine`
  input tap computing per-channel RMS on the audio thread.
- `MeterModel.swift` — needle ballistics per the VU spec: an underdamped
  second-order spring (~300 ms rise, slight overshoot, bounce off the end
  pins). The scale is linear in voltage, as on real hardware, so 0 VU sits
  ~71% of the way across the arc.
- `VUMeterView.swift` — the dial is drawn entirely in a SwiftUI `Canvas`:
  bezel, corner screws, aged paper face, backlight, tick arcs, the
  "Wilcox-Hardy" script logotype (auto-sized to fit), needle with cast
  shadow, and glass reflections.

## Design-check renders

```sh
.build/release/VUMeter --preview out.png ["Midnight Broadcast"]
```

renders the meter pair to a PNG without needing audio.
