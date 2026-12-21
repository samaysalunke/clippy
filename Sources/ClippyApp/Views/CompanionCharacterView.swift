import ClippyCore
import SwiftUI

/// Authored geometric paperclip loop for the "Clip" avatar.
struct PaperclipGlyphShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()

        path.move(to: CGPoint(x: w * 0.24, y: h * 0.34))
        path.addLine(to: CGPoint(x: w * 0.24, y: h * 0.72))
        path.addCurve(
            to: CGPoint(x: w * 0.78, y: h * 0.72),
            control1: CGPoint(x: w * 0.24, y: h * 0.96),
            control2: CGPoint(x: w * 0.78, y: h * 0.96)
        )
        path.addLine(to: CGPoint(x: w * 0.78, y: h * 0.24))
        path.addCurve(
            to: CGPoint(x: w * 0.39, y: h * 0.24),
            control1: CGPoint(x: w * 0.78, y: h * 0.04),
            control2: CGPoint(x: w * 0.39, y: h * 0.04)
        )
        path.addLine(to: CGPoint(x: w * 0.39, y: h * 0.65))
        path.addCurve(
            to: CGPoint(x: w * 0.63, y: h * 0.65),
            control1: CGPoint(x: w * 0.39, y: h * 0.78),
            control2: CGPoint(x: w * 0.63, y: h * 0.78)
        )
        path.addLine(to: CGPoint(x: w * 0.63, y: h * 0.38))

        return path
    }
}

/// Authored geometric cat head with pointed ears for the "Cat" avatar.
struct CatHeadShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Start left cheek, rise to left ear tip, dip across forehead to right ear tip, curve round chin
        p.move(to: CGPoint(x: w * 0.14, y: h * 0.50))
        p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.14))
        p.addQuadCurve(to: CGPoint(x: w * 0.24, y: h * 0.12), control: CGPoint(x: w * 0.17, y: h * 0.09))
        p.addLine(to: CGPoint(x: w * 0.38, y: h * 0.27))
        p.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.27), control: CGPoint(x: w * 0.50, y: h * 0.24))
        p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.12))
        p.addQuadCurve(to: CGPoint(x: w * 0.84, y: h * 0.14), control: CGPoint(x: w * 0.83, y: h * 0.09))
        p.addLine(to: CGPoint(x: w * 0.86, y: h * 0.50))
        p.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.88),
            control1: CGPoint(x: w * 0.88, y: h * 0.76),
            control2: CGPoint(x: w * 0.72, y: h * 0.88)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.14, y: h * 0.50),
            control1: CGPoint(x: w * 0.28, y: h * 0.88),
            control2: CGPoint(x: w * 0.12, y: h * 0.76)
        )
        p.closeSubpath()
        return p
    }
}

/// Authored friendly floating ghost silhouette for the "Ghost" avatar.
struct GhostBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        p.move(to: CGPoint(x: w * 0.16, y: h * 0.82))
        p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.44))
        p.addCurve(
            to: CGPoint(x: w * 0.84, y: h * 0.44),
            control1: CGPoint(x: w * 0.16, y: h * 0.06),
            control2: CGPoint(x: w * 0.84, y: h * 0.06)
        )
        p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.82))
        // Three gentle wavy scallops along bottom edge
        p.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.82), control: CGPoint(x: w * 0.755, y: h * 0.92))
        p.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.82), control: CGPoint(x: w * 0.585, y: h * 0.72))
        p.addQuadCurve(to: CGPoint(x: w * 0.33, y: h * 0.82), control: CGPoint(x: w * 0.415, y: h * 0.92))
        p.addQuadCurve(to: CGPoint(x: w * 0.16, y: h * 0.82), control: CGPoint(x: w * 0.245, y: h * 0.72))
        p.closeSubpath()
        return p
    }
}

