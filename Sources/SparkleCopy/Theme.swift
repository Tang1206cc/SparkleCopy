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

// MARK: - Native AppKit Vibrancy Surfaces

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
    var radius: CGFloat = 14
    var material: NSVisualEffectView.Material = .hudWindow
    @Environment(\.accessibilityReduceTransparency) var opaque
    @Environment(\.colorSchemeContrast) var contrast

    func body(content: Content) -> some View {
        if opaque || contrast == .increased {
            content.background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            content.background(
                VibrancyView(material: material, blendingMode: .behindWindow)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            )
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
                .overlay(material == .hudWindow ? PaperPalette.hudOverlay : PaperPalette.panelOverlay)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

// MARK: - Apple-Native Adaptive Palette

enum PaperPalette {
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

    // Typography Hierarchy (macOS HIG Neutral Calibration)
    static let ink = adaptive(0x1D1D1F, 0xF5F5F7)
    static let subdued = adaptive(0x6E6E73, 0x9A9AA2)
    static let tertiary = adaptive(0x98989F, 0x66666E)

    // Restrained Iris Brand Accent
    static let accent = adaptive(0x5842D6, 0x9E89FF)
    static let accentHover = adaptive(0x4B36C4, 0xAE9BFF)
    static let accentStrong = adaptive(0x4733BA, 0x8A73FA)
    static let primaryInk = Color.white

    // Surfaces & Material Layers
    static let surface = adaptive(0xF5F5F7, 0x1B1B1F)
    static let canvas = adaptive(0xFFFFFF, 0x1E1E23)
    static let raised = adaptive(0xFFFFFF, 0x25252B)
    static let elevatedControl = adaptive(0xFFFFFF, 0x2D2D34)
    static let field = adaptive(0xFFFFFF, 0x18181D)
    static let recessed = adaptive(0xF1F1F4, 0x16161A)
    static let inspectorStage = adaptive(0xF7F7FA, 0x17171B)
    static let toolbar = adaptive(0xFAFAFC, 0x222228)
    static let statusBar = adaptive(0xF8F8FA, 0x1D1D23)
    static let sidebarFallback = adaptive(0xEFEFF3, 0x1F1F24)
    static let sidebarTint = adaptive(0xF4F4F8, 0x1C1C21, lightAlpha: 0.36, darkAlpha: 0.34)
    static let panelOverlay = adaptive(0xFFFFFF, 0x1D1D23, lightAlpha: 0.48, darkAlpha: 0.50)
    static let hudOverlay = adaptive(0xFAFAFC, 0x1B1B21, lightAlpha: 0.62, darkAlpha: 0.62)

    // Optical Hairlines & Interactive Fills
    static let line = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.095)
    static let subtleLine = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.065)
    static let strongLine = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.13, darkAlpha: 0.15)
    static let rim = adaptive(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.85, darkAlpha: 0.11)
    static let capsule = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.044, darkAlpha: 0.072)
    static let hoverFill = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.058, darkAlpha: 0.085)
    static let sidebarSelected = adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.072, darkAlpha: 0.115)
    static let selection = adaptive(0x5842D6, 0x9E89FF, lightAlpha: 0.105, darkAlpha: 0.19)
    static let selectionBorder = adaptive(0x5842D6, 0x9E89FF, lightAlpha: 0.24, darkAlpha: 0.34)
    static let batchBanner = adaptive(0x5842D6, 0x9E89FF, lightAlpha: 0.07, darkAlpha: 0.13)

    // Semantic Status
    static let positive = adaptive(0x1E874B, 0x30D158)
    static let positiveFill = adaptive(0x1E874B, 0x30D158, lightAlpha: 0.10, darkAlpha: 0.15)
    static let warning = adaptive(0xB85D00, 0xFF9F0A)
    static let warningFill = adaptive(0xB85D00, 0xFF9F0A, lightAlpha: 0.10, darkAlpha: 0.15)
    static let danger = adaptive(0xC92A3E, 0xFF453A)
    static let dangerFill = adaptive(0xC92A3E, 0xFF453A, lightAlpha: 0.09, darkAlpha: 0.15)
    static let star = adaptive(0xD68200, 0xFFD60A)

    // Editorial Reading Canvas
    static let paperInk = adaptive(0x1D1D1F, 0xF2F2F5)
    static let paperSubdued = adaptive(0x515156, 0xB4B4BC)
    static let paperBackground = adaptive(0xFFFFFF, 0x1C1C21)

    // Subtle Optical Gradients (Restrained, Non-Neon)
    static let chrome = toolbar
    static let preview = inspectorStage
    static let primaryFill = LinearGradient(
        colors: [adaptive(0x634CE0, 0x9A84FF), adaptive(0x533CCE, 0x826BF2)],
        startPoint: .top, endPoint: .bottom
    )

    static func kind(_ name: String) -> (ink: Color, fill: Color, muted: Color) {
        switch name {
        case "link":
            return (adaptive(0x0066CC, 0x5AC8FA),
                    adaptive(0x007AFF, 0x5AC8FA, lightAlpha: 0.095, darkAlpha: 0.145),
                    adaptive(0x007AFF, 0x5AC8FA, lightAlpha: 0.045, darkAlpha: 0.07))
        case "file":
            return (adaptive(0xB26300, 0xFFB340),
                    adaptive(0xFF9500, 0xFFB340, lightAlpha: 0.105, darkAlpha: 0.15),
                    adaptive(0xFF9500, 0xFFB340, lightAlpha: 0.045, darkAlpha: 0.07))
        case "image":
            return (adaptive(0x8E3EA8, 0xD688F0),
                    adaptive(0xAF52DE, 0xD688F0, lightAlpha: 0.095, darkAlpha: 0.15),
                    adaptive(0xAF52DE, 0xD688F0, lightAlpha: 0.045, darkAlpha: 0.07))
        default:
            return (adaptive(0x4E4E58, 0xB8B8C4),
                    adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.085),
                    adaptive(0x000000, 0xFFFFFF, lightAlpha: 0.03, darkAlpha: 0.045))
        }
    }
}

