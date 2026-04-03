import SwiftUI
import PretextSwift

// MARK: - Configuration

private let crackerFont = PretextSwift.Font(family: "Georgia-Bold", size: 18)
private let crackerMeasurer = CoreTextMeasurer()
private let crackerSwiftUIFont = SwiftUI.Font.custom("Georgia-Bold", size: 18)

private let gravity: Double = 120.0
private let launchSpeed: Double = 600.0
private let wordLifespan: Double = 3.0

private let phrases: [String] = [
    "Cached widths make this instant",
    "Every glyph measured once",
    "No geometry reader needed",
    "Deterministic layout engine",
    "Pretext splits prepare from layout",
    "Math not measurement",
    "Two phases one truth",
    "Microsecond reflow at any width",
    "Measure once render everywhere",
    "The glyphs know their place",
]

// MARK: - Star

private struct Star {
    var x: Double
    var y: Double
    var radius: Double
    var phase: Double
    var speed: Double
    var brightness: Double
}

// MARK: - Trail Point

private struct TrailPoint {
    var x: Double
    var y: Double
    var age: Double
}

// MARK: - Word Particle

private struct WordParticle {
    let text: String
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var rotation: Double
    var rotationSpeed: Double
    var age: Double
    var hue: Double
}

// MARK: - Cracker

private struct Cracker {
    var x: Double
    var y: Double
    let targetX: Double
    let targetY: Double
    var vx: Double
    var vy: Double
    var trail: [TrailPoint]
    var exploded: Bool
    var words: [WordParticle]
    var sparkHue: Double
    var age: Double
}

// MARK: - State

@MainActor
private final class FirecrackerState: ObservableObject {
    var crackers: [Cracker] = []
    var stars: [Star] = []
    var time: Double = 0
    var lastTimestamp: Date?
    var canvasSize: CGSize = .zero

    @Published var totalExplosions: Int = 0
    @Published var activeParticles: Int = 0

    private var phraseIndex = 0

    func ensureStars(size: CGSize) {
        canvasSize = size
        guard stars.isEmpty else { return }
        stars = (0..<140).map { _ in
            Star(
                x: Double.random(in: 0...size.width),
                y: Double.random(in: 0...size.height),
                radius: Double.random(in: 0.4...1.8),
                phase: Double.random(in: 0...(.pi * 2)),
                speed: Double.random(in: 0.5...2.5),
                brightness: Double.random(in: 0.3...1.0)
            )
        }
    }

    func launch(to target: CGPoint) {
        let startX = canvasSize.width * 0.5 + Double.random(in: -40...40)
        let startY = canvasSize.height + 10

        let dx = target.x - startX
        let dy = target.y - startY
        let dist = max(1, sqrt(dx * dx + dy * dy))
        let speed = launchSpeed + Double.random(in: -50...100)

        crackers.append(Cracker(
            x: startX, y: startY,
            targetX: target.x, targetY: target.y,
            vx: (dx / dist) * speed,
            vy: (dy / dist) * speed,
            trail: [TrailPoint(x: startX, y: startY, age: 0)],
            exploded: false,
            words: [],
            sparkHue: Double.random(in: 0...1),
            age: 0
        ))
    }

    func tick(size: CGSize) {
        let now = Date()
        let dt: Double
        if let last = lastTimestamp {
            dt = min(0.05, now.timeIntervalSince(last))
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now
        time += dt

        ensureStars(size: size)

        var live: [Cracker] = []
        var particles = 0

        for var c in crackers {
            c.age += dt

            if !c.exploded {
                c.x += c.vx * dt
                c.y += c.vy * dt

                // Add trail point
                c.trail.append(TrailPoint(x: c.x, y: c.y, age: 0))
                for i in c.trail.indices { c.trail[i].age += dt }
                c.trail.removeAll { $0.age > 0.3 }

                // Check if reached target
                let dx = c.x - c.targetX
                let dy = c.y - c.targetY
                let distSq = dx * dx + dy * dy
                let pastTarget = c.vy < 0 && c.y <= c.targetY

                if distSq < 400 || pastTarget || c.age > 3.0 {
                    explode(&c)
                }

                live.append(c)
            } else {
                var anyAlive = false
                for i in c.words.indices {
                    c.words[i].age += dt
                    c.words[i].vy += gravity * dt
                    c.words[i].x += c.words[i].vx * dt
                    c.words[i].y += c.words[i].vy * dt
                    c.words[i].rotation += c.words[i].rotationSpeed * dt
                    if c.words[i].age < wordLifespan { anyAlive = true }
                }
                particles += c.words.count
                if anyAlive { live.append(c) }
            }
        }

        crackers = live
        activeParticles = particles
    }

    private func explode(_ cracker: inout Cracker) {
        cracker.exploded = true
        cracker.trail.removeAll()
        totalExplosions += 1

        let phrase = phrases[phraseIndex % phrases.count]
        phraseIndex += 1

        let prep = prepareWithSegments(phrase, font: crackerFont, measurer: crackerMeasurer)

        // Use cached segments directly — no layoutWithLines or re-measurement needed
        var words: [WordParticle] = []
        for seg in prep.segments {
            let trimmed = seg.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let angle = Double.random(in: 0...(.pi * 2))
            let speed = Double.random(in: 80...280)
            words.append(WordParticle(
                text: trimmed,
                x: cracker.x,
                y: cracker.y,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed - Double.random(in: 40...120),
                rotation: 0,
                rotationSpeed: Double.random(in: -3...3),
                age: 0,
                hue: cracker.sparkHue + Double.random(in: -0.1...0.1)
            ))
        }
        cracker.words = words
    }
}

// MARK: - View

struct FirecrackerDemo: View {

