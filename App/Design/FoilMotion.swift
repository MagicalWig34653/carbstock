import SwiftUI
import UIKit

/// Foil gives flat under the finger and pops back. With reduced motion only the action remains.
private struct FoilPress: ViewModifier {
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: pressed && !reduceMotion ? 0.96 : 1, y: pressed && !reduceMotion ? 0.9 : 1)
            .animation(reduceMotion ? nil : pressed ? .easeOut(duration: 0.08) : .spring(duration: 0.34, bounce: 0.55), value: pressed)
    }
}

/// Filled, outlined and destructive buttons of the design language.
struct FoilButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }
    var kind: Kind = .primary
    var small = false
    var wide = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let text: Color = kind == .primary ? .inkInverse : kind == .destructive ? .danger : .ink
        configuration.label
            .font(.foil(small ? .subheadline : .headline))
            .foregroundStyle(text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, small ? 14 : 20)
            .padding(.vertical, small ? 8 : 12)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: small ? 44 : 52)
            .background {
                let shape = RoundedRectangle(cornerRadius: small ? 13 : 16)
                if kind == .primary { shape.fill(Color.ink) } else { shape.strokeBorder(text, lineWidth: 1.5) }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .modifier(FoilPress(pressed: configuration.isPressed))
    }
}

/// The round − and + keys of a stock row.
struct FoilRoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom(Kanit.medium, fixedSize: 26))
            .foregroundStyle(configuration.isPressed ? Color.inkInverse : Color.ink)
            .frame(width: 44, height: 44)
            .background(Circle().fill(configuration.isPressed ? Color.ink : Color.fill))
            .contentShape(Circle())
            .modifier(FoilPress(pressed: configuration.isPressed))
    }
}

extension ButtonStyle where Self == FoilButtonStyle {
    static var foilPrimary: FoilButtonStyle { FoilButtonStyle() }
    static var foilSecondary: FoilButtonStyle { FoilButtonStyle(kind: .secondary) }
}

/// The signature movement: the pack lifts out, the top strip rips open in small jerks, both fall. It answers a
/// booking and never blocks the next tap. The haptics stay when motion is reduced.
private struct TearOff: ViewModifier {
    let trigger: Int
    let look: PackLook
    let width: CGFloat
    @State private var played = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Frame {
        var lift: CGFloat = 0
        var fall: CGFloat = 0
        var lidAngle = 0.0
        var lidFall: CGFloat = 0
        var visible = 0.0
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    KeyframeAnimator(initialValue: Frame(), trigger: trigger) { frame in
                        ZStack {
                            FoilMark(look: look, width: width)
                                .mask(alignment: .bottom) { Rectangle().frame(height: width * 1.1) }
                                .offset(y: frame.lift + frame.fall)
                                .rotationEffect(.degrees(frame.fall / -5))
                            FoilMark(look: look, width: width)
                                .mask(alignment: .top) { Rectangle().frame(height: width * 0.35) }
                                .rotationEffect(.degrees(frame.lidAngle), anchor: .topTrailing)
                                .offset(x: frame.lidFall / 3, y: frame.lift + frame.lidFall)
                        }
                        .opacity(frame.visible)
                    } keyframes: { _ in
                        KeyframeTrack(\.visible) { MoveKeyframe(1); LinearKeyframe(1, duration: 0.66); LinearKeyframe(0, duration: 0.16) }
                        KeyframeTrack(\.lift) { SpringKeyframe(-12, duration: 0.2); LinearKeyframe(-12, duration: 0.62) }
                        KeyframeTrack(\.fall) { LinearKeyframe(0, duration: 0.41); CubicKeyframe(90, duration: 0.41) }
                        KeyframeTrack(\.lidAngle) {
                            LinearKeyframe(0, duration: 0.17); MoveKeyframe(8); LinearKeyframe(7, duration: 0.07)
                            MoveKeyframe(17); LinearKeyframe(15, duration: 0.09); MoveKeyframe(32); CubicKeyframe(150, duration: 0.49)
                        }
                        KeyframeTrack(\.lidFall) { LinearKeyframe(0, duration: 0.36); CubicKeyframe(60, duration: 0.46) }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            // `task` runs again whenever the view reappears, so each trigger is played only once.
            .task(id: trigger) {
                guard trigger > played else { return }
                played = trigger
                let generator = UIImpactFeedbackGenerator(style: .rigid)
                for pause in [205, 66, 90] {
                    try? await Task.sleep(for: .milliseconds(pause))
                    if Task.isCancelled { return }
                    generator.impactOccurred(intensity: 0.5)
                }
            }
    }
}

/// One more: the pack drops in from above and lands.
private struct DropIn: ViewModifier {
    let trigger: Int
    let look: PackLook
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Frame {
        var y: CGFloat = 0
        var visible = 0.0
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    KeyframeAnimator(initialValue: Frame(), trigger: trigger) { frame in
                        FoilMark(look: look, width: width).offset(y: frame.y).opacity(frame.visible)
                    } keyframes: { _ in
                        KeyframeTrack(\.y) { MoveKeyframe(-70); CubicKeyframe(0, duration: 0.23) }
                        KeyframeTrack(\.visible) { MoveKeyframe(1); LinearKeyframe(1, duration: 0.23); LinearKeyframe(0, duration: 0.05) }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: trigger)
    }
}

/// Thrown away: the pack is crushed and drops. Sits above the list, the row is already gone.
struct CrushedPack: View {
    let trigger: Int
    let look: PackLook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Pose {
        var scale: CGFloat = 1
        var angle = 0.0
        var fall: CGFloat = 0
        var visible = 0.0
    }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(), trigger: trigger) { pose in
            FoilMark(look: look, width: 90)
                .scaleEffect(x: pose.scale, y: pose.scale * pose.scale)
                .rotationEffect(.degrees(pose.angle))
                .offset(y: pose.fall)
                .opacity(reduceMotion ? 0 : pose.visible)
        } keyframes: { _ in
            KeyframeTrack(\.visible) { MoveKeyframe(1); LinearKeyframe(1, duration: 0.55); LinearKeyframe(0, duration: 0.07) }
            KeyframeTrack(\.scale) { LinearKeyframe(0.8, duration: 0.14); LinearKeyframe(0.55, duration: 0.15) }
            KeyframeTrack(\.angle) { MoveKeyframe(-16); LinearKeyframe(9, duration: 0.2); LinearKeyframe(150, duration: 0.42) }
            KeyframeTrack(\.fall) { LinearKeyframe(-12, duration: 0.29); CubicKeyframe(420, duration: 0.33) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .medium), trigger: trigger)
    }
}

