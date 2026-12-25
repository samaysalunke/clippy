import AppKit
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
    var isSleepy: Bool = false
    var customImage: NSImage? = nil

    @Environment(\.colorScheme) private var colorScheme

    private var effectiveSleepy: Bool {
        isSleepy && !isLookingUp && !isHappy && !isFocused
    }

    private var themeGradient: LinearGradient {
        LinearGradient(
            colors: [theme.gradientTop, theme.gradientBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        if let customImage {
            Image(nsImage: customImage)
                .resizable()
                .scaledToFill()
                .frame(width: size * 0.96, height: size * 0.96)
                .clipShape(Circle())
                .frame(width: size, height: size)
        } else {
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
        let isDrooped = effectiveSleepy && !isBlinking
        let eyeW = size * (isFocused ? 0.145 : (isDrooped ? 0.14 : 0.13))
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.085 : (isFocused ? size * 0.11 : (isDrooped ? size * 0.082 : size * 0.16)))
        let topRadius = isDrooped ? 1.0 : eyeW * 0.5
        let outerTopRadius = isDrooped ? 1.4 : (eyeW + 2.4) * 0.5
        return ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: outerTopRadius,
                bottomLeadingRadius: (eyeW + 2.4) * 0.5,
                bottomTrailingRadius: (eyeW + 2.4) * 0.5,
                topTrailingRadius: outerTopRadius,
                style: .continuous
            )
            .fill(colorScheme == .dark ? Color(white: 0.12) : .white)
            .frame(width: eyeW + 2.4, height: max(eyeH + 2.4, 4))

            UnevenRoundedRectangle(
                topLeadingRadius: topRadius,
                bottomLeadingRadius: eyeW * 0.5,
                bottomTrailingRadius: eyeW * 0.5,
                topTrailingRadius: topRadius,
                style: .continuous
            )
            .fill(isHappy ? theme.accent : (colorScheme == .dark ? .white : Color(white: 0.10)))
            .frame(width: eyeW, height: eyeH)
        }
        .offset(y: isDrooped ? size * 0.025 : 0)
        .animation(.easeOut(duration: 0.12), value: isBlinking)
        .animation(.easeOut(duration: 0.16), value: isHappy)
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .animation(.easeOut(duration: 0.22), value: effectiveSleepy)
    }

    private var whiteEye: some View {
        let isDrooped = effectiveSleepy && !isBlinking
        let eyeW = size * (isFocused ? 0.14 : (isDrooped ? 0.135 : 0.12))
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.075 : (isFocused ? size * 0.105 : (isDrooped ? size * 0.078 : size * 0.155)))
        let topRadius = isDrooped ? 1.0 : eyeW * 0.5
        return UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: eyeW * 0.5,
            bottomTrailingRadius: eyeW * 0.5,
            topTrailingRadius: topRadius,
            style: .continuous
        )
        .fill(Color.white.opacity(isDrooped ? 0.88 : 1.0))
        .frame(width: eyeW, height: eyeH)
        .offset(y: isDrooped ? size * 0.026 : 0)
        .animation(.easeOut(duration: 0.12), value: isBlinking)
        .animation(.easeOut(duration: 0.16), value: isHappy)
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .animation(.easeOut(duration: 0.22), value: effectiveSleepy)
    }

    private var ledEye: some View {
        let isDrooped = effectiveSleepy && !isBlinking
        let eyeW = size * (isFocused ? 0.145 : (isDrooped ? 0.14 : 0.125))
        let eyeH = isBlinking
            ? max(1.5, size * 0.03)
            : (isHappy ? size * 0.07 : (isFocused ? size * 0.095 : (isDrooped ? size * 0.068 : size * 0.125)))
        let topRadius = isDrooped ? 0.8 : eyeW * 0.4
        return UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: eyeW * 0.4,
            bottomTrailingRadius: eyeW * 0.4,
            topTrailingRadius: topRadius,
            style: .continuous
        )
        .fill(Color.white.opacity(isDrooped ? 0.80 : 1.0))
        .frame(width: eyeW, height: eyeH)
        .offset(y: isDrooped ? size * 0.022 : 0)
        .animation(.easeOut(duration: 0.12), value: isBlinking)
        .animation(.easeOut(duration: 0.16), value: isHappy)
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .animation(.easeOut(duration: 0.22), value: effectiveSleepy)
    }
}

/// Draggable floating badge hosted inside `CompanionPanel`.
struct CompanionBadgeView: View {
    let coordinator: WindowCoordinator

    @ViewState private var isHovered = false
    @ViewState private var isBlinking = false
    @ViewState private var bounceActive = false
    @ViewState private var isLateNight = CompanionBadgeView.isLateNightHour()
    @ViewState private var sleepyDrift = false
    @ViewState private var sparkleBurstToken = 0
    @ViewState private var sparkleProgress: CGFloat = 0
    @ViewState private var sparkleVisible = false
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { coordinator.preferences.theme }

    private var size: CompanionSize { coordinator.preferences.companionSize }
    private var diameter: CGFloat { size.diameter }
    private var scale: CGFloat { diameter / CompanionSize.large.diameter }

    private var isCurrentlySleepy: Bool {
        isLateNight
            && !isHovered
            && !coordinator.isOverlayVisible
            && !coordinator.focusTimer.isRunning
            && coordinator.reaction == .none
    }

    private var showSleepyHint: Bool {
        isCurrentlySleepy
            && reactionLabel == nil
            && !coordinator.focusTimer.isActive
    }

