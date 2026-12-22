import AppKit
import Foundation
import QuartzCore
import simd

// MARK: - Analytical spring

/// Closed-form solution of a damped harmonic oscillator, parameterized like SwiftUI's Spring
/// by response (natural period in seconds) and dampingRatio.
/// Because the state after dt is computed exactly, 60Hz, 120Hz, and variable ProMotion
/// refresh rates trace the same trajectory.
struct AnalyticalSpring: Equatable, Sendable {
    var value: Float
    var velocity: Float = 0

    init(_ value: Float = 0) {
        self.value = value
    }

    mutating func snap(to target: Float) {
        value = target
        velocity = 0
    }

    /// Advances exactly dt seconds toward a fixed target.
    mutating func advance(toward target: Float, dt: Float, response: Float, dampingRatio: Float) {
        guard dt > 0 else { return }
        let omega = 2 * Float.pi / max(response, 0.005)
        let zeta = max(dampingRatio, 0.05)
        let x0 = value - target
        let v0 = velocity
        if abs(zeta - 1) < 1e-3 {
            // Critically damped: x(t) = (c1 + c2 t) e^(-omega t)
            let c1 = x0
            let c2 = v0 + omega * x0
            let e = exp(-omega * dt)
            value = target + (c1 + c2 * dt) * e
            velocity = (c2 - omega * (c1 + c2 * dt)) * e
        } else if zeta < 1 {
            // Under-damped.
            let wd = omega * sqrt(1 - zeta * zeta)
            let a = zeta * omega
            let c1 = x0
            let c2 = (v0 + a * x0) / wd
            let e = exp(-a * dt)
            let cosT = cos(wd * dt)
            let sinT = sin(wd * dt)
            let osc = c1 * cosT + c2 * sinT
            value = target + e * osc
            velocity = e * (-a * osc + wd * (-c1 * sinT + c2 * cosT))
        } else {
            // Over-damped.
            let root = sqrt(zeta * zeta - 1)
            let r1 = -omega * (zeta - root)
            let r2 = -omega * (zeta + root)
            let c2 = (v0 - r1 * x0) / (r2 - r1)
            let c1 = x0 - c2
            let e1 = exp(r1 * dt)
            let e2 = exp(r2 * dt)
            value = target + c1 * e1 + c2 * e2
            velocity = c1 * r1 * e1 + c2 * r2 * e2
        }
        if !value.isFinite || !velocity.isFinite {
            snap(to: target)
        }
    }

    func isSettled(at target: Float, positionTolerance: Float, velocityTolerance: Float) -> Bool {
        abs(value - target) <= positionTolerance && abs(velocity) <= velocityTolerance
    }
}

// MARK: - Tuning

enum CardMotionTuning {
    /// Critically damped travel across the table.
    static let travelResponse: Float = 0.30
    static let travelDamping: Float = 1.0
    /// Lightly under-damped drop / return, for an organic settle.
    static let settleResponse: Float = 0.26
    static let settleDamping: Float = 0.86
    /// Grabbed card follows the pointer almost rigidly.
    static let dragResponse: Float = 0.035
    /// Each trailing card in a dragged stack lags a little more.
    static let stackLagPerCard: Float = 0.014
    static let dragDamping: Float = 1.0
    static let liftResponse: Float = 0.16
    static let tiltResponse: Float = 0.12
    /// Seconds for a full 3D flip (half turn).
    static let flipDuration: Float = 0.30
    static let maxTilt: Float = 14 * .pi / 180
    static let maxRoll: Float = 6 * .pi / 180
    /// Points per second of pointer speed that maps to the maximum tilt.
    static let tiltSpeedScale: Float = 2600
    static let positionTolerance: Float = 0.1
    static let velocityTolerance: Float = 0.5
    static let angleTolerance: Float = 0.0015
    static let cascadeGravity: Float = 2200
    static let cascadeRestitution: Float = 0.80
}
// MARK: - Card motion engine