// MARK: - Hairline Borders & Optical Surface Modifiers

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

struct MacCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 11
    var fill: Color = PaperPalette.raised

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.07),
                                scheme == .dark ? Color.white.opacity(0.055) : Color.black.opacity(0.09)
                            ],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.035), radius: scheme == .dark ? 6 : 3, y: 1)
    }
}

extension View {
    func sparkleGlass(radius: CGFloat = 14) -> some View { modifier(Glass(radius: radius)) }

    func macCard(radius: CGFloat = 11, fill: Color = PaperPalette.raised) -> some View {
        modifier(MacCardModifier(radius: radius, fill: fill))
    }

    func hairlineBorder(_ radius: CGFloat, color: Color = PaperPalette.line, width: CGFloat = 0.75) -> some View {
        modifier(HairlineBorder(radius: radius, color: color, width: width))
    }
}

// MARK: - Tactile Apple-Native Button Styles

struct PaperButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var primary = false
    var quiet = false
    var height: CGFloat = 28
    var padding: CGFloat = 11
    var radius: CGFloat = 7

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
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: primary ? .semibold : .medium))
                .padding(.horizontal, padding)
                .frame(minHeight: height)
                .foregroundStyle(
                    !enabled ? PaperPalette.tertiary :
                        primary ? PaperPalette.primaryInk :
                        (quiet && !hover ? PaperPalette.subdued : PaperPalette.ink)
                )
                .background {
                    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                    if primary {
                        if enabled {
                            shape.fill(PaperPalette.primaryFill)
                                .overlay {
                                    shape.fill(hover ? Color.white.opacity(0.08) : .clear)
                                }
                                .overlay {
                                    shape.strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.24), Color.black.opacity(0.12)],
                                            startPoint: .top, endPoint: .bottom
                                        ),
                                        lineWidth: 0.75
                                    )
                                }
                        } else {
                            shape.fill(PaperPalette.capsule)
                                .overlay {
                                    shape.strokeBorder(PaperPalette.subtleLine, lineWidth: 0.75)
                                }
                        }
                    } else if !quiet {
                        shape.fill(hover && enabled ? PaperPalette.hoverFill : PaperPalette.elevatedControl)
                            .overlay {
                                shape.strokeBorder(
                                    hover && enabled ? PaperPalette.strongLine : PaperPalette.line,
                                    lineWidth: 0.75
                                )
                            }
                    } else if hover && enabled {
                        shape.fill(PaperPalette.hoverFill)
                    }
                }
                .shadow(
                    color: primary
                        ? Color.black.opacity(enabled ? (scheme == .dark ? 0.25 : 0.10) : 0)
                        : (!quiet ? Color.black.opacity(enabled && scheme == .light ? 0.04 : 0) : .clear),
                    radius: primary ? 2 : 1,
                    y: 0.5
                )
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.98 : 1)
                .opacity(enabled ? (configuration.isPressed ? 0.88 : 1) : 0.85)
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