    private static func isLateNightHour(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 6
    }

    var body: some View {
        ZStack {
            // Subtle 0.65s radial sparkle burst around the badge when all tasks are done
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) * (.pi / 4.0) + (.pi / 8.0)
                    let radius: CGFloat = (29 + 14 * sparkleProgress) * scale
                    let dotSize: CGFloat = index.isMultiple(of: 2) ? 4.8 : 3.6
                    let dotColor: Color = index.isMultiple(of: 2)
                        ? theme.accent
                        : Color(red: 0.96, green: 0.76, blue: 0.22)

                    Circle()
                        .fill(dotColor)
                        .frame(width: dotSize, height: dotSize)
                        .scaleEffect(1.0 - 0.35 * sparkleProgress)
                        .offset(
                            x: CGFloat(cos(angle)) * radius,
                            y: CGFloat(sin(angle)) * radius
                        )
                }
            }
            .opacity(sparkleVisible ? max(0, 1.0 - Double(sparkleProgress)) : 0)
            .allowsHitTesting(false)

            // Tiny soft "z" hint subtly floating above badge when sleepy & idle
            if showSleepyHint {
                Text("z")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.readableAccent(for: colorScheme))
                    .offset(x: 20 * scale, y: -(diameter / 2) - (sleepyDrift ? 8 : 4))
                    .opacity(sleepyDrift ? 0.88 : 0.42)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }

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
                    .offset(y: -(diameter / 2 + 9))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Main floating pill + live circular Focus Timer progress ring
            ZStack(alignment: .topTrailing) {
                ZStack {
                    ClippySurfaceBackground(cornerRadius: diameter / 2)
                        .frame(width: diameter, height: diameter)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    coordinator.isOverlayVisible
                                        ? theme.readableAccent(for: colorScheme).opacity(0.85)
                                        : (colorScheme == .dark ? Color.white.opacity(0.22) : theme.accent.opacity(0.32)),
                                    lineWidth: coordinator.isOverlayVisible ? 1.8 : 1.2
                                )
                        )

                    // Live Focus Timer progress ring around the avatar
                    if let timer = coordinator.focusTimer.snapshot, timer.isActive {
                        Circle()
                            .stroke(theme.accent.opacity(0.18), lineWidth: 3.5)
                            .frame(width: diameter + 4, height: diameter + 4)

                        Circle()
                            .trim(from: 0, to: timer.remainingFraction)
                            .stroke(
                                theme.accent,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: diameter + 4, height: diameter + 4)
                            .opacity(timer.isPaused ? 0.55 : 1.0)
                            .animation(.linear(duration: 0.45), value: timer.remainingFraction)
                    }

                    CompanionCharacterView(
                        style: coordinator.preferences.companionStyle,
                        theme: theme,
                        size: coordinator.activeCustomAvatarImage != nil ? 54 * scale : 38 * scale,
                        isBlinking: isBlinking,
                        isLookingUp: isHovered || coordinator.isOverlayVisible,
                        isHappy: coordinator.reaction != .none,
                        isFocused: coordinator.focusTimer.isRunning,
                        isSleepy: isCurrentlySleepy,
                        customImage: coordinator.activeCustomAvatarImage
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
                        .font(.system(size: size == .small ? 9.5 : 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, size == .small ? 4 : 5.5)
                        .frame(minWidth: size == .small ? 16 : 20, minHeight: size == .small ? 16 : 20)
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

            // Live Focus Timer countdown pill or imminent meeting pill below badge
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
                    .offset(y: diameter / 2 + 4)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            } else if let pill = MeetingFlowFormatter.nextMeetingPill(for: coordinator.calendarWhispers.imminentMeeting) {
                HStack(spacing: 3) {
                    Image(systemName: pill.meeting.joinURL != nil ? "video.fill" : "calendar")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(pill.badgeText)
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(theme.accent)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(colorScheme == .dark ? Color.black.opacity(0.45) : .white.opacity(0.9), lineWidth: 1.2)
                )
                .fixedSize()
                .offset(y: diameter / 2 + 4)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .frame(width: size.windowSize.width, height: size.windowSize.height)
        .contentShape(Circle().inset(by: min(size.windowSize.width, size.windowSize.height) / 2 - diameter / 2 - 5))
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

            if coordinator.reaction == .allDone {
                sparkleBurstToken += 1
                let burstID = sparkleBurstToken
                var resetTx = Transaction()
                resetTx.disablesAnimations = true
                withTransaction(resetTx) {
                    sparkleProgress = 0
                    sparkleVisible = true
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(16))
                    guard sparkleBurstToken == burstID else { return }
                    withAnimation(.easeOut(duration: 0.65)) {
                        sparkleProgress = 1
                    }
                    try? await Task.sleep(for: .milliseconds(670))
                    guard sparkleBurstToken == burstID else { return }
                    sparkleVisible = false
                    sparkleProgress = 0
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4.4))
                guard !Task.isCancelled else { break }
                guard !isCurrentlySleepy else { continue }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(130))
                isBlinking = false
            }
        }
        .task {
            while !Task.isCancelled {
                isLateNight = Self.isLateNightHour()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .task(id: showSleepyHint) {
            guard showSleepyHint else {
                sleepyDrift = false
                return
            }
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 1.6)) {
                    sleepyDrift.toggle()
                }
                try? await Task.sleep(for: .milliseconds(1600))
            }
        }
        .animation(.easeOut(duration: 0.18), value: coordinator.reaction)
        .animation(.easeOut(duration: 0.22), value: showSleepyHint)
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
