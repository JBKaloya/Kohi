import CoreMotion
import Observation

/// How far the phone is tilted from however you are holding it, as two
/// sprung numbers in about -1...1.
///
/// Relative rather than absolute on purpose: the effect should start from rest
/// whether you are sitting upright at a table or lying down, so the first
/// reading becomes the origin. The resting pose then follows the phone slowly,
/// so a new grip settles back to flat instead of leaving the card pressed.
@Observable
final class DeviceTilt {
    /// Side to side. Positive is the right edge going away from you.
    private(set) var roll: Double = 0
    /// Front to back. Positive is the top edge going away from you.
    private(set) var pitch: Double = 0

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var reference: CMAttitude?
    @ObservationIgnored private var rest = (roll: 0.0, pitch: 0.0)
    @ObservationIgnored private var velocity = (roll: 0.0, pitch: 0.0)
    @ObservationIgnored private var lastSample: TimeInterval?

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = Motion.Parallax.updateInterval
        // `xArbitraryZVertical` keeps the reference frame from chasing magnetic
        // north, which would make the card drift while the phone sits still.
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            apply(motion)
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        reference = nil
        rest = (0, 0)
        velocity = (0, 0)
        lastSample = nil
        roll = 0
        pitch = 0
    }

    private func apply(_ motion: CMDeviceMotion) {
        guard let reference else {
            // `multiply(byInverseOf:)` mutates, so the origin has to be a copy.
            self.reference = motion.attitude.copy() as? CMAttitude
            lastSample = motion.timestamp
            return
        }

        let relative = motion.attitude.copy() as! CMAttitude
        relative.multiply(byInverseOf: reference)

        // A late sample decays as much energy as the frames it stands for.
        let seconds = min(max(motion.timestamp - (lastSample ?? motion.timestamp), 0), 0.1)
        lastSample = motion.timestamp

        let follow = 1 - exp(-seconds / Motion.Parallax.recenter)
        rest.roll += (relative.roll - rest.roll) * follow
        rest.pitch += (relative.pitch - rest.pitch) * follow

        let range = Motion.Parallax.range
        let targetRoll = min(max((relative.roll - rest.roll) / range, -1), 1)
        let targetPitch = min(max((relative.pitch - rest.pitch) / range, -1), 1)

        let frames = seconds * 60
        roll = Self.spring(roll, &velocity.roll, toward: targetRoll, frames: frames)
        pitch = Self.spring(pitch, &velocity.pitch, toward: targetPitch, frames: frames)
    }

    /// The decay is raised to the frame count rather than multiplied by it,
    /// so the spring behaves the same on a busy main thread.
    private static func spring(_ value: Double, _ velocity: inout Double, toward target: Double, frames: Double) -> Double {
        velocity += (target - value) * Motion.Parallax.stiffness * frames
        velocity *= pow(Motion.Parallax.decay, frames)
        return value + velocity * frames
    }
}