/// Reusable modular companion avatar rendered in the floating badge, overlay header, and settings picker.
struct CompanionCharacterView: View {
    let style: CompanionStyle
    var theme: ClippyTheme = .cobalt
    var size: CGFloat = 34
    var isBlinking: Bool = false
    var isLookingUp: Bool = false
    var isHappy: Bool = false
    var isFocused: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var themeGradient: LinearGradient {
        LinearGradient(
            colors: [theme.gradientTop, theme.gradientBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        switch style {
        case .paperclip:
            paperclipCharacter
        case .buddy:
            buddyCharacter
        case .robot:
            robotCharacter
        case .cat:
            catCharacter
        case .ghost:
            ghostCharacter
        case .minimal:
            minimalCharacter
        }
    }

    private var paperclipCharacter: some View {
        ZStack {
            PaperclipGlyphShape()
                .stroke(
                    theme == .graphite
                        ? (colorScheme == .dark ? Color(white: 0.88) : Color(white: 0.24))
                        : theme.accent,
                    style: StrokeStyle(
                        lineWidth: max(1.8, size * 0.082),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )

            HStack(spacing: size * 0.11) {
                outlinedEye
                outlinedEye
            }
            .offset(
                x: size * 0.03,
                y: -size * 0.10 + (isLookingUp ? -size * 0.045 : 0)
            )
        }
        .frame(width: size, height: size)
    }

    private var buddyCharacter: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(themeGradient)
                .frame(width: size * 0.84, height: size * 0.84)

            HStack(spacing: size * 0.15) {
                whiteEye
                whiteEye
            }
            .offset(y: isLookingUp ? -size * 0.06 : -size * 0.02)
        }
        .frame(width: size, height: size)
    }

    private var robotCharacter: some View {
        ZStack {
            // Antenna stem & glowing tip
            VStack(spacing: 0) {
                Circle()
                    .fill(theme.gradientTop)
                    .frame(width: max(3.5, size * 0.15), height: max(3.5, size * 0.15))
                Rectangle()
                    .fill(theme.accent.opacity(0.85))
                    .frame(width: max(1.5, size * 0.07), height: size * 0.11)
                Spacer(minLength: 0)
            }
            .frame(height: size * 0.94)

            // Robot head
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(themeGradient)
                .frame(width: size * 0.82, height: size * 0.64)
                .offset(y: size * 0.10)

            // Dark visor
            RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                .fill(Color.black.opacity(0.36))
                .frame(width: size * 0.62, height: size * 0.30)
                .offset(y: size * 0.08 + (isLookingUp ? -size * 0.03 : 0))

            // Glowing LED eyes
            HStack(spacing: size * 0.15) {
                ledEye
                ledEye
            }
            .offset(y: size * 0.08 + (isLookingUp ? -size * 0.03 : 0))
        }
        .frame(width: size, height: size)
    }

    private var catCharacter: some View {
        ZStack {
            CatHeadShape()
                .fill(themeGradient)
                .frame(width: size * 0.92, height: size * 0.92)

            VStack(spacing: size * 0.05) {
                HStack(spacing: size * 0.17) {
                    whiteEye
                    whiteEye
                }
                // Tiny cute nose
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: max(2.2, size * 0.09), height: max(2.2, size * 0.09))
            }
            .offset(y: size * 0.08 + (isLookingUp ? -size * 0.04 : 0))
        }
        .frame(width: size, height: size)
    }

    private var ghostCharacter: some View {
        ZStack {
            GhostBodyShape()
                .fill(themeGradient)
                .frame(width: size * 0.90, height: size * 0.92)

            HStack(spacing: size * 0.14) {
                whiteEye
                whiteEye
            }
            .offset(y: -size * 0.04 + (isLookingUp ? -size * 0.05 : 0))
        }
        .frame(width: size, height: size)
    }

    private var minimalCharacter: some View {
        Image(systemName: "paperclip")
            .font(.system(size: size * 0.56, weight: .semibold))
            .foregroundStyle(theme == .graphite ? .primary : theme.accent)
            .frame(width: size, height: size)
    }

    private var outlinedEye: some View {
        let eyeW = size * (isFocused ? 0.145 : 0.13)
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.085 : (isFocused ? size * 0.11 : size * 0.16))
        return ZStack {
            Capsule()
                .fill(colorScheme == .dark ? Color(white: 0.12) : .white)
                .frame(width: eyeW + 2.4, height: max(eyeH + 2.4, 4))
            Capsule()
                .fill(isHappy ? theme.accent : (colorScheme == .dark ? .white : Color(white: 0.10)))
                .frame(width: eyeW, height: eyeH)
        }
        .animation(.easeOut(duration: 0.12), value: isBlinking)
        .animation(.easeOut(duration: 0.16), value: isHappy)
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }

    private var whiteEye: some View {
        let eyeW = size * (isFocused ? 0.14 : 0.12)
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.075 : (isFocused ? size * 0.105 : size * 0.155))
        return Capsule()
            .fill(.white)
            .frame(width: eyeW, height: eyeH)
            .animation(.easeOut(duration: 0.12), value: isBlinking)
            .animation(.easeOut(duration: 0.16), value: isHappy)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }

    private var ledEye: some View {
        let eyeW = size * (isFocused ? 0.145 : 0.125)
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.07 : (isFocused ? size * 0.095 : size * 0.125))
        return RoundedRectangle(cornerRadius: eyeW * 0.4, style: .continuous)
            .fill(Color.white)
            .frame(width: eyeW, height: eyeH)
            .animation(.easeOut(duration: 0.12), value: isBlinking)
            .animation(.easeOut(duration: 0.16), value: isHappy)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

