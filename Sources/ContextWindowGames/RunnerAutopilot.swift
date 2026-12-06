/// Plays Runner by itself, for the demo recording (`ContextWindow --demo`): it taps Space just in time
/// to clear the next hazard, with the hazard passing under the middle of the jump.
public enum RunnerAutopilot {
    /// How far into a plain (unheld) jump the hazard should be right under the player. A jump lasts
    /// 2 × 330 / 1100 = 0.6 s and is highest at 0.3 s; a little earlier leaves more time to land
    /// before the next hazard as the game speeds up.
    static let aimTime = 0.27

    /// True when a jump started now clears the next hazard ahead.
    public static func shouldJump(_ runner: Runner) -> Bool {
        guard runner.y <= Runner.groundY else { return false }
        let front = Runner.playerX + Runner.playerW
        guard let next = runner.hazards.first(where: { $0.x + $0.w > Runner.playerX }) else { return false }
        let gap = next.x - front
        // The hazard's middle is under the player's middle `aimTime` from now.
        let travel = runner.speed * aimTime - (Runner.playerW + next.w) / 2
        return gap <= travel
    }

    /// Starts the game, then taps Space (press and let go) whenever a jump is due. Call before each step.
    public static func drive(_ runner: inout Runner) {
        guard !runner.isOver else { return }
        if !runner.isStarted || shouldJump(runner) {
            runner.press()
            runner.release()
        }
    }
}
