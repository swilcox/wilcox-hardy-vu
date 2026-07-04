import Foundation
import QuartzCore

/// The VU scale is linear in *voltage*, not dB: a tick at `d` dB sits at
/// 10^(d/20) of the 0 VU deflection. Full scale is +3 VU.
enum VUScale {
    static let minDB = -20.0
    static let maxDB = 3.0
    static let fullScaleVoltage = pow(10.0, maxDB / 20.0)   // ≈ 1.4125

    /// Arc position (0…1) for a level given in dB relative to 0 VU.
    static func position(db: Double) -> Double {
        pow(10.0, db / 20.0) / fullScaleVoltage
    }

    static let zeroVUPosition = position(db: 0)              // ≈ 0.708
}

/// Second-order needle dynamics per the VU ballistic spec: ~300 ms to 99%
/// of reading with ~1% overshoot. Underdamped so the needle has the
/// characteristic wobble, plus an inelastic bounce off the end pins.
struct NeedleSpring {
    var position = 0.0
    private var velocity = 0.0

    private let omega = 2.0 * .pi * 2.1   // natural frequency ≈ 2.1 Hz
    private let zeta = 0.62               // damping ratio

    mutating func step(target: Double, dt: Double) {
        // Sub-step for numerical stability at display-refresh dt.
        let steps = max(1, Int((dt / 0.004).rounded(.up)))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            let accel = omega * omega * (target - position) - 2 * zeta * omega * velocity
            velocity += accel * h
            position += velocity * h

            if position < -0.005 {
                position = -0.005
                velocity = abs(velocity) * 0.25
            } else if position > 1.03 {
                position = 1.03
                velocity = -abs(velocity) * 0.25
            }
        }
    }
}

/// Drives both needles from the audio mailbox at display rate.
final class MeterModel: ObservableObject {
    @Published private(set) var leftPosition = 0.0
    @Published private(set) var rightPosition = 0.0
    /// 0…1 brightness of the overload lamps (lit above 0 VU, fades out).
    @Published private(set) var leftLamp = 0.0
    @Published private(set) var rightLamp = 0.0

    /// dBFS level that reads 0 VU. -14 dBFS is a sane default for program
    /// material routed from another app.
    var referenceDBFS = -14.0

    private var springLeft = NeedleSpring()
    private var springRight = NeedleSpring()
    private var lastTime = CACurrentMediaTime()

    func tick(levels: (left: Float, right: Float)) {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTime, 0.05)
        lastTime = now

        let reference = pow(10.0, referenceDBFS / 20.0)
        let targetLeft = Double(levels.left) / reference / VUScale.fullScaleVoltage
        let targetRight = Double(levels.right) / reference / VUScale.fullScaleVoltage

        springLeft.step(target: min(targetLeft, 1.4), dt: dt)
        springRight.step(target: min(targetRight, 1.4), dt: dt)

        leftPosition = springLeft.position
        rightPosition = springRight.position

        // Lamp follows the needle, not the raw signal: it lights only while
        // the needle is visibly in the red zone, then fades.
        let lampDecay = pow(0.05, dt)   // fades to 5% in one second
        leftLamp = leftPosition >= VUScale.zeroVUPosition ? 1.0 : leftLamp * lampDecay
        rightLamp = rightPosition >= VUScale.zeroVUPosition ? 1.0 : rightLamp * lampDecay
    }
}
