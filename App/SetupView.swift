import AppKit
import BellboyCore
import SwiftUI

/// Where the bellboy and his bubble stand on each screen. He is one view for the whole setup, so he
/// walks between these spots (and sizes) instead of being replaced.
struct SetupStage: Equatable {
    static let size = CGSize(width: 700, height: 560)
    /// The side he is drawn at; smaller screens scale him down.
    static let figure: CGFloat = 180

    var center: CGPoint
    var scale: CGFloat
    /// Top-left corner and widest width of the bubble.
    var bubbleOrigin: CGPoint
    var bubbleWidth: CGFloat
    var tail: BubbleTail
    var tailOffset: CGFloat
    var titleSize: CGFloat

    static func `for`(_ page: SetupPage) -> SetupStage {
        switch page {
        case .welcome:
            SetupStage(center: CGPoint(x: 190, y: 254), scale: 1.3, bubbleOrigin: CGPoint(x: 350, y: 170), bubbleWidth: 326,
                       tail: .leading, tailOffset: 86, titleSize: 28)
        case .parts, .grants, .step:
            SetupStage(center: CGPoint(x: 88, y: 98), scale: 0.5, bubbleOrigin: CGPoint(x: 156, y: 52), bubbleWidth: 404,
                       tail: .leading, tailOffset: 40, titleSize: 22)
        case .finish:
            SetupStage(center: CGPoint(x: 540, y: 206), scale: 0.72, bubbleOrigin: CGPoint(x: 408, y: 304), bubbleWidth: 262,
                       tail: .top, tailOffset: 132, titleSize: 22)
        }
    }

    var figureSize: CGFloat { Self.figure * scale }
    /// Where his feet touch the ground.
    var floor: CGPoint { CGPoint(x: center.x, y: center.y + figureSize * 0.465) }
}

