import SwiftUI

// MARK: - OrbState

enum OrbState: CaseIterable {
    case idle, listening, thinking, responding

    var glowColor: Color {
        switch self {
        case .idle:       return Color.orbIdle
        case .listening:  return Color.orbListening
        case .thinking:   return Color.orbThinking
        case .responding: return Color.orbResponding
        }
    }

    var coreColor: Color {
        switch self {
        case .idle:       return Color.orbOrange
        case .listening:  return Color.orbListening
        case .thinking:   return Color.orbThinking
        case .responding: return Color.orbResponding
        }
    }

    var pulseSpeed: Double {
        switch self {
        case .idle:       return 3.0
        case .listening:  return 1.0
        case .thinking:   return 1.5
        case .responding: return 0.8
        }
    }

    var statusLabel: String {
        switch self {
        case .idle:       return "ready"
        case .listening:  return "listening..."
        case .thinking:   return "thinking..."
        case .responding: return "responding"
        }
    }
}

// MARK: - GradientOrb

/// Gradient sphere used in the "Talk with CoS" home card and listening screen.
struct GradientOrb: View {
    var size: CGFloat = 60

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color.orbOrange, Color.orbPink, Color.orbPurple],
                    center: .center,
                    startRadius: 0,
                    endRadius: size * 0.5
                )
            )
            .frame(width: size, height: size)
            .shadow(color: Color.orbOrange.opacity(0.4), radius: 12)
    }
}

// MARK: - OrbView

struct OrbView: View {
    @Binding var orbState: OrbState

    @State private var breathScale: CGFloat = 1.0
    @State private var isAnimating = false

    var body: some View {
        ZStack {
            // Layer 1 — pulsing ring (canvas, expands and fades)
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let phase = t.truncatingRemainder(dividingBy: orbState.pulseSpeed) / orbState.pulseSpeed
                    let scale = 1.0 + (0.55 * phase)
                    let opacity = max(0, 0.18 * (1.0 - phase))

                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let baseRadius: CGFloat = 52
                    let radius = baseRadius * scale

                    var path = Path()
                    path.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .zero,
                        endAngle: .degrees(360),
                        clockwise: false
                    )
                    context.opacity = opacity
                    context.stroke(path, with: .color(orbState.glowColor), lineWidth: 1.5)
                }
            }
            .frame(width: 240, height: 240)

            // Layer 2 — breathing glow blur circle
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.orbOrange, Color.orbPink, Color.orbPurple],
                        center: .center,
                        startRadius: 0,
                        endRadius: 40
                    )
                )
                .frame(width: 80, height: 80)
                .blur(radius: 20)
                .scaleEffect(breathScale)

            // Layer 3 — solid orb core with gradient
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.orbOrange.opacity(0.95), Color.orbPink.opacity(0.85), Color.orbPurple],
                        center: UnitPoint(x: 0.35, y: 0.35),
                        startRadius: 0,
                        endRadius: 54
                    )
                )
                .frame(width: 80, height: 80)
                .scaleEffect(breathScale * (orbState == .thinking ? 0.92 : 1.0))
                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: orbState)
        }
        .frame(width: 120, height: 120)
        .onAppear {
            startBreathing()
        }
        .onChange(of: orbState) { _, _ in
            restartBreathing()
        }
    }

    private func startBreathing() {
        breathScale = 1.0
        isAnimating = true
        withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
            breathScale = 1.2
        }
    }

    private func restartBreathing() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            breathScale = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                breathScale = 1.2
            }
        }
    }
}

// MARK: - WaveformView

/// Two crossing sinusoidal particle waves — amber and blue dots.
/// Used in the listening/active state.
struct WaveformView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let phase1 = t * 2.0
                let phase2 = t * 2.0 + .pi

                let dotSize: CGFloat = 2.5
                let dotCount = 200
                let amplitude: CGFloat = 20.0
                let centerY = size.height / 2.0
                let frequency: CGFloat = 2.5 * .pi / size.width

                for i in 0..<dotCount {
                    let fraction = CGFloat(i) / CGFloat(dotCount - 1)
                    let x = fraction * size.width

                    // Secondary amplitude variation for organic feel
                    let secondary = 4.0 * sin(fraction * .pi * 3.0 + CGFloat(t) * 0.7)

                    // Wave 1 — amber
                    let y1 = centerY + (amplitude + secondary) * sin(frequency * x + CGFloat(phase1))
                    let rect1 = CGRect(
                        x: x - dotSize / 2,
                        y: y1 - dotSize / 2,
                        width: dotSize,
                        height: dotSize
                    )
                    context.fill(Path(ellipseIn: rect1), with: .color(Color.accentAmber.opacity(0.75)))

                    // Wave 2 — blue
                    let y2 = centerY + (amplitude + secondary) * sin(frequency * x + CGFloat(phase2))
                    let rect2 = CGRect(
                        x: x - dotSize / 2,
                        y: y2 - dotSize / 2,
                        width: dotSize,
                        height: dotSize
                    )
                    context.fill(Path(ellipseIn: rect2), with: .color(Color.orbListening.opacity(0.75)))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 80)
    }
}

// MARK: - ParticleView

private struct Particle: Identifiable {
    let id: Int
    let x: CGFloat       // 0–1 normalized horizontal position
    let size: CGFloat    // 2–4pt
    let opacity: Double  // warm amber or white, very faint
    let duration: Double // 4–6s cycle
    let phase: Double    // 0–1 starting phase offset
    let isAmber: Bool    // alternates amber / white
}

struct ParticleView: View {
    @State private var particles: [Particle] = []

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(particles) { p in
                    ParticleItem(particle: p, screenHeight: geo.size.height)
                }
            }
            .onAppear {
                particles = (0..<18).map { i in
                    let seed = Double(i)
                    return Particle(
                        id: i,
                        x: CGFloat((seed * 0.618033988749 + 0.1).truncatingRemainder(dividingBy: 1.0)),
                        size: CGFloat(2.0 + (seed * 0.37).truncatingRemainder(dividingBy: 2.0)),
                        opacity: 0.02 + (seed * 0.003).truncatingRemainder(dividingBy: 0.02),
                        duration: 4.0 + (seed * 0.23).truncatingRemainder(dividingBy: 2.0),
                        phase: (seed * 0.157).truncatingRemainder(dividingBy: 1.0),
                        isAmber: i % 2 == 0
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ParticleItem: View {
    let particle: Particle
    let screenHeight: CGFloat

    @State private var offsetY: CGFloat = 0
    @State private var opacity: Double = 0

    var body: some View {
        Circle()
            .fill(particle.isAmber ? Color.accentAmber.opacity(0.03) : Color.white.opacity(0.02))
            .frame(width: particle.size, height: particle.size)
            .opacity(opacity)
            .offset(y: offsetY)
            .onAppear {
                let startY = screenHeight * (1.0 - particle.phase)
                offsetY = startY

                withAnimation(
                    .linear(duration: particle.duration)
                    .repeatForever(autoreverses: false)
                    .delay(particle.duration * particle.phase)
                ) {
                    offsetY = -screenHeight * 0.2
                }

                withAnimation(
                    .easeInOut(duration: particle.duration * 0.3)
                    .repeatForever(autoreverses: true)
                    .delay(particle.duration * particle.phase)
                ) {
                    opacity = particle.opacity
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, UIScreen.main.bounds.width * particle.x)
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.appBackground.ignoresSafeArea()
        ParticleView()
        VStack(spacing: 32) {
            GradientOrb(size: 60)
            OrbView(orbState: .constant(.idle))
            WaveformView()
                .padding(.horizontal, 20)
        }
    }
}
