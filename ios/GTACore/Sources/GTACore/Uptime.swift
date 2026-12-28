/// Seconds since the first question, by a clock that nobody sets. The one on the wall jumps when the phone corrects it, and a search that went by it would not stop.
/// A plain number, so that "for as long as it takes", `.infinity`, can be added to it; `Duration` cannot hold that and ends the game.
enum Uptime {
    private static let start = ContinuousClock.now
    static var now: Double {
        let since = start.duration(to: .now).components
        return Double(since.seconds) + Double(since.attoseconds) * 1e-18
    }
}
