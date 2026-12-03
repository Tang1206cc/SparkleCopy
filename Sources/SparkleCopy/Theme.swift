import SwiftUI
import AppKit

enum SparkleTheme {
    static let accent = PaperPalette.accent
    static let surface = PaperPalette.surface
    static let icon: NSImage = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return makeVectorIcon(size: 256)
    }()

    private static func makeVectorIcon(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            let scale = size / 1024
            cg.scaleBy(x: scale, y: scale)

            let background = NSBezierPath(roundedRect: NSRect(x: 46, y: 46, width: 932, height: 932), xRadius: 210, yRadius: 210)
            NSGradient(colors: [
                NSColor(srgbRed: 0.78, green: 0.67, blue: 1.0, alpha: 1),
                NSColor(srgbRed: 0.40, green: 0.23, blue: 0.78, alpha: 1)
            ])?.draw(in: background, angle: -60)

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -15), blur: 28, color: NSColor.black.withAlphaComponent(0.16).cgColor)
            NSColor.white.withAlphaComponent(0.38).setFill()
            NSBezierPath(roundedRect: NSRect(x: 252, y: 226, width: 426, height: 560), xRadius: 52, yRadius: 52).fill()
            cg.restoreGState()

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: NSColor.black.withAlphaComponent(0.16).cgColor)
            NSColor.white.withAlphaComponent(0.96).setFill()
            NSBezierPath(roundedRect: NSRect(x: 326, y: 174, width: 426, height: 560), xRadius: 52, yRadius: 52).fill()
            cg.restoreGState()

            NSColor(srgbRed: 0.56, green: 0.39, blue: 0.88, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 430, y: 682, width: 218, height: 83), xRadius: 29, yRadius: 29).fill()

            for (index, width) in [240.0, 206, 152].enumerated() {
                NSColor(srgbRed: 0.70, green: 0.61, blue: 0.88, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(x: 418, y: 549 - Double(index) * 86, width: width, height: 24), xRadius: 12, yRadius: 12).fill()
            }

            let star = NSBezierPath()
            star.move(to: NSPoint(x: 773, y: 476))
            star.curve(to: NSPoint(x: 870, y: 379), controlPoint1: NSPoint(x: 789, y: 399), controlPoint2: NSPoint(x: 793, y: 395))
            star.curve(to: NSPoint(x: 773, y: 282), controlPoint1: NSPoint(x: 793, y: 363), controlPoint2: NSPoint(x: 789, y: 359))
            star.curve(to: NSPoint(x: 676, y: 379), controlPoint1: NSPoint(x: 757, y: 359), controlPoint2: NSPoint(x: 753, y: 363))
            star.curve(to: NSPoint(x: 773, y: 476), controlPoint1: NSPoint(x: 753, y: 395), controlPoint2: NSPoint(x: 757, y: 399))
            NSColor(srgbRed: 1, green: 0.88, blue: 0.69, alpha: 1).setFill()
            star.fill()
            return true
        }
        return image
    }
}

// MARK: - Native Vibrancy & Glass Materials

struct VibrancyView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .followsWindowActiveState

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
    }
}

struct Glass: ViewModifier {
    var radius: CGFloat = 16
    var material: NSVisualEffectView.Material = .hudWindow
    @Environment(\.accessibilityReduceTransparency) var opaque
    @Environment(\.colorSchemeContrast) var contrast

    func body(content: Content) -> some View {
        if opaque || contrast == .increased {
            content.background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            content.background(VibrancyView(material: material, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
        }
    }
}

struct SidebarSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if opaque || contrast == .increased {
            PaperPalette.sidebarFallback
        } else {
            VibrancyView(material: .sidebar, blendingMode: .behindWindow)
                .overlay(PaperPalette.sidebarTint)
        }
    }
}