/// Bought: the pack falls into the stock.
struct FallingPack: View {
    let trigger: Int
    let look: PackLook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Pose {
        var y: CGFloat = 0
        var visible = 0.0
    }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(), trigger: trigger) { pose in
            FoilMark(look: look, width: 90).offset(y: pose.y).opacity(reduceMotion ? 0 : pose.visible)
        } keyframes: { _ in
            KeyframeTrack(\.y) { CubicKeyframe(-16, duration: 0.12); CubicKeyframe(420, duration: 0.28) }
            KeyframeTrack(\.visible) { MoveKeyframe(1); LinearKeyframe(1, duration: 0.34); LinearKeyframe(0, duration: 0.06) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .medium), trigger: trigger)
    }
}

/// The verdict stamp comes down once, when it appears or changes.
private struct Stamp: ViewModifier {
    let value: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || reduceMotion ? 1 : 2.1)
            .opacity(landed || reduceMotion ? 1 : 0)
            .rotationEffect(.degrees(landed || reduceMotion ? -5 : 4))
            .onAppear { land() }
            .onChange(of: value) { landed = false; land() }
            .sensoryFeedback(.impact(weight: .medium), trigger: value)
    }

    private func land() {
        withAnimation(reduceMotion ? nil : .timingCurve(0.6, 0, 0.9, 0.5, duration: 0.3)) { landed = true }
    }
}

/// Working: a welding seam runs while something takes time. Stands still with reduced motion.
struct SeamProgress: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var paused: Bool {
        #if DEBUG
        if TestWindows.endlessMotionStops { return true }
        #endif
        return reduceMotion
    }

    var body: some View {
        TimelineView(.animation(paused: paused)) { time in
            Canvas { context, size in
                var x = CGFloat(time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.4)) / 0.4 * 10 - 10
                while x < size.width {
                    context.fill(Path(CGRect(x: x, y: 0, width: 3, height: size.height)), with: .color(.ink))
                    x += 10
                }
            }
        }
        .frame(width: 36, height: 7)
        .accessibilityLabel("Lädt")
    }
}

/// A field in use gets a welded seam that runs in from the left.
private struct SeamField: ViewModifier {
    /// A required value is not there: once the field was left, the seam turns red and stretches.
    var missing = false
    @FocusState private var focused: Bool
    @State private var left = false
    @State private var stretch: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .padding(.bottom, 4)
            .overlay(alignment: .bottomLeading) {
                Line()
                    .stroke(missing && left ? Color.danger : Color.ink, style: StrokeStyle(lineWidth: 3, dash: [2, 3]))
                    .frame(height: 3)
                    .scaleEffect(x: focused || (missing && left) ? stretch : 0, anchor: .leading)
                    .animation(reduceMotion ? nil : .spring(duration: 0.26), value: focused)
                    .accessibilityHidden(true)
            }
            .onChange(of: focused) { was, now in
                guard was && !now else { return }
                left = true
                guard missing, !reduceMotion else { return }
                stretch = 0.2
                withAnimation(.easeOut(duration: 0.26)) { stretch = 1 }
            }
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) }
        }
    }
}

extension View {
    func tearOff(_ trigger: Int, look: PackLook, width: CGFloat = 36) -> some View {
        modifier(TearOff(trigger: trigger, look: look, width: width))
    }
    func dropIn(_ trigger: Int, look: PackLook, width: CGFloat = 36) -> some View {
        modifier(DropIn(trigger: trigger, look: look, width: width))
    }
    func stamp(_ value: String) -> some View { modifier(Stamp(value: value)) }
    func seamField(missing: Bool = false) -> some View { modifier(SeamField(missing: missing)) }
}
