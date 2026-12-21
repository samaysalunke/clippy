import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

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

struct CatHeadShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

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
        p.addQuadCurve(to: CGPoint(x: w * 0.67, y: h * 0.82), control: CGPoint(x: w * 0.755, y: h * 0.92))
        p.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.82), control: CGPoint(x: w * 0.585, y: h * 0.72))
        p.addQuadCurve(to: CGPoint(x: w * 0.33, y: h * 0.82), control: CGPoint(x: w * 0.415, y: h * 0.92))
        p.addQuadCurve(to: CGPoint(x: w * 0.16, y: h * 0.82), control: CGPoint(x: w * 0.245, y: h * 0.72))
        p.closeSubpath()
        return p
    }
}

struct CompanionCharacterView: View {
    let style: CompanionStyle
    var theme: ClippyTheme = .cobalt
    var size: CGFloat = 36
    var isBlinking: Bool = false
    var isLookingUp: Bool = false
    var isHappy: Bool = false
    var isFocused: Bool = false
    var isSleepy: Bool = false
    #if canImport(UIKit)
    var customImage: UIImage? = nil
    #endif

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
        #if canImport(UIKit)
        if let customImage {
            Image(uiImage: customImage)
                .resizable()
                .scaledToFill()
                .frame(width: size * 0.96, height: size * 0.96)
                .clipShape(Circle())
                .frame(width: size, height: size)
        } else {
            builtInCharacter
        }
        #else
        builtInCharacter
        #endif
    }

    @ViewBuilder
    private var builtInCharacter: some View {
        switch style {
        case .paperclip: paperclipCharacter
        case .buddy: buddyCharacter
        case .robot: robotCharacter
        case .cat: catCharacter
        case .ghost: ghostCharacter
        case .minimal: minimalCharacter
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

            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(themeGradient)
                .frame(width: size * 0.82, height: size * 0.64)
                .offset(y: size * 0.10)

            RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                .fill(Color.black.opacity(0.36))
                .frame(width: size * 0.62, height: size * 0.30)
                .offset(y: size * 0.08 + (isLookingUp ? -size * 0.03 : 0))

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