    @StateObject private var state = FirecrackerState()

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                Canvas { ctx, size in
                    state.tick(size: size)
                    drawSky(ctx: &ctx, size: size)
                    drawStars(ctx: &ctx, size: size)
                    drawCrackers(ctx: &ctx)
                }
                .ignoresSafeArea()
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        state.launch(to: value.location)
                    }
            )

            VStack(spacing: 0) {
                header
                Spacer()
                stats
            }
            .padding(20)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        #if os(iOS)
        .preferredColorScheme(.dark)
        #endif
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DEMO")
                .font(.system(size: 11, design: .monospaced).weight(.bold))
                .tracking(2)
                .foregroundColor(Color(red: 1.0, green: 0.6, blue: 0.2))

            Text("Word Firecrackers")
                .font(.custom("Georgia-Bold", size: 26))
                .foregroundColor(Color(red: 1.0, green: 0.95, blue: 0.85))

            Text("Tap anywhere to launch. Each explosion shatters a phrase into word particles \u{2014} every width cached by PretextSwift.")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Color(red: 0.6, green: 0.5, blue: 0.4))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Stats

    private var stats: some View {
        HStack(spacing: 10) {
            crackerStat("EXPLOSIONS", "\(state.totalExplosions)")
            crackerStat("PARTICLES", "\(state.activeParticles)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func crackerStat(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, design: .monospaced).weight(.semibold))
                .foregroundColor(Color(red: 0.5, green: 0.4, blue: 0.3))
            Text(value)
                .font(.system(size: 11, design: .monospaced).weight(.bold))
                .foregroundColor(Color(red: 1.0, green: 0.7, blue: 0.3))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.orange.opacity(0.15), lineWidth: 1))
        )
    }

    // MARK: Drawing

    private func drawSky(ctx: inout GraphicsContext, size: CGSize) {
        // Deep sky gradient
        let skyGradient = Gradient(stops: [
            .init(color: Color(red: 0.02, green: 0.02, blue: 0.08), location: 0),
            .init(color: Color(red: 0.05, green: 0.03, blue: 0.12), location: 0.4),
            .init(color: Color(red: 0.08, green: 0.04, blue: 0.10), location: 0.7),
            .init(color: Color(red: 0.04, green: 0.02, blue: 0.06), location: 1.0),
        ])
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(skyGradient,
                                  startPoint: CGPoint(x: size.width * 0.5, y: 0),
                                  endPoint: CGPoint(x: size.width * 0.5, y: size.height))
        )
    }

    private func drawStars(ctx: inout GraphicsContext, size: CGSize) {
        for star in state.stars {
            let twinkle = (sin(state.time * star.speed + star.phase) + 1) * 0.5
            let alpha = star.brightness * (0.3 + twinkle * 0.7)
            let r = star.radius * (0.7 + twinkle * 0.3)
            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: star.x - r, y: star.y - r,
                    width: r * 2, height: r * 2
                )),
                with: .color(Color.white.opacity(alpha))
            )
        }
    }

    private func drawCrackers(ctx: inout GraphicsContext) {
        for cracker in state.crackers {
            if !cracker.exploded {
                drawLaunchTrail(ctx: &ctx, cracker: cracker)
                drawLaunchHead(ctx: &ctx, cracker: cracker)
            } else {
                drawExplosionFlash(ctx: &ctx, cracker: cracker)
                drawWordParticles(ctx: &ctx, cracker: cracker)
            }
        }
    }

    private func drawLaunchTrail(ctx: inout GraphicsContext, cracker: Cracker) {
        for (i, point) in cracker.trail.enumerated() {
            let frac = 1.0 - (point.age / 0.3)
            guard frac > 0 else { continue }
            let r = 2.0 * frac
            let alpha = frac * 0.8

            // Warm golden trail
            let trailColor = Color(
                red: 1.0,
                green: 0.7 + 0.3 * frac,
                blue: 0.2 * frac
            ).opacity(alpha)

            ctx.fill(
                Path(ellipseIn: CGRect(
                    x: point.x - r, y: point.y - r,
                    width: r * 2, height: r * 2
                )),
                with: .color(trailColor)
            )

            // Spark scatter around trail
            if i % 2 == 0 && frac > 0.3 {
                let sparkX = point.x + Double.random(in: -6...6)
                let sparkY = point.y + Double.random(in: -6...6)
                let sparkR = 0.8 * frac
                ctx.fill(
                    Path(ellipseIn: CGRect(
                        x: sparkX - sparkR, y: sparkY - sparkR,
                        width: sparkR * 2, height: sparkR * 2
                    )),
                    with: .color(Color.orange.opacity(alpha * 0.5))
                )
            }
        }
    }

    private func drawLaunchHead(ctx: inout GraphicsContext, cracker: Cracker) {
        // Glow
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: 8))
            glow.fill(
                Path(ellipseIn: CGRect(
                    x: cracker.x - 6, y: cracker.y - 6,
                    width: 12, height: 12
                )),
                with: .color(Color(red: 1.0, green: 0.8, blue: 0.3).opacity(0.7))
            )
        }

        // Bright core
        ctx.fill(
            Path(ellipseIn: CGRect(
                x: cracker.x - 2.5, y: cracker.y - 2.5,
                width: 5, height: 5
            )),
            with: .color(Color.white)
        )
    }

    private func drawExplosionFlash(ctx: inout GraphicsContext, cracker: Cracker) {
        guard let firstWord = cracker.words.first else { return }
        let flashAge = firstWord.age
        guard flashAge < 0.3 else { return }
        let flashAlpha = (1.0 - flashAge / 0.3) * 0.4
        let flashRadius = 30 + flashAge * 300

        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: 20))
            glow.fill(
                Path(ellipseIn: CGRect(
                    x: cracker.x - flashRadius / 2,
                    y: cracker.y - flashRadius / 2,
                    width: flashRadius,
                    height: flashRadius
                )),
                with: .color(Color(hue: cracker.sparkHue, saturation: 0.4, brightness: 1.0).opacity(flashAlpha))
            )
        }
    }

    private func drawWordParticles(ctx: inout GraphicsContext, cracker: Cracker) {
        for word in cracker.words {
            guard word.age < wordLifespan else { continue }
            let life = word.age / wordLifespan
            let alpha = max(0, 1.0 - life * life) // Quadratic fade
            let scale = 1.0 - life * 0.3

            let hue = fmod(word.hue + 1.0, 1.0)
            let saturation = 0.6 + (1.0 - life) * 0.3
            let brightness = 0.8 + (1.0 - life) * 0.2
            let color = Color(hue: hue, saturation: saturation, brightness: brightness)

            var wordCtx = ctx
            let pt = CGPoint(x: word.x, y: word.y)
            wordCtx.translateBy(x: pt.x, y: pt.y)
            wordCtx.rotate(by: .radians(word.rotation))
            wordCtx.scaleBy(x: scale, y: scale)

            // Glow behind text
            if alpha > 0.3 {
                var glowCtx = wordCtx
                glowCtx.addFilter(.blur(radius: 4))
                let glowResolved = glowCtx.resolve(
                    Text(word.text)
                        .font(crackerSwiftUIFont)
                        .foregroundColor(color.opacity(alpha * 0.4))
                )
                glowCtx.draw(glowResolved, at: .zero, anchor: .center)
            }

            let resolved = wordCtx.resolve(
                Text(word.text)
                    .font(crackerSwiftUIFont)
                    .foregroundColor(color.opacity(alpha))
            )
            wordCtx.draw(resolved, at: .zero, anchor: .center)
        }
    }
}