/// The setup window. The bellboy greets you, lets you pick the parts, asks for what they need on one screen
/// of tiles, shows what is worth knowing and sees you off. He says all of it himself; the screens under him
/// only hold what you click. One colour, calm grounds, and nothing moves with Reduce Motion on.
struct SetupView: View {
    @Bindable var model: SetupModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.setupStill) private var still
    /// False until the window first shows: he then pops up from his shadow and his bubble follows.
    @State private var introduced = false
    /// The tile under the pointer: he talks about that one.
    @State private var hovered: String?
    /// Where the pointer is on the first screen, for his eyes.
    @State private var pointer: CGSize?
    @State private var hop = 0
    @State private var tip = 0
    @State private var pleased = false
    /// The step whose live look (the camera's picture) is showing.
    @State private var looking: String?

    static let size = SetupStage.size

    private var stage: SetupStage { .for(model.current) }
    private var isIntroduced: Bool { introduced || still }

    var body: some View {
        // Read once a second, so a tile switches itself on when macOS said yes in another window.
        let _ = model.tick
        ZStack(alignment: .topLeading) {
            // Nothing is drawn or animated once the window is closed.
            if model.isShowing {
                SetupBackdrop(light: stage.center, radius: stage.figureSize * 1.5,
                              floor: stage.floor, floorWidth: stage.figureSize * 0.6)
                    .frame(width: Self.size.width, height: Self.size.height)
                    .animation(motion(SetupMotion.travel), value: model.index)

                content
                    .id(model.current.id)
                    .transition(.setupStep(forward: model.movedForward, reduceMotion: reduceMotion))

                mirror
                bubble
                bellhop

                footer
                    .frame(width: Self.size.width)
                    .offset(y: Self.size.height - 66)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .animation(motion(SetupMotion.page), value: model.index)
        .onContinuousHover(coordinateSpace: .local) { phase in trackPointer(phase) }
        .onAppear {
            guard !introduced else { return }
            withAnimation(motion(.spring(response: 0.55, dampingFraction: 0.62))) { introduced = true }
        }
        .onChange(of: model.cheers) { cheer() }
        .onChange(of: model.justGranted) { _, id in
            // What was just allowed shows itself once, like the camera's picture.
            if let id, model.grants.first(where: { $0.id == id })?.doneView != nil { looking = id }
        }
        .onChange(of: model.index) {
            hovered = nil
            looking = nil
            if case .finish = model.current { cheer(after: 0.45) }
        }
        .ignoresSafeArea()
    }

    private func motion(_ animation: Animation) -> Animation? { reduceMotion || still ? nil : animation }

    // MARK: The bellboy and his words

    private var bellhop: some View {
        Bellhop(gaze: gaze, happy: pleased, tip: tip, hop: hop, size: SetupStage.figure, still: reduceMotion || still)
            // First appearance: he springs up from his feet.
            .scaleEffect(isIntroduced ? 1 : 0.3, anchor: UnitPoint(x: 0.5, y: 0.96))
            .opacity(isIntroduced ? 1 : 0)
            .scaleEffect(stage.scale)
            .offset(x: stage.center.x - SetupStage.figure / 2, y: stage.center.y - SetupStage.figure / 2)
            .animation(motion(SetupMotion.travel), value: model.index)
            .onTapGesture { hop += 1 }
    }

    private var bubble: some View {
        let anchor: UnitPoint = stage.tail == .leading ? .leading : .top
        return SpeechBubble(line: line, tail: stage.tail, tailOffset: stage.tailOffset, titleSize: stage.titleSize)
            .id(line)
            .transition(.asymmetric(
                insertion: reduceMotion ? .opacity : .scale(scale: 0.9, anchor: anchor).combined(with: .opacity),
                removal: .opacity.animation(.easeOut(duration: 0.08))))
            .frame(width: stage.bubbleWidth, alignment: .topLeading)
            // First appearance: the bubble pops out of him a beat after he lands.
            .scaleEffect(isIntroduced || reduceMotion ? 1 : 0.6, anchor: anchor)
            .opacity(isIntroduced ? 1 : 0)
            .animation(motion(.spring(response: 0.5, dampingFraction: 0.7).delay(0.22)), value: introduced)
            .offset(x: stage.bubbleOrigin.x, y: stage.bubbleOrigin.y)
            .animation(motion(.spring(response: 0.62, dampingFraction: 0.8)), value: model.index)
            // A new line on the same screen: the quicker spring.
            .animation(motion(.spring(response: 0.42, dampingFraction: 0.72)), value: line)
    }

    /// What he says. On the tiles screen he talks about the tile that is waiting, else the one under the
    /// pointer, else the next one to switch on.
    private var line: BubbleLine {
        switch model.current {
        case .welcome:
            BubbleLine(title: "Welcome to Bellboy",
                       text: "I'm your bellboy. I keep your Mac awake, mind your screens\(hasFans ? " and fans" : ""), hold up a mirror and tidy your menu bar.")
        case .parts:
            BubbleLine(title: "Pick your helpers", text: "Switch on the ones you'd like. You can change this any time in Settings.")
        case .grants:
            grantsLine
        case .step(let step):
            BubbleLine(title: step.title, text: step.explanation)
        case .finish:
            BubbleLine(title: nil, text: "I'm on duty up there now. Click my icon whenever you need me.")
        }
    }

    private var hasFans: Bool { model.modules.contains { $0.info.id == "breeze" } }

    private var grantsLine: BubbleLine {
        if let step = model.waitingGrant {
            if model.isSlow(step), let hint = step.slowHint { return BubbleLine(title: step.title, text: hint) }
            let lines = step.instructions()
            if !lines.isEmpty { return BubbleLine(title: step.title, text: lines.joined(separator: " ") + " I notice by myself.") }
        }
        if let hovered, let step = model.grants.first(where: { $0.id == hovered }) { return explain(step) }
        if let step = model.nextGrant { return explain(step) }
        return BubbleLine(title: "All switched on", text: "Thank you! That's everything I need from you.")
    }

    private func explain(_ step: SetupStep) -> BubbleLine {
        BubbleLine(title: step.title, text: model.isDone(step) ? "That's on. Thank you!" : step.explanation)
    }

    /// Where he looks: at the pointer when he says hello, at the tile he talks about, over to System
    /// Settings while he waits for you.
    private var gaze: CGSize {
        switch model.current {
        case .welcome:
            return pointer ?? .zero
        case .parts:
            let position = hovered.flatMap { id in model.modules.firstIndex { $0.info.id == id } }
            return position.map { tileGaze($0, columns: partColumns) } ?? CGSize(width: 0.5, height: 0.9)
        case .grants:
            if model.waitingGrant != nil { return CGSize(width: 0.9, height: -0.7) }
            let id = hovered ?? model.nextGrant?.id
            let position = id.flatMap { id in model.grants.firstIndex { $0.id == id } }
            return position.map { tileGaze($0) } ?? .zero
        case .step:
            return CGSize(width: 0.6, height: 0.9)
        case .finish:
            return pleased ? .zero : CGSize(width: -0.35, height: -0.9)
        }
    }

    /// Tiles stand in columns under him: the left one is straight down, the others down and across.
    private func tileGaze(_ position: Int, columns: Int = 2) -> CGSize {
        switch position % columns {
        case 0: CGSize(width: 0.15, height: 1)
        case columns - 1: CGSize(width: 0.95, height: 0.75)
        default: CGSize(width: 0.6, height: 0.9)
        }
    }

    /// Up to four parts stand in two columns. A fifth needs a third one.
    private var partColumns: Int { model.modules.count > 4 ? 3 : 2 }

    /// He tips his cap, hops and smiles for a moment.
    private func cheer(after delay: Double = 0) {
        guard !reduceMotion, !still else { return }
        Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            tip += 1
            hop += 1
            pleased = true
            try? await Task.sleep(for: .seconds(1.5))
            pleased = false
        }
    }

    private func trackPointer(_ phase: HoverPhase) {
        guard case .welcome = model.current, !still else {
            if pointer != nil { pointer = nil }
            return
        }
        switch phase {
        case .active(let point):
            func step(_ value: CGFloat) -> CGFloat { (min(max(value, -1), 1) * 8).rounded() / 8 }
            let look = CGSize(width: step((point.x - stage.center.x) / 240), height: step((point.y - stage.center.y + 30) / 220))
            if look != pointer { pointer = look }
        case .ended:
            pointer = nil
        }
    }

    // MARK: Screens

    @ViewBuilder private var content: some View {
        switch model.current {
        case .welcome: welcome
        case .parts: parts
        case .grants: grants
        case .step(let step): explain(page: step)
        case .finish: finish
        }
    }

    /// He and his bubble carry the welcome. Under them, one quiet promise.
    private var welcome: some View {
        StageColumn(top: 320, leading: 368, width: 300) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "lock.fill").font(.system(size: 11))
                Text("Everything stays on your Mac.").font(.system(size: 12))
            }
            .foregroundStyle(.secondary)
            .setupEntrance(3)
        }
    }

    private var parts: some View {
        StageColumn(top: 186) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: partColumns), spacing: 14) {
                ForEach(Array(model.modules.enumerated()), id: \.element.info.id) { position, module in
                    PartTile(info: module.info, isOn: model.isOn(module), height: partColumns == 2 ? 120 : 130) {
                        model.set(module, on: !model.isOn(module))
                        hop += 1
                    }
                    .onHover { inside in hover(module.info.id, inside) }
                    .setupEntrance(position + 1)
                }
            }
        }
    }

    /// Everything the parts need, as tiles. Up to two stand side by side at full height; more share the
    /// room in two rows, and more than four in three low ones.
    private var grants: some View {
        let steps = model.grants
        let compact = steps.count > 2, low = steps.count > 4
        return StageColumn(top: low ? 182 : 186) {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: low ? 10 : 14) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { position, step in
                        GrantTile(step: step, done: model.isDone(step), waiting: model.isWaiting(step),
                                  isNext: model.nextGrant?.id == step.id, compact: compact, low: low,
                                  isLooking: looking == step.id,
                                  press: { model.press(step) },
                                  look: { looking = looking == step.id ? nil : step.id })
                            .onHover { inside in hover(step.id, inside) }
                            .setupEntrance(position + 1)
                    }
                }
                if !compact {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "lock.fill").font(.system(size: 11))
                        Text(model.nextGrant == nil ? "You can switch these off again any time in Settings."
                                : "This screen notices by itself when something is switched on.")
                            .font(.system(size: 12))
                            .contentTransition(.opacity)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .setupEntrance(3)
                }
            }
        }
    }

    /// A step that only shows something: its drawing on a sheet, then the keys worth knowing.
    private func explain(page step: SetupStep) -> some View {
        StageColumn(top: 186) {
            VStack(alignment: .leading, spacing: 22) {
                if let picture = step.picture {
                    picture
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity)
                        .setupSheet()
                        .setupEntrance(1)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(step.hints.enumerated()), id: \.element.id) { position, hint in
                        HStack(spacing: 14) {
                            KeyCap(label: hint.key).frame(width: 44, alignment: .leading)
                            Text(hint.text).font(.system(size: 14))
                        }
                        .setupEntrance(position + 2)
                    }
                }
                .padding(.horizontal, 6)
            }
        }
    }

    /// The last screen: what to remember on the left, the menu bar he lives in above him.
    private var finish: some View {
        let shortcuts = model.actions.compactMap { action in action.shortcut().map { (action.title, $0.display) } }.prefix(4)
        return ZStack(alignment: .topLeading) {
            StageColumn(top: 100, leading: 48, width: 330) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("You're all set.")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .setupEntrance(0)
                    Text(shortcuts.isEmpty ? "Bellboy lives in your menu bar." : "A few keys worth knowing.")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                        .setupEntrance(1)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(shortcuts.enumerated()), id: \.offset) { position, shortcut in
                            HStack(spacing: 14) {
                                HStack(spacing: 5) {
                                    ForEach(Array(shortcut.1.enumerated()), id: \.offset) { _, key in
                                        KeyCap(label: String(key), height: 30)
                                    }
                                }
                                .frame(width: 112, alignment: .leading)
                                Text(shortcut.0).font(.system(size: 14))
                            }
                            .setupEntrance(position + 2)
                        }
                    }
                    .padding(.top, 24)
                    LoginTile(isOn: model.openAtLogin) { model.openAtLogin.toggle() }
                        .padding(.top, 24)
                        .setupEntrance(shortcuts.count + 2)
                }
            }
            MiniMenuBar()
                .setupEntrance(1)
                .offset(x: 418, y: 40)
        }
    }

    private func hover(_ id: String, _ inside: Bool) {
        if inside { hovered = id } else if hovered == id { hovered = nil }
    }

    /// A small round mirror next to his bubble: a live look at what was just allowed.
    @ViewBuilder private var mirror: some View {
        if case .grants = model.current, let looking,
           let view = model.grants.first(where: { $0.id == looking && model.isDone($0) })?.doneView {
            view
                .frame(width: 96, height: 96)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(SetupPalette.sheet, lineWidth: 3) }
                .shadow(color: SetupPalette.shadow, radius: 12, x: 0, y: 5)
                .offset(x: 580, y: 46)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
        }
    }

    // MARK: Buttons

    private var footer: some View {
        HStack(spacing: 8) {
            if model.canGoBack {
                Button("Back") { model.back() }.buttonStyle(SetupQuietButtonStyle())
            }
            Spacer()
            if model.canSkip {
                // The tiles carry the red buttons; skipping is the quiet way out.
                Button("Skip for Now") { model.skip() }.buttonStyle(SetupQuietButtonStyle())
            }
            if model.showsPrimary {
                Button(model.primaryTitle) { model.primary() }
                    .buttonStyle(SetupPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.busy)
            }
        }
        .overlay {
            if model.pages.count > 1 {
                StepDots(count: model.pages.count, current: model.index, furthest: model.furthest, canJump: !model.busy) { model.go(to: $0) }
            }
        }
        .padding(.horizontal, 26)
        .frame(height: 66)
    }
}

