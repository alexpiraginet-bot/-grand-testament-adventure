// How the hour of the village reaches everything else: the light, the houses and the missions.
import Foundation

extension GameSimulation {
    /// The time of day in words, for the panels.
    public var hourLabel: String { home.isFixed ? life.period.label : home.clock.label }

    /// A passage that names no hour is not lived in the dark: near its place the day waits in the light of the late afternoon.
    /// Who comes there at night finds the night.
    private var hours: ClosedRange<Double>? {
        if let asked = home.hours { return asked }
        // A scene is lived in one light. It says itself when the hour changes. After a sleep or a rest the day goes on until he is back in it,
        // and on his bed the hours are his own.
        if bed?.isActive == true { return nil }
        let now = home.clock.hour...home.clock.hour
        if let play = episodes?.play { return play.hour.map { DayClock.suits(home.clock.hour, $0) } == false ? nil : now }
        if mercy?.evening.holdsTheSun == true { return now }
        guard !isVisiting, bed?.isNear(hero.pos) != true, missions.phase == .line || missions.phase == .play && (distanceToGoal ?? .infinity) < 90 else { return nil }
        return DayClock.dawn...DayClock.filmed
    }

    /// A scene wants this time of the day, or this hour of it. The hours fly there, as when he rests. `isCut`: it is there at once,
    /// streets and all. While he sleeps nobody asks for anything.
    func turn(to p: SunPeriod, at hour: Double? = nil, isCut: Bool = false) {
        guard bed?.isAsleep != true else { return }
        let isAnother = life.period != p || !home.clock.isRunning && !DayClock.suits(home.clock.hour, p)
        if life.period != p { life.show(p) }
        if isAnother, !home.isFixed {
            home.known = p
            home.clock.run(to: hour ?? DayClock.hour(of: p), in: 2.6)
        }
        guard isCut else { return }
        if isAnother { people?.isSettled = false }
        settleLight()
    }

    /// He slept or rested in the middle of a mission. It waits for him, and where it goes on the hours pass until it is its time again.
    private func returnToScene() {
        guard let play = episodes?.play, play.phase == .play, let p = play.hour, life.period != p, !home.clock.isRunning, bed?.isActive != true, !rest.isActive,
              play.goal.map({ distance($0, hero.pos) < 40 }) ?? true else { return }
        turn(to: p, at: play.scene.darkHour)
        life.say(p == .morning ? "As horas passam até a manhã seguinte." : p == .sunset ? "As horas passam até o entardecer." : "As horas passam até a noite.", 4)
    }

    /// Once a frame, after the houses.
    func passTime(_ dt: Double) {
        returnToScene()
        let before = home.clock
        // A night in his bed goes by under the sky, even where the light stands still by day.
        if home.isFixed && !home.clock.isRunning { standStill(dt) } else { goOn(dt) }
        (home.known, home.wasFixed) = (life.period, home.isFixed)
        burnOil(home.clock.hours(since: before))
        // In the daylight he puts it out.
        if let house = home.house?.id, before.hour < DayClock.lampless, home.clock.hour >= DayClock.lampless { life.light(house, false) }
        life.flame = isHome ? (0.35 + 0.65 * smoothstep(home.oil, 0, 0.12)) * (bed?.lampLight ?? 1) : 1
        greetMorning()
        people?.hour = home.clock.hour
        if dt > 0 { keepStalls() }
        tellOfHome(dt)
        if Int(home.clock.hour) != Int(before.hour) && !home.clock.isRunning { home.persist() }
        // The end of a night or of a rest.
        if before.isRunning && !home.clock.isRunning {
            if bed?.isAsleep == true { life.say("\(home.clock.day)º dia em Cafarnaum. A vila acordou.", 7) }
            home.persist()
            life.persist()
        }
    }

    /// A scene of the last hour of full darkness: the next one, when it is another time.
    func goToTheEndOfTheNight() {
        guard !home.isFixed else { return }
        people?.isSettled = false
        home.clock.skip(to: DayClock.dark)
        home.known = .night
        light = DayCourse.light(at: home.clock.hour)
    }

    private func goOn(_ dt: Double) {
        // A mat, a bench or the way of a mission: the hours fly to the time that was asked for.
        if !home.clock.isRunning {
            if life.period != home.known {
                home.clock.run(to: DayClock.hour(of: life.period), in: 2.6)
            } else if let asked = home.hours, !asked.contains(home.clock.hour) {
                home.clock.run(to: asked.lowerBound, in: 6)
            }
        }
        // Whoever sits down to rest does not count the hours.
        let pace = home.clock.isRunning ? dayPace : bed?.isSitting == true && !isBedtime ? 18 : 1
        home.clock.tick(dt * pace, hold: hours)
        if !home.clock.isRunning { life.follow(home.clock.period) }
        light = DayCourse.light(at: home.clock.hour)
    }

    private func standStill(_ dt: Double) {
        if !home.wasFixed { light = DayLight(life.period) }
        // The count of the days goes on with every rest.
        if life.period != home.clock.period { home.clock.skip(to: DayClock.hour(of: life.period)) }
        light.update(life.period, dt * dayPace)
    }

    /// Inside his own walls.
    public var isHome: Bool { home.house.map { world.physics.home(at: hero.pos)?.id == $0.id } ?? false }

    private func burnOil(_ hours: Double) {
        guard let house = home.house?.id, hours > 0, life.lamps.contains(house), home.clock.hour > DayClock.dusk - 1.6 || home.clock.hour < DayClock.lampless else { return }
        home.oil = max(0, home.oil - hours / HomeLife.burning)
        if home.oil == 0 { life.light(house, false); life.say("O azeite da lamparina acabou. Pela manhã ela é abastecida.") }
    }
}