/// Keeps the visual state of every card (position, velocity, lift, tilt, flip) separate from the
/// logical game state. Each frame it springs the visuals toward the latest target scene coming
/// from the layout, so moves, drags, undo, and flips animate at the display refresh and can be
/// interrupted at any moment.
@MainActor
final class CardMotionEngine {
    struct Visual {
        var x = AnalyticalSpring()
        var y = AnalyticalSpring()
        var elevation = AnalyticalSpring()
        var tiltX = AnalyticalSpring()
        var tiltY = AnalyticalSpring()
        var roll = AnalyticalSpring()
        /// Current flip angle and where the running flip started and ends.
        var flip: Float = 0
        var flipFrom: Float = 0
        var flipTo: Float = 0
        var flipElapsed: Float = 0
        var flipping = false
        var faceDown = false
        var held = false
        /// Launched from a drop / release: use the lightly under-damped settle.
        var settling = false
        var target = CardInstance()
    }

    private(set) var visuals: [Int32: Visual] = [:]
    private var lastScene: MetalTableScene?
    private var dealSerial: Int?
    private var lastTime: CFTimeInterval?
    private var reduceMotionOverride: Bool?

    // Pointer velocity for the drag tilt.
    private var lastHeldCenter: SIMD2<Float>?
    private var lastHeldTime: CFTimeInterval?
    private var pointerVelocity = SIMD2<Float>(0, 0)
    private var dragActive = false

    // Victory cascade.
    private(set) var cascade = VictoryCascade()
    private var cascadeRunning = false
    private var wonLast = false