// MARK: - Pieces

/// Lays a screen's content out on the stage: from `top` down, between the side margins.
private struct StageColumn<Content: View>: View {
    var top: CGFloat
    var leading: CGFloat = 40
    var width: CGFloat = 620
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: width, alignment: .topLeading)
            .offset(x: leading, y: top)
            .frame(width: SetupStage.size.width, height: SetupStage.size.height, alignment: .topLeading)
    }
}

/// One part as a tile with a switch. The whole tile is the button.
private struct PartTile: View {
    let info: ModuleInfo
    let isOn: Bool
    let height: CGFloat
    let flip: () -> Void

    var body: some View {
        Button(action: flip) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    SetupTile(symbol: info.symbol, color: isOn ? info.color : Color.primary.opacity(0.28), size: 30)
                    Spacer()
                    LiveSwitch(isOn: isOn)
                }
                Text(info.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.top, 12)
                Text(info.tagline)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height)
            .setupSheet(isOn: isOn)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isOn)
        }
        .buttonStyle(SetupTileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(info.name): \(info.tagline)")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

/// One thing to allow, as a tile. The whole tile (switch included) is the button that asks macOS, so the
/// switch never pretends to be a control it is not: it flips on by itself once macOS said yes. Only the
/// next tile to switch on gets the red action; the others wait in a quiet style.
private struct GrantTile: View {
    let step: SetupStep
    let done: Bool
    let waiting: Bool
    let isNext: Bool
    let compact: Bool
    /// The smallest of the three sizes: the symbol stands next to the title, and the action is only words.
    let low: Bool
    /// True while this step's live look is showing.
    let isLooking: Bool
    let press: () -> Void
    let look: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.setupStill) private var still
    /// 0 when the switch just flipped on, 1 at rest: a green ring swells out of the tile and fades, once.
    @State private var ring: CGFloat = 1
    @State private var checkBounce = 0

    var body: some View {
        Button { done ? look() : press() } label: { if low { lowTile } else { tile } }
            .buttonStyle(SetupTileButtonStyle())
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(SetupPalette.positive, lineWidth: 2)
                    .scaleEffect(1 + 0.06 * ring)
                    .opacity(ring < 1 ? 0.55 * (1 - ring) : 0)
                    .allowsHitTesting(false)
            }
            .onChange(of: done) { _, isOn in
                guard isOn, !reduceMotion, !still else { return }
                ring = 0
                withAnimation(.easeOut(duration: 0.75)) { ring = 1 }
                DispatchQueue.main.async { checkBounce += 1 }
            }
            // A finished tile is only a button when it has something to show.
            .disabled(done && step.doneView == nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(step.title), \(done ? "on" : "off")")
            .accessibilityHint(done ? "" : step.button ?? "")
            .accessibilityAddTraits(.isButton)
    }

    private var lowTile: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: done ? step.doneSymbol ?? step.symbol : step.symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(done ? AnyShapeStyle(SetupPalette.positive) : AnyShapeStyle(.primary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22)
                Text(step.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                LiveSwitch(isOn: done)
            }
            Text(step.summary)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 3)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                if done {
                    Image(systemName: "checkmark.circle.fill").symbolEffect(.bounce, value: checkBounce)
                    Text(step.doneView == nil ? "Switched on." : isLooking ? "Hide" : "Switched on. Take a look")
                } else if waiting {
                    ProgressView().controlSize(.mini)
                    Text("Waiting for you.")
                } else {
                    Text(step.button ?? "Allow")
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                }
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(done ? AnyShapeStyle(SetupPalette.positive) : isNext && !waiting ? AnyShapeStyle(SetupPalette.uniformText) : AnyShapeStyle(.secondary))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 94)
        .setupSheet(isOn: done)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.62), value: done)
        .animation(.easeOut(duration: 0.15), value: waiting)
    }

    private var tile: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Image(systemName: done ? step.doneSymbol ?? step.symbol : step.symbol)
                    .font(.system(size: compact ? 18 : 21))
                    .foregroundStyle(done ? AnyShapeStyle(SetupPalette.positive) : AnyShapeStyle(.primary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 26, alignment: .leading)
                Spacer()
                LiveSwitch(isOn: done)
            }
            Text(step.title)
                .font(.system(size: compact ? 15 : 17, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, compact ? 8 : 16)
            Text(step.summary)
                .font(.system(size: compact ? 12 : 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .lineSpacing(compact ? 1 : 2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, compact ? 2 : 5)
            Spacer(minLength: compact ? 6 : 14)
            ZStack(alignment: .leading) {
                if done {
                    HStack(spacing: 10) {
                        Label {
                            Text("Switched on.")
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").symbolEffect(.bounce, value: checkBounce)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SetupPalette.positive)
                        if step.doneView != nil {
                            SetupActionLabel(title: isLooking ? "Hide" : "Take a Look", prominent: false, small: true)
                        }
                    }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
                } else if waiting {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(step.fallback == nil ? "Waiting for you." : "Waiting. Click to open Settings again.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .transition(.opacity)
                } else {
                    SetupActionLabel(title: step.button ?? "Allow", prominent: isNext, small: compact)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: compact ? 26 : 34, alignment: .leading)
        }
        .padding(compact ? 14 : 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: compact ? 146 : 200)
        .setupSheet(isOn: done)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.62), value: done)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: isNext)
        .animation(.easeOut(duration: 0.15), value: waiting)
    }
}