struct PopoverSurface: View {
    var radius: CGFloat = 14
    var material: NSVisualEffectView.Material = .popover
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if opaque || contrast == .increased {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(PaperPalette.raised)
        } else {
            VibrancyView(material: material, blendingMode: .behindWindow)
                .overlay(PaperPalette.panelOverlay)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

extension View {
    func sparkleGlass(radius: CGFloat = 16) -> some View { modifier(Glass(radius: radius)) }

    func card(padding inset: CGFloat = 16, radius: CGFloat = 12) -> some View {
        padding(inset)
            .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .hairlineBorder(radius)
    }

    func hairlineBorder(_ radius: CGFloat, color: Color = PaperPalette.line, width: CGFloat = 0.75) -> some View {
        modifier(HairlineBorder(radius: radius, color: color, width: width))
    }

    func paperBorder(_ radius: CGFloat, color: Color = PaperPalette.line) -> some View {
        modifier(HairlineBorder(radius: radius, color: color, width: 0.75))
    }
}

// MARK: - Adaptive Apple-Native Palette

enum PaperPalette {
    static func color(_ hex: UInt32, alpha: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255,
              opacity: alpha)
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let value = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return NSColor(srgbRed: Double((value >> 16) & 255) / 255,
                           green: Double((value >> 8) & 255) / 255,
                           blue: Double(value & 255) / 255,
                           alpha: alpha)
        })
    }

    // Core Typography & Brand Tokens
    static let ink = adaptive(0x16161A, 0xF5F5F7)
    static let subdued = adaptive(0x6E6E78, 0x9898A3)
    static let tertiary = adaptive(0x9A9AA4, 0x6E6E78)
    static let accent = adaptive(0x633CE0, 0xA88BFF)
    static let accentStrong = adaptive(0x522BC9, 0x9675FF)

    // Surfaces & Elevation
    static let surface = adaptive(0xF6F6F9, 0x18181C)
    static let canvas = adaptive(0xFFFFFF, 0x1E1E24)
    static let raised = adaptive(0xFFFFFF, 0x25252C)
    static let field = adaptive(0xFFFFFF, 0x1A1A20)
    static let sidebarFallback = adaptive(0xF1F1F5, 0x202026)
    static let sidebarTint = adaptive(0xFFFFFF, 0x1C1C22, lightAlpha: 0.25, darkAlpha: 0.30)
    static let panelOverlay = adaptive(0xFFFFFF, 0x1A1A22, lightAlpha: 0.42, darkAlpha: 0.45)

    // Subtle Fills & Hairlines
    static let line = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)
    static let strongLine = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.13, darkAlpha: 0.16)
    static let rim = adaptive(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.72, darkAlpha: 0.14)
    static let capsule = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.048, darkAlpha: 0.075)
    static let hoverFill = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.08)
    static let selection = adaptive(0x633CE0, 0xA88BFF, lightAlpha: 0.12, darkAlpha: 0.22)
    static let selectionBorder = adaptive(0x633CE0, 0xA88BFF, lightAlpha: 0.28, darkAlpha: 0.42)

    // Semantic Status Colors
    static let positive = adaptive(0x1E8E5A, 0x32D74B)
    static let positiveFill = adaptive(0x1E8E5A, 0x32D74B, lightAlpha: 0.12, darkAlpha: 0.16)
    static let warning = adaptive(0xC96A00, 0xFF9F0A)
    static let warningFill = adaptive(0xC96A00, 0xFF9F0A, lightAlpha: 0.12, darkAlpha: 0.16)
    static let danger = adaptive(0xD7263D, 0xFF453A)
    static let dangerFill = adaptive(0xD7263D, 0xFF453A, lightAlpha: 0.10, darkAlpha: 0.16)

    // Editorial Text Surface Tokens
    static let paperInk = adaptive(0x18181C, 0xF3F3F6)
    static let paperSubdued = adaptive(0x52525B, 0xB4B4BE)
    static let paperBackground = adaptive(0xFFFFFF, 0x222228)

    // Subtle Gradients
    static let chrome = LinearGradient(
        colors: [adaptive(0xFAFAFC, 0x222228, lightAlpha: 0.92, darkAlpha: 0.90),
                 adaptive(0xF5F5F9, 0x1D1D22, lightAlpha: 0.92, darkAlpha: 0.90)],
        startPoint: .top, endPoint: .bottom)
    static let catalog = LinearGradient(
        colors: [adaptive(0xF5F5F8, 0x1D1D23), adaptive(0xF2F2F6, 0x1A1A20)],
        startPoint: .top, endPoint: .bottom)
    static let preview = LinearGradient(
        colors: [adaptive(0xF9F9FC, 0x17171B), adaptive(0xF4F4F8, 0x151519)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let panel = LinearGradient(
        colors: [adaptive(0xF8F8FB, 0x1F1F25), adaptive(0xF3F3F7, 0x1A1A20)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let primaryFill = LinearGradient(
        colors: [adaptive(0x7450EC, 0x9E7EFF), adaptive(0x5A34D6, 0x7E5BEF)],
        startPoint: .top, endPoint: .bottom)
    static let primaryInk = Color.white

    static func kind(_ name: String) -> (ink: Color, fill: Color, tail: Color) {
        switch name {
        case "link":
            return (adaptive(0x0070E0, 0x4DA3FF),
                    adaptive(0x007AFF, 0x0A84FF, lightAlpha: 0.10, darkAlpha: 0.16),
                    adaptive(0x007AFF, 0x0A84FF, lightAlpha: 0.04, darkAlpha: 0.08))
        case "file":
            return (adaptive(0xC66A00, 0xFFAC38),
                    adaptive(0xFF9500, 0xFF9F0A, lightAlpha: 0.11, darkAlpha: 0.16),
                    adaptive(0xFF9500, 0xFF9F0A, lightAlpha: 0.04, darkAlpha: 0.08))
        case "image":
            return (adaptive(0xA636B8, 0xDA74EE),
                    adaptive(0xAF52DE, 0xBF5AF2, lightAlpha: 0.10, darkAlpha: 0.17),
                    adaptive(0xAF52DE, 0xBF5AF2, lightAlpha: 0.04, darkAlpha: 0.08))
        default:
            return (accent,
                    adaptive(0x633CE0, 0xA88BFF, lightAlpha: 0.10, darkAlpha: 0.17),
                    adaptive(0x633CE0, 0xA88BFF, lightAlpha: 0.04, darkAlpha: 0.08))
        }
    }
}

// MARK: - Hairline Border

struct HairlineBorder: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let radius: CGFloat
    var color = PaperPalette.line
    var width: CGFloat = 0.75

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(color, lineWidth: contrast == .increased ? 1.25 : width)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Button Styles

struct PaperButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var primary = false
    var quiet = false
    var height: CGFloat = 28
    var padding: CGFloat = 10
    var radius: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        ButtonContent(
            configuration: configuration,
            primary: primary,
            quiet: quiet,
            height: height,
            padding: padding,
            radius: radius,
            enabled: enabled,
            reduceMotion: reduceMotion
        )
    }

    private struct ButtonContent: View {
        let configuration: ButtonStyle.Configuration
        let primary: Bool
        let quiet: Bool
        let height: CGFloat
        let padding: CGFloat
        let radius: CGFloat
        let enabled: Bool
        let reduceMotion: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: primary ? .semibold : .medium))
                .padding(.horizontal, padding)
                .frame(minHeight: height)
                .foregroundStyle(primary ? PaperPalette.primaryInk : (quiet && !hover ? PaperPalette.subdued : PaperPalette.ink))
                .background {
                    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                    if primary {
                        shape.fill(PaperPalette.primaryFill)
                            .overlay {
                                shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                            }
                    } else if !quiet {
                        shape.fill(hover ? PaperPalette.hoverFill : PaperPalette.capsule)
                    } else if hover {
                        shape.fill(PaperPalette.hoverFill)
                    }
                }
                .overlay {
                    if !primary && !quiet {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(PaperPalette.line, lineWidth: 0.75)
                    }
                }
                .shadow(color: primary ? PaperPalette.accent.opacity(enabled ? 0.22 : 0) : .clear, radius: 6, y: 2)
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.97 : 1)
                .opacity(enabled ? (configuration.isPressed ? 0.86 : 1) : 0.52)
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hover)
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8), value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

