//
//  DesignSystem.swift
//  Van Chess
//

import SwiftUI

enum VCPalette {
    static let goldLight = Color(red: 0.93, green: 0.79, blue: 0.45)
    static let gold = Color(red: 0.83, green: 0.66, blue: 0.30)
    static let goldDeep = Color(red: 0.64, green: 0.48, blue: 0.17)
    static let emerald = Color(red: 0.18, green: 0.68, blue: 0.47)
    static let crimson = Color(red: 0.84, green: 0.28, blue: 0.28)
    static let amber = Color(red: 0.92, green: 0.64, blue: 0.20)

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold, goldDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func canvasBackground(for scheme: ColorScheme) -> LinearGradient {
        if scheme == .dark {
            return LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.07, blue: 0.09),
                    Color(red: 0.09, green: 0.10, blue: 0.13),
                    Color(red: 0.05, green: 0.06, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.95, blue: 0.93),
                    Color(red: 0.93, green: 0.91, blue: 0.88),
                    Color(red: 0.95, green: 0.94, blue: 0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func cardSurface(for scheme: ColorScheme, highContrast: Bool = false) -> Color {
        if scheme == .dark {
            return highContrast
                ? Color(red: 0.15, green: 0.16, blue: 0.20)
                : Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.92)
        } else {
            return highContrast
                ? Color.white
                : Color.white.opacity(0.90)
        }
    }

    static func elevatedSurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.16, green: 0.18, blue: 0.22)
            : Color(red: 0.98, green: 0.97, blue: 0.95)
    }

    static func border(for scheme: ColorScheme, highContrast: Bool = false) -> Color {
        if highContrast {
            return scheme == .dark ? Color.white.opacity(0.35) : Color.black.opacity(0.30)
        }
        return scheme == .dark
            ? Color.white.opacity(0.10)
            : Color.black.opacity(0.08)
    }

    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.96, green: 0.95, blue: 0.93) : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    static func secondaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.70, green: 0.72, blue: 0.77) : Color(red: 0.36, green: 0.38, blue: 0.44)
    }
}

struct VCCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 18
    var highContrast: Bool = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(VCPalette.cardSurface(for: colorScheme, highContrast: highContrast))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(VCPalette.border(for: colorScheme, highContrast: highContrast), lineWidth: highContrast ? 1.5 : 1)
            )
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.08), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func vcCard(cornerRadius: CGFloat = 18, padding: CGFloat = 18, highContrast: Bool = false) -> some View {
        modifier(VCCardModifier(cornerRadius: cornerRadius, padding: padding, highContrast: highContrast))
    }

    func vcScreenBackground() -> some View {
        modifier(VCScreenBackgroundModifier())
    }
}

struct VCScreenBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        ZStack {
            VCPalette.canvasBackground(for: colorScheme)
                .ignoresSafeArea()
            content
        }
    }
}

struct VCPrimaryButtonStyle: ButtonStyle {
    var accent: Color = VCPalette.gold
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.semibold))
            .foregroundColor(isDestructive ? .white : Color(red: 0.08, green: 0.07, blue: 0.05))
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(minHeight: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDestructive ? LinearGradient(colors: [VCPalette.crimson, VCPalette.crimson.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing) : LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct VCSecondaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundColor(VCPalette.primaryText(for: colorScheme))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(VCPalette.elevatedSurface(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(VCPalette.border(for: colorScheme), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct VCBadge: View {
    let text: String
    var color: Color = VCPalette.gold

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(color.opacity(0.16))
            )
            .overlay(
                Capsule()
                    .stroke(color.opacity(0.35), lineWidth: 0.8)
            )
    }
}

struct VCEmptyStateView: View {
    @Environment(\.colorScheme) private var colorScheme
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 42, weight: .light))
                .foregroundColor(VCPalette.gold)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundColor(VCPalette.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(VCPrimaryButtonStyle())
                    .padding(.top, 6)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct VCSectionHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundColor(VCPalette.primaryText(for: colorScheme))
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