/// "Open Bellboy when I log in", as a small tile with a switch.
private struct LoginTile: View {
    let isOn: Bool
    let flip: () -> Void

    var body: some View {
        Button(action: flip) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open Bellboy when I log in").font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary)
                    Text("So I'm there after every restart.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                LiveSwitch(isOn: isOn)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .setupSheet(radius: 14)
        }
        .buttonStyle(SetupTileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open Bellboy when I log in")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - The floating card

/// A small card that stays on top while you're in System Settings, so the instructions don't disappear
/// behind the window macOS opened.
struct SetupHelperView: View {
    @Bindable var model: SetupModel
    let step: SetupStep
    static let width: CGFloat = 264

    var body: some View {
        let _ = model.tick
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Bellhop(size: 30, still: true)
                Text("Bellboy").font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            ForEach(Array(step.instructions().enumerated()), id: \.offset) { position, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(position + 1).").fontWeight(.semibold).foregroundStyle(.secondary)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
            }
            if model.isSlow(step), let hint = step.slowHint {
                Text(hint).font(.callout).foregroundStyle(SetupPalette.uniformText).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("I'm waiting. I come back by myself.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        // Solid, so it stays readable over whatever is behind it.
        .background(SetupPalette.sheet, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.primary.opacity(0.12), lineWidth: 1))
    }
}