struct ToolbarIconStyle: ButtonStyle {
    var active = false
    var size: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, active: active, size: size, reduceMotion: reduceMotion)
    }

    private struct Content: View {
        let configuration: ButtonStyle.Configuration
        let active: Bool
        let size: CGFloat
        let reduceMotion: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? PaperPalette.accent : (hover ? PaperPalette.ink : PaperPalette.subdued))
                .frame(minWidth: size, minHeight: size)
                .padding(.horizontal, 5)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? PaperPalette.selection : (hover ? PaperPalette.hoverFill : .clear))
                }
                .overlay {
                    if active {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(PaperPalette.selectionBorder, lineWidth: 0.75)
                    }
                }
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
                .onHover { hover = $0 }
        }
    }
}

struct RowStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat = 9
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, selected: selected, radius: radius)
    }

    struct Row: View {
        let configuration: ButtonStyle.Configuration
        var selected: Bool
        var radius: CGFloat
        @State var hover = false
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var body: some View {
            configuration.label
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .background {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(selected ? PaperPalette.selection :
                                configuration.isPressed ? PaperPalette.hoverFill :
                                hover ? PaperPalette.hoverFill : .clear)
                }
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(PaperPalette.selectionBorder, lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
                .onHover { hover = $0 }
        }
    }
}