    var reduceMotion: Bool {
        reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func setReduceMotionForTesting(_ value: Bool?) {
        reduceMotionOverride = value
    }

    var isDragging: Bool { dragActive }
    var isCascadeRunning: Bool { cascadeRunning }

    /// True while anything still moves and the display link must keep running.
    var hasActiveMotion: Bool {
        if cascadeRunning { return true }
        // A held stack keeps animating only while it or its tilt is still moving; a hand held
        // perfectly still lets the link pause until the next pointer event.
        if dragActive && simd_length(pointerVelocity) > 2 { return true }
        for (_, v) in visuals where !isSettled(v) { return true }
        return false
    }

    private func isSettled(_ v: Visual) -> Bool {
        if v.flipping { return false }
        let t = v.target
        if !v.x.isSettled(at: t.center.x, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { return false }
        if !v.y.isSettled(at: t.center.y, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { return false }
        if abs(v.elevation.value - targetElevation(v)) > 0.01 { return false }
        if abs(v.tiltX.value) > CardMotionTuning.angleTolerance || abs(v.tiltY.value) > CardMotionTuning.angleTolerance { return false }
        if abs(v.roll.value - t.rotationZ) > CardMotionTuning.angleTolerance { return false }
        return true
    }

    private func targetElevation(_ v: Visual) -> Float {
        v.held ? 1 : v.target.elevation
    }

    /// Forgets all motion. The next scene is drawn exactly as given.
    func reset() {
        visuals.removeAll()
        lastScene = nil
        lastTime = nil
        lastHeldCenter = nil
        lastHeldTime = nil
        pointerVelocity = .zero
        dragActive = false
        cascade.reset()
        cascadeRunning = false
        wonLast = false
    }

    /// Advances motion to `time` (the display link's target presentation timestamp) and returns
    /// the cards to draw: stationary cards first (scene order), then moving / flipping / held
    /// cards, then the victory cascade.
    @discardableResult
    func step(scene: MetalTableScene, at time: CFTimeInterval) -> [CardInstance] {
        var dt: Float = 0
        if let lastTime {
            dt = Float(max(0, min(time - lastTime, 0.1)))
        }
        lastTime = time

        if let dealSerial, dealSerial != scene.dealSerial {
            // New deal, replay, or game switch: no motion carries over.
            reset()
            lastTime = time
        }
        dealSerial = scene.dealSerial

        let reduce = reduceMotion
        let first = lastScene == nil
        syncTargets(scene: scene, snapAll: first || reduce)
        updatePointerVelocity(time: time, dt: dt)
        integrate(dt: dt, reduce: reduce || first)
        updateCascade(scene: scene, dt: dt, reduce: reduce)
        lastScene = scene
        return compose(scene: scene)
    }

    private static func isFaceDown(_ card: CardInstance) -> Bool {
        card.sliceIndex == CardSliceLayout.backSlice
    }

    private static func restFlip(_ card: CardInstance) -> Float {
        isFaceDown(card) ? .pi : 0
    }

    private func syncTargets(scene: MetalTableScene, snapAll: Bool) {
        var seen = Set<Int32>()
        var heldNow = false
        for card in scene.cards {
            let id = card.cardID
            guard id != CardInstance.noCardID else { continue }
            seen.insert(id)
            let held = (card.flags & CardInstance.flagHeld) != 0
            if held { heldNow = true }
            let down = Self.isFaceDown(card)
            if var v = visuals[id] {
                let wasHeld = v.held
                if down != v.faceDown {
                    // Face changed: start a 3D flip toward the canonical target side (pi or 0/2pi),
                    // so interrupting a flip mid-turn still lands cleanly on the new face.
                    if reduceMotion || snapAll {
                        v.flip = down ? .pi : 0
                        v.flipping = false
                    } else {
                        let current = v.flip.truncatingRemainder(dividingBy: 2 * .pi)
                        let normalized = current < 0 ? current + 2 * .pi : current
                        v.flip = normalized
                        v.flipFrom = normalized
                        v.flipTo = down ? .pi : (normalized >= .pi ? 2 * .pi : 0)
                        v.flipElapsed = 0
                        v.flipping = true
                    }
                    v.faceDown = down
                }
                if wasHeld && !held {
                    v.settling = true
                }
                if held {
                    v.settling = false
                }
                v.held = held
                v.target = card
                if snapAll {
                    snap(&v)
                }
                visuals[id] = v
            } else if !snapAll, !reduceMotion, let spawn = scene.spawnTransitions[id] {
                var v = Visual()
                v.target = card
                v.held = held
                v.faceDown = down
                v.x.snap(to: spawn.origin.x)
                v.y.snap(to: spawn.origin.y)
                v.elevation.snap(to: max(0.35, targetElevation(v)))
                v.roll.snap(to: card.rotationZ)
                v.tiltX.snap(to: 0)
                v.tiltY.snap(to: 0)
                let startFlip: Float = spawn.faceDown ? .pi : 0
                v.flip = startFlip
                if spawn.faceDown != down {
                    v.flipFrom = startFlip
                    v.flipTo = down ? .pi : 2 * .pi
                    v.flipElapsed = 0
                    v.flipping = true
                } else {
                    v.flipping = false
                }
                visuals[id] = v
            } else {
                var v = Visual()
                v.target = card
                v.held = held
                v.faceDown = down
                v.flip = Self.restFlip(card)
                snap(&v)
                visuals[id] = v
            }
        }
        for id in visuals.keys where !seen.contains(id) {
            visuals.removeValue(forKey: id)
        }
        if dragActive && !heldNow {
            // Released: tilt springs back to flat.
            pointerVelocity = .zero
            lastHeldCenter = nil
            lastHeldTime = nil
        }
        dragActive = heldNow
    }

    private func snap(_ v: inout Visual) {
        v.x.snap(to: v.target.center.x)
        v.y.snap(to: v.target.center.y)
        v.elevation.snap(to: targetElevation(v))
        v.roll.snap(to: v.target.rotationZ)
        v.tiltX.snap(to: 0)
        v.tiltY.snap(to: 0)
        v.flip = Self.restFlip(v.target)
        v.flipping = false
    }

    private func updatePointerVelocity(time: CFTimeInterval, dt: Float) {
        guard dragActive else { return }
        // Leader = held card with stack index 0.
        guard let leader = visuals.values.first(where: { $0.held && $0.target.stackIndex <= 0 })
            ?? visuals.values.first(where: { $0.held }) else { return }
        let center = leader.target.center
        if let last = lastHeldCenter, let lastT = lastHeldTime {
            let d = Float(time - lastT)
            if d > 1e-4 {
                let instant = (center - last) / d
                let alpha = 1 - exp(-d / 0.03)
                pointerVelocity += (instant - pointerVelocity) * alpha
                lastHeldCenter = center
                lastHeldTime = time
            } else if dt > 0 {
                // Pointer stopped sending events: decay toward zero.
                pointerVelocity *= exp(-dt / 0.05)
            }
        } else {
            lastHeldCenter = center
            lastHeldTime = time
        }
    }

    private func integrate(dt: Float, reduce: Bool) {
        var heldByIndex: [Int32: Int32] = [:]
        for (id, v) in visuals where v.held {
            heldByIndex[max(0, v.target.stackIndex)] = id
        }

        let vx = max(-1, min(1, pointerVelocity.x / CardMotionTuning.tiltSpeedScale))
        let vy = max(-1, min(1, pointerVelocity.y / CardMotionTuning.tiltSpeedScale))
        let tiltTargetY = vx * CardMotionTuning.maxTilt
        let tiltTargetX = -vy * CardMotionTuning.maxTilt
        let rollTarget = vx * CardMotionTuning.maxRoll

        for (id, var v) in visuals {
            if reduce {
                snap(&v)
                visuals[id] = v
                continue
            }
            guard dt > 0 else { continue }
            var tx = v.target.center.x
            var ty = v.target.center.y
            var response = v.settling ? CardMotionTuning.settleResponse : CardMotionTuning.travelResponse
            var damping = v.settling ? CardMotionTuning.settleDamping : CardMotionTuning.travelDamping
            if v.held {
                let index = max(0, v.target.stackIndex)
                response = CardMotionTuning.dragResponse + CardMotionTuning.stackLagPerCard * Float(index)
                damping = CardMotionTuning.dragDamping
                if index > 0, let aboveID = heldByIndex[index - 1], let above = visuals[aboveID] {
                    // Keep the stack spacing of the targets, but follow where the card above is now.
                    tx = above.x.value + (v.target.center.x - above.target.center.x)
                    ty = above.y.value + (v.target.center.y - above.target.center.y)
                }
            }
            v.x.advance(toward: tx, dt: dt, response: response, dampingRatio: damping)
            v.y.advance(toward: ty, dt: dt, response: response, dampingRatio: damping)

            // Lift: in the hand, or while travelling / flipping.
            var lift = targetElevation(v)
            let travel = hypot(v.x.value - v.target.center.x, v.y.value - v.target.center.y)
            if !v.held && travel > 1.5 { lift = max(lift, 0.55) }
            if v.flipping {
                let turn = abs(sin(v.flip))
                lift = max(lift, 0.35 + 0.5 * turn)
            }
            v.elevation.advance(toward: lift, dt: dt, response: CardMotionTuning.liftResponse, dampingRatio: 1)

            if v.held {
                v.tiltX.advance(toward: tiltTargetX, dt: dt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
                v.tiltY.advance(toward: tiltTargetY, dt: dt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
                v.roll.advance(toward: v.target.rotationZ + rollTarget, dt: dt, response: CardMotionTuning.tiltResponse, dampingRatio: 0.9)
            } else {
                v.tiltX.advance(toward: 0, dt: dt, response: CardMotionTuning.tiltResponse, dampingRatio: 1)
                v.tiltY.advance(toward: 0, dt: dt, response: CardMotionTuning.tiltResponse, dampingRatio: 1)
                v.roll.advance(toward: v.target.rotationZ, dt: dt, response: 0.18, dampingRatio: 1)
            }

            if v.flipping {
                v.flipElapsed += dt
                let t = min(1, v.flipElapsed / CardMotionTuning.flipDuration)
                let e = t * t * (3 - 2 * t)
                v.flip = v.flipFrom + (v.flipTo - v.flipFrom) * e
                if t >= 1 {
                    v.flip = v.flipTo.truncatingRemainder(dividingBy: 2 * .pi)
                    v.flipping = false
                }
            }

            // Snap tiny remainders so the table reaches exact rest and the link can pause.
            if !v.held && !v.flipping {
                if v.x.isSettled(at: v.target.center.x, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { v.x.snap(to: v.target.center.x) }
                if v.y.isSettled(at: v.target.center.y, positionTolerance: CardMotionTuning.positionTolerance, velocityTolerance: CardMotionTuning.velocityTolerance) { v.y.snap(to: v.target.center.y) }
                if v.x.value == v.target.center.x && v.y.value == v.target.center.y {
                    v.settling = false
                    if abs(v.elevation.value - v.target.elevation) < 0.01 { v.elevation.snap(to: v.target.elevation) }
                    if abs(v.tiltX.value) < CardMotionTuning.angleTolerance { v.tiltX.snap(to: 0) }
                    if abs(v.tiltY.value) < CardMotionTuning.angleTolerance { v.tiltY.snap(to: 0) }
                    if abs(v.roll.value - v.target.rotationZ) < CardMotionTuning.angleTolerance { v.roll.snap(to: v.target.rotationZ) }
                }
            }
            visuals[id] = v
        }
    }

    private func updateCascade(scene: MetalTableScene, dt: Float, reduce: Bool) {
        if scene.won && !reduce {
            if !wonLast {
                cascade.start(cards: scene.victoryCards, canvas: scene.canvasSize, seed: UInt64(truncatingIfNeeded: scene.dealSerial) &+ 1)
                cascadeRunning = !scene.victoryCards.isEmpty
            } else if cascadeRunning {
                cascade.advance(dt: dt, canvas: scene.canvasSize)
                if cascade.isFinished {
                    cascade.reset()
                    cascadeRunning = false
                }
            }
        } else if cascadeRunning || !cascade.cards.isEmpty {
            cascade.reset()
            cascadeRunning = false
        }
        wonLast = scene.won && !reduce
    }

    private func compose(scene: MetalTableScene) -> [CardInstance] {
        var stationary: [CardInstance] = []
        var moving: [CardInstance] = []
        for card in scene.cards {
            guard card.cardID != CardInstance.noCardID, let v = visuals[card.cardID] else {
                if (card.flags & CardInstance.flagMoving) != 0 { moving.append(card) } else { stationary.append(card) }
                continue
            }
            var out = card
            out.center = SIMD2(v.x.value, v.y.value)
            out.elevation = max(card.elevation, min(1, v.elevation.value))
            out.rotationZ = v.roll.value
            out.tiltX = v.tiltX.value
            out.tiltY = v.tiltY.value
            out.flipAngle = v.flip
            let travel = hypot(v.x.value - card.center.x, v.y.value - card.center.y)
            let inMotion = v.held || v.flipping || travel > 0.05
                || (card.flags & CardInstance.flagMoving) != 0
            if v.flipping {
                // Mid-flip the covered-suit overlay would show on the wrong side.
                out.overlaySlice = CardInstance.noOverlay
            }
            if inMotion {
                out.flags |= CardInstance.flagMoving
                moving.append(out)
            } else {
                stationary.append(out)
            }
        }
        return stationary + moving + cascade.instances()
    }
}
// MARK: - Victory cascade

/// Classic solitaire bouncing cards: cards launch from the foundations with an upward and sideways
/// velocity, fall under gravity, bounce off the floor with restitution, and leave a trail of
/// stamped copies. Runs a finite time, then reports finished so the display link can pause.
struct VictoryCascade: Sendable {
    struct Card: Sendable {
        var position: SIMD2<Float>
        var velocity: SIMD2<Float>
        var template: CardInstance
        var trail: [SIMD2<Float>] = []
        var alive = true
    }

    private(set) var cards: [Card] = []
    private var pending: [(time: Float, card: CardInstance)] = []
    private var elapsed: Float = 0
    private var rng: UInt64 = 0x9E37_79B9_7F4A_7C15
    private(set) var bounces = 0
    static let duration: Float = 10
    static let trailSpacing: Float = 6
    static let maxTrail = 400

    var isFinished: Bool {
        elapsed >= Self.duration && pending.isEmpty && cards.allSatisfy { !$0.alive }
    }

    mutating func reset() {
        cards = []
        pending = []
        elapsed = 0
        bounces = 0
    }

    private mutating func random() -> Float {
        rng ^= rng << 13
        rng ^= rng >> 7
        rng ^= rng << 17
        return Float(rng % 10_000) / 10_000
    }

    /// `cards` are foundation cards to launch, in launch order.
    mutating func start(cards launchers: [CardInstance], canvas: SIMD2<Float>, seed: UInt64) {
        reset()
        rng = (seed &* 0x2545_F491_4F6C_DD1D) | 1
        guard !launchers.isEmpty else { return }
        for (i, card) in launchers.enumerated() {
            pending.append((Float(i) * 0.14, card))
        }
        _ = canvas
    }

    mutating func advance(dt: Float, canvas: SIMD2<Float>) {
        guard dt > 0 else { return }
        // Fixed substeps keep the bounce identical at 60 and 120 Hz.
        let h: Float = 1.0 / 240.0
        var remaining = dt
        while remaining > 1e-6 {
            let step = min(h, remaining)
            substep(step, canvas: canvas)
            remaining -= step
        }
    }

    private mutating func substep(_ dt: Float, canvas: SIMD2<Float>) {
        elapsed += dt
        while let next = pending.first, next.time <= elapsed {
            pending.removeFirst()
            var template = next.card
            template.flags = CardInstance.flagMoving
            template.cardID = CardInstance.noCardID
            template.elevation = 0.5
            template.rotationZ = 0
            template.overlaySlice = CardInstance.noOverlay
            template.flipAngle = 0
            template.tiltX = 0
            template.tiltY = 0
            template.stackIndex = -1
            template.sliceIndex = template.faceSlice
            let dir: Float = random() < 0.5 ? -1 : 1
            let vx = dir * (180 + random() * 280)
            let vy = -(380 + random() * 360)
            cards.append(Card(position: template.center, velocity: SIMD2(vx, vy), template: template))
        }
        let floor = canvas.y
        for i in cards.indices where cards[i].alive {
            cards[i].velocity.y += CardMotionTuning.cascadeGravity * dt
            cards[i].position += cards[i].velocity * dt
            let halfH = cards[i].template.size.y / 2
            if cards[i].position.y + halfH >= floor && cards[i].velocity.y > 0 {
                cards[i].position.y = floor - halfH
                cards[i].velocity.y = -cards[i].velocity.y * CardMotionTuning.cascadeRestitution
                bounces += 1
            }
            if let last = cards[i].trail.last {
                if simd_distance(last, cards[i].position) >= Self.trailSpacing {
                    cards[i].trail.append(cards[i].position)
                    if cards[i].trail.count > Self.maxTrail { cards[i].trail.removeFirst() }
                }
            } else {
                cards[i].trail.append(cards[i].position)
            }
            let halfW = cards[i].template.size.x / 2
            if cards[i].position.x + halfW < 0 || cards[i].position.x - halfW > canvas.x {
                cards[i].alive = false
            }
        }
        cards.removeAll { !$0.alive }
        if elapsed >= Self.duration {
            // Let the last cards leave; if one gets stuck bouncing in place, end anyway.
            pending.removeAll()
            if elapsed >= Self.duration + 4 {
                cards.removeAll()
            }
        }
    }

    /// Trail stamps first, then the flying card on top of its own trail.
    func instances() -> [CardInstance] {
        var out: [CardInstance] = []
        for card in cards {
            for p in card.trail.dropLast() {
                var inst = card.template
                inst.center = p
                inst.elevation = 0
                out.append(inst)
            }
        }
        for card in cards {
            var inst = card.template
            inst.center = card.position
            out.append(inst)
        }
        return out
    }
}
