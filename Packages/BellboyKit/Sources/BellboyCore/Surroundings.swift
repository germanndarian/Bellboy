import Observation

/// What one part notices and another may like to know. The parts never know each other, only this.
@Observable
public final class Surroundings {
    /// True from the moment Afterglow switches to Night until it switches to another scene.
    public var isNight = false

    public init() {}
}