struct AccentButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .foregroundStyle(primary ? PaperPalette.primaryInk : PaperPalette.accent)
            .background {
                let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                if primary { shape.fill(PaperPalette.primaryFill) }
                else { shape.fill(PaperPalette.selection) }
            }
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.42)
    }
}

struct DestructiveButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        DestructiveContent(configuration: configuration, enabled: enabled, reduceMotion: reduceMotion)
    }

    private struct DestructiveContent: View {
        let configuration: ButtonStyle.Configuration
        let enabled: Bool
        let reduceMotion: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .frame(minHeight: 28)
                .foregroundStyle(PaperPalette.danger)
                .background(
                    PaperPalette.dangerFill.opacity(hover ? 1.3 : 1),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .hairlineBorder(8, color: PaperPalette.danger.opacity(0.25))
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.97 : 1)
                .opacity(enabled ? 1 : 0.42)
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onHover { hover = $0 }
        }
    }
}

/// Preserve brand color even while the deliberately empty legal URL is disabled.
struct DocumentLinkStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(PaperPalette.accent.opacity(hover ? 0.8 : 1))
            .underline(hover)
            .onHover { hover = $0 }
    }
}

// MARK: - Apple-Native Visual Primitives

struct SystemIconTile: View {
    let symbol: String
    var colors: [Color] = [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.35, green: 0.21, blue: 0.78)]
    var size: CGFloat = 24
    var iconSize: CGFloat = 12.5
    var radius: CGFloat = 6

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                }
            Image(systemName: symbol)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: colors.last?.opacity(0.25) ?? .clear, radius: 3, y: 1)
        .accessibilityHidden(true)
    }
}

struct SparkleKeycap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(PaperPalette.ink.opacity(0.82))
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(PaperPalette.strongLine, lineWidth: 0.6)
            }
            .shadow(color: .black.opacity(0.06), radius: 0.5, y: 1)
    }
}

struct HairlineDivider: View {
    var vertical = false
    var body: some View {
        Rectangle()
            .fill(PaperPalette.line)
            .frame(width: vertical ? 0.75 : nil, height: vertical ? nil : 0.75)
            .allowsHitTesting(false)
    }
}

struct CheckerboardBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var cellSize: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let light = scheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.03)
            let cols = Int(ceil(size.width / cellSize))
            let rows = Int(ceil(size.height / cellSize))
            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(c) * cellSize, y: CGFloat(r) * cellSize, width: cellSize, height: cellSize)
                    context.fill(Path(rect), with: .color(light))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
