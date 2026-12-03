import Foundation
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// The verification service mark for custom SwiftUI forms.
@available(macOS 12.0, iOS 15.0, *)
@MainActor
public struct SparkleVerifyBrand: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    private static let logo: Image? = {
        guard let url = SparkleFeedbackClient.resourceBundle.url(forResource: "sparkleai-verify", withExtension: "png") else { return nil }
        #if os(macOS)
        return NSImage(contentsOf: url).map { Image(nsImage: $0) }
        #else
        return UIImage(contentsOfFile: url.path).map { Image(uiImage: $0) }
        #endif
    }()

    public var body: some View {
        Group {
            if let logo = Self.logo {
                logo.renderingMode(.original).resizable().scaledToFit()
                    .frame(width: 144, height: 48)
                    .padding(.horizontal, colorScheme == .dark ? 5 : 0)
                    .background(colorScheme == .dark ? Color.white : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6))
            } else {
                Text(verbatim: "SparkleAI Verify").font(.headline)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "SparkleAI Verify"))
    }
}

@available(macOS 12.0, iOS 15.0, *)
@MainActor
struct VerifyCard: View {
    @ObservedObject var form: FeedbackForm
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var now = Date()
    private var violet: Color { scheme == .dark ? Color(red:0.72,green:0.63,blue:1) : Color(red:0.29,green:0.19,blue:0.83) }
    private let ink = Color(red:0.16,green:0.1,blue:0.36)
    private var phase: VerifyPhase { form.phase }
    private func t(_ key: String) -> String { form.language[key] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    SparkleVerifyBrand()
                    Spacer(minLength: 8)
                    tools.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 6) { SparkleVerifyBrand(); tools }
            }
            if phase == .idle { helper("idle_hint") }
            if phase == .loading || phase.editable || phase == .expired { window }
            if phase.editable && phase != .incorrect { helper("instruction") }
            if phase.editable || phase == .checking { rail }
            if phase == .incorrect {
                Label(t("verification_failed"), systemImage:"exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
            }
            if phase == .checking { ProgressView().progressViewStyle(.linear).tint(violet).accessibilityHidden(true) }
            if phase == .offline { helper(form.detail) }
            if phase == .expired || phase == .offline {
                HStack { Spacer(); Button(t(phase == .expired ? "renew" : "retry")) {
                    Task {
                        if phase == .offline && form.retryAnswer { await form.checkAnswer() }
                        else { await form.refreshCaptcha() }
                    }
                }.buttonStyle(.borderedProminent) }
            }
        }
        .padding(14).frame(maxWidth:.infinity, alignment:.leading)
        .background(RoundedRectangle(cornerRadius:12, style: .continuous).fill(PaperPalette.raised))
        .overlay(RoundedRectangle(cornerRadius:12, style: .continuous).strokeBorder(PaperPalette.line, lineWidth: 0.75))
        .onChange(of: phase) { _, value in if value == .ready || value == .incorrect { focused = true } }
        .onReceive(Timer.publish(every:1,on:.main,in:.common).autoconnect()) { date in now = date; form.tick(at:date) }
        .disabled(form.isRateLimited)
    }

    private func helper(_ key: String) -> some View { Text(t(key)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }

    @ViewBuilder private var tools: some View {
        switch phase {
        case .idle:
            Button { Task { await form.refreshCaptcha() } } label: {
                HStack { Text(t("start")); Image(systemName:"arrow.up.right") }
            }.buttonStyle(.borderedProminent)
        case .ready, .typing, .incorrect:
            HStack(spacing:9) {
                if let expiry = form.captcha?.expiresAt {
                    let seconds = max(0,Int(ceil(expiry.timeIntervalSince(now))))
                    Text(String(format:"%02d:%02d",seconds / 60,seconds % 60)).monospacedDigit().foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                refreshButton
            }
        case .loading, .checking:
            HStack { ProgressView().controlSize(.small); Text(t(phase == .loading ? "fetching" : "verifying")) }
        case .passed:
            HStack {
                Label(t("verified"),systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                if form.canReplaceGrant { refreshButton }
            }
        case .expired: Label(t("expired"),systemImage:"clock").foregroundStyle(.orange)
        case .offline: Label(t(form.retryAnswer ? "check_title" : "load_title"),systemImage:"wifi.exclamationmark").foregroundStyle(.secondary)
        }
    }

    private var refreshButton: some View {
        Button { Task { await form.refreshCaptcha() } } label: { Label(t("refresh"),systemImage:"arrow.clockwise") }
            .buttonStyle(.borderless).foregroundStyle(violet)
    }

    private var window: some View {
        Color.clear.aspectRatio(phase == .expired ? 6.5 : 346.0/87.0, contentMode: .fit)
            .overlay(windowContent)
    }

    private var windowContent: some View {
        ZStack {
            Color(red:0.94,green:0.93,blue:0.99)
            if phase.editable, let image = form.displayImage {
                image.resizable().scaledToFit().accessibilityLabel(t("alt"))
            } else if phase == .expired {
                Text(t("expired_body")).foregroundColor(ink.opacity(0.7))
            } else {
                TimelineView(.animation(minimumInterval:1.0/20, paused:reduceMotion)) { line in
                    Canvas { ctx, size in
                        var stripes = Path()
                        for col in 1..<8 {
                            let x = size.width * CGFloat(col) / 8
                            stripes.move(to:CGPoint(x:x,y:0)); stripes.addLine(to:CGPoint(x:x,y:size.height))
                        }
                        ctx.stroke(stripes,with:.color(ink.opacity(0.13)),lineWidth:1)
                        let y = size.height * (0.5 + (reduceMotion ? 0 : 0.25 * sin(line.date.timeIntervalSinceReferenceDate * 2.5)))
                        var scan = Path()
                        scan.move(to:CGPoint(x:0,y:y+size.height*0.2)); scan.addLine(to:CGPoint(x:size.width,y:y-size.height*0.2))
                        ctx.stroke(scan,with:.color(.purple.opacity(0.65)),lineWidth:1.5)
                    }
                }.accessibilityHidden(true)
            }
        }
        .overlay(Canvas { ctx, size in
            var corner = Path()
            corner.move(to:CGPoint(x:size.width-16,y:0)); corner.addLine(to:CGPoint(x:size.width,y:0))
            corner.addLine(to:CGPoint(x:size.width,y:16)); corner.closeSubpath()
            ctx.fill(corner,with:.color(.purple))
            var marks = Path()
            for p in [CGPoint(x:10,y:10),CGPoint(x:size.width-10,y:size.height-10)] {
                marks.move(to:CGPoint(x:p.x-4,y:p.y)); marks.addLine(to:CGPoint(x:p.x+4,y:p.y))
                marks.move(to:CGPoint(x:p.x,y:p.y-4)); marks.addLine(to:CGPoint(x:p.x,y:p.y+4))
            }
            ctx.stroke(marks,with:.color(ink),lineWidth:1)
        }.allowsHitTesting(false).accessibilityHidden(true))
        .clipShape(RoundedRectangle(cornerRadius:8))
        .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(ink,lineWidth:2))
    }

    private var rail: some View {
        let chars = Array(form.answer)
        return ZStack {
            HStack(spacing:0) {
                ForEach(0..<6) { index in
                    ZStack {
                        if index == chars.count && focused && phase.editable {
                            violet.opacity(0.09)
                            Rectangle().fill(violet).frame(width:2,height:20)
                        }
                        if index < chars.count {
                            Text(String(chars[index])).font(.system(size:20,weight:.semibold,design:.monospaced))
                        }
                    }.frame(maxWidth:.infinity).frame(height:44)
                    if index < 5 { Divider() }
                }
            }.accessibilityHidden(true)
            TextField("",text:Binding(get:{ form.answer },set:{ form.editAnswer($0) }))
                .textFieldStyle(.plain).font(.system(size:20,design:.monospaced))
                .foregroundColor(.clear).tint(.clear)
                .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
                .focused($focused).disabled(!phase.editable)
                .autocorrectionDisabled()
                #if os(iOS)
                .keyboardType(.asciiCapable).textInputAutocapitalization(.characters)
                #endif
                .accessibilityLabel(t("title")).accessibilityHint(t("instruction"))
        }
        .frame(height:44)
        .onTapGesture { if phase.editable { focused = true } }
        .clipShape(RoundedRectangle(cornerRadius:8))
        .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(phase == .incorrect ? .red : (focused ? violet : .secondary.opacity(0.5)),lineWidth:1.5).allowsHitTesting(false))
        .opacity(phase == .checking ? 0.6 : 1)
    }
}


enum VerifyPhase {
    case idle, loading, ready, typing, checking, passed, incorrect, expired, offline
    var editable: Bool { self == .ready || self == .typing || self == .incorrect }
}