/// Draggable floating badge hosted inside `CompanionPanel`.
struct CompanionBadgeView: View {
    let coordinator: WindowCoordinator

    @ViewState private var isHovered = false
    @ViewState private var isBlinking = false
    @ViewState private var bounceActive = false
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { coordinator.preferences.theme }

    var body: some View {
        ZStack {
            // Brief subtle reaction pill above badge when tasks are added or completed
            if let reactionText = reactionLabel {
                Text(reactionText)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(reactionTint)
                    )
                    .offset(y: -40)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Main 62x62 floating pill + live circular Focus Timer progress ring
            ZStack(alignment: .topTrailing) {
                ZStack {
                    VisualEffectBackground(
                        material: .hudWindow,
                        blendingMode: .behindWindow,
                        state: .active,
                        cornerRadius: 31
                    )
                    .frame(width: 62, height: 62)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(
                                coordinator.isOverlayVisible
                                    ? theme.accent.opacity(0.75)
                                    : (colorScheme == .dark ? theme.accent.opacity(0.30) : theme.accent.opacity(0.24)),
                                lineWidth: coordinator.isOverlayVisible ? 1.8 : 1.2
                            )
                    )

                    // Live Focus Timer progress ring around the avatar
                    if let timer = coordinator.focusTimer.snapshot, timer.isActive {
                        Circle()
                            .stroke(theme.accent.opacity(0.18), lineWidth: 3.5)
                            .frame(width: 66, height: 66)

                        Circle()
                            .trim(from: 0, to: timer.remainingFraction)
                            .stroke(
                                theme.accent,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 66, height: 66)
                            .opacity(timer.isPaused ? 0.55 : 1.0)
                            .animation(.linear(duration: 0.45), value: timer.remainingFraction)
                    }

                    CompanionCharacterView(
                        style: coordinator.preferences.companionStyle,
                        theme: theme,
                        size: 38,
                        isBlinking: isBlinking,
                        isLookingUp: isHovered || coordinator.isOverlayVisible,
                        isHappy: coordinator.reaction != .none,
                        isFocused: coordinator.focusTimer.isRunning
                    )
                    .offset(y: bounceActive ? -4 : 0)
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.22),
                    radius: isHovered ? 11 : 8,
                    x: 0,
                    y: isHovered ? 5 : 3
                )
                .scaleEffect(bounceActive ? 1.08 : (isHovered ? 1.05 : 1.0))

                // Tabular open-task count badge
                if coordinator.store.openCount > 0 {
                    Text(coordinator.store.openCount > 99 ? "99+" : "\(coordinator.store.openCount)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5.5)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(
                            Capsule()
                                .fill(theme.accent)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(colorScheme == .dark ? Color.black.opacity(0.45) : .white, lineWidth: 1.5)
                        )
                        .offset(x: 3, y: -3)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.16), value: coordinator.store.openCount)
                }
            }

            // Live Focus Timer countdown pill below badge
            if let timer = coordinator.focusTimer.snapshot, timer.isActive {
                Text(timer.isPaused ? "⏸ \(timer.formattedRemaining)" : timer.formattedRemaining)
                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(timer.isPaused ? Color.secondary.opacity(0.85) : theme.accent)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(colorScheme == .dark ? Color.black.opacity(0.45) : .white.opacity(0.9), lineWidth: 1.2)
                    )
                    .offset(y: 35)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .frame(width: 96, height: 102)
        .contentShape(Circle().inset(by: 12))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .onChange(of: coordinator.reactionToken) { _, _ in
            guard coordinator.reaction != .none else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) {
                bounceActive = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                withAnimation(.easeOut(duration: 0.18)) {
                    bounceActive = false
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4.4))
                guard !Task.isCancelled else { break }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(130))
                isBlinking = false
            }
        }
        .animation(.easeOut(duration: 0.18), value: coordinator.reaction)
        .accessibilityLabel("Clippy floating companion, \(coordinator.store.openCount) open tasks")
    }

    private var reactionLabel: String? {
        switch coordinator.reaction {
        case .none: return nil
        case .added(let count): return "+\(count)"
        case .completed: return "Done"
        case .allDone: return "All done"
        case .timerStarted(let dur): return dur
        case .reminderSet: return "Set"
        case .timerDone: return "Time's up"
        }
    }

    private var reactionTint: Color {
        switch coordinator.reaction {
        case .none, .added, .timerStarted, .reminderSet: return theme.accent
        case .completed, .allDone, .timerDone: return Color.green
        }
    }
}