struct ToolbarIconStyle: ButtonStyle {
    var active = false
    var size: CGFloat = 28
    var destructive = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, active: active, size: size, destructive: destructive, enabled: enabled, reduceMotion: reduceMotion)
    }

    private struct Content: View {
        let configuration: ButtonStyle.Configuration
        let active: Bool
        let size: CGFloat
        let destructive: Bool
        let enabled: Bool
        let reduceMotion: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                .foregroundStyle(
                    destructive && hover ? PaperPalette.danger :
                        (active ? PaperPalette.accent : (hover ? PaperPalette.ink : PaperPalette.subdued))
                )
                .frame(minWidth: size, minHeight: size)
                .padding(.horizontal, 4)
                .background {
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(
                            destructive && hover ? PaperPalette.dangerFill :
                                (active ? PaperPalette.selection : (hover && enabled ? PaperPalette.hoverFill : .clear))
                        )
                }
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.42)
                .contentShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: hover)
                .onHover { hover = $0 }
        }
    }
}

struct SidebarRowStyle: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, selected: selected)
    }

    private struct Content: View {
        let configuration: ButtonStyle.Configuration
        let selected: Bool
        @State private var hover = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? PaperPalette.sidebarSelected :
                                (configuration.isPressed || hover ? PaperPalette.hoverFill : .clear))
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: hover)
                .onHover { hover = $0 }
        }
    }
}

struct RowStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat = 8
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
                                hover ? PaperPalette.capsule : .clear)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: hover)
                .onHover { hover = $0 }
        }
    }
}

struct DestructiveButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var height: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        DestructiveContent(configuration: configuration, height: height, enabled: enabled, reduceMotion: reduceMotion)
    }

    private struct DestructiveContent: View {
        let configuration: ButtonStyle.Configuration
        let height: CGFloat
        let enabled: Bool
        let reduceMotion: Bool
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 11)
                .frame(minHeight: height)
                .foregroundStyle(PaperPalette.danger)
                .background(
                    PaperPalette.dangerFill.opacity(hover && enabled ? 1.45 : 1),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .hairlineBorder(7, color: PaperPalette.danger.opacity(hover && enabled ? 0.34 : 0.20))
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.98 : 1)
                .opacity(enabled ? 1 : 0.42)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hover)
                .onHover { hover = $0 }
        }
    }
}

/// Preserve brand color even while the deliberately empty legal URL is disabled.
struct DocumentLinkStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hover ? PaperPalette.accent : PaperPalette.subdued)
            .underline(hover)
            .onHover { hover = $0 }
    }
}

// MARK: - Native UI Primitives

struct SparkleKeycap: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .foregroundStyle(PaperPalette.ink.opacity(0.76))
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(PaperPalette.elevatedControl, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(PaperPalette.strongLine, lineWidth: 0.6)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.06), radius: 0.5, y: 0.75)
    }
}

struct HairlineDivider: View {
    var vertical = false
    var subtle = false
    var body: some View {
        Rectangle()
            .fill(subtle ? PaperPalette.subtleLine : PaperPalette.line)
            .frame(width: vertical ? 0.75 : nil, height: vertical ? nil : 0.75)
            .allowsHitTesting(false)
    }
}

struct CheckerboardBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var cellSize: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let tile = scheme == .dark ? Color.white.opacity(0.036) : Color.black.opacity(0.026)
            let cols = Int(ceil(size.width / cellSize))
            let rows = Int(ceil(size.height / cellSize))
            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(c) * cellSize, y: CGFloat(r) * cellSize, width: cellSize, height: cellSize)
                    context.fill(Path(rect), with: .color(tile))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Unified Apple System Settings canvas used by Settings, Language, Updates, and About.
/// Pairs directly with RootView's native Source-List Sidebar instead of adding a redundant sidebar.
struct PaperSettingsLayout<Content: View>: View {
    let page: Page
    let subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(L(page.rawValue))
                    .font(.system(size: 14.5, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(PaperPalette.ink)
                Text(L(subtitle))
                    .font(.system(size: 11.5))
                    .foregroundStyle(PaperPalette.subdued)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(height: 40)
            .background(PaperPalette.toolbar)

            HairlineDivider()

            ScrollView {
                content
                    .frame(maxWidth: 620, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(PaperPalette.surface)
        }
        .foregroundStyle(PaperPalette.ink)
    }
}
