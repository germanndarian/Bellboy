import AppKit
import BellboyCore
import SwiftUI

/// The setup window: one thing per screen, one main button, always in the same place.
/// The bellboy stays on every screen and says what the screen is about. Each part has its colour,
/// screens slide, and he reacts to what happens. With Reduce Motion on, all of that stays still.
struct SetupView: View {
    @Bindable var model: SetupModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let width: CGFloat = 580

    /// How tall the window is for a screen whose bellboy, words and pictures are this tall together.
    /// No fixed height: a screen with little on it gets a small window, not an empty one.
    /// The screen fills whatever window it is in and reports `model.contentHeight`; the window follows.
    nonisolated static func height(for content: CGFloat) -> CGFloat {
        (24 + content + 18 + 1 + 56).rounded()
    }

    var body: some View {
        // Read once a second, so a step ticks itself off when it was allowed in another window.
        let _ = model.tick
        ZStack {
            // Nothing is drawn or animated once the window is closed.
            if model.isShowing {
                VStack(spacing: 0) {
                    // The bellboy and what he says stay put; only what is under them changes with the screen.
                    VStack(spacing: 14) {
                        HStack(alignment: .center, spacing: 2) {
                            Bellhop(pose: pose, color: accent, still: reduceMotion)
                            SpeechBubble(symbol: symbol, color: accent, title: title, text: speech, done: stepIsDone, still: reduceMotion)
                        }
                        ZStack(alignment: .top) {
                            page
                                .id(model.current.id)
                                .transition(slide)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.contentHeight = $0 }
                    .padding(.horizontal, 30)
                    .padding(.top, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    Divider()
                    bottomBar
                }
                .background { SetupBackdrop(colors: backdrop, still: reduceMotion) }
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.2), value: model.index)
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.25), value: speech)
            }
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        // The window has no visible title bar, so the screen uses that room too.
        .ignoresSafeArea()
    }

    @ViewBuilder private var page: some View {
        switch model.current {
        case .welcome: welcome
        case .step(let step): stepPage(step)
        case .finish: finish
        }
    }

    // MARK: The bellboy and his words

    private func isDone(_ step: SetupStep) -> Bool { step.button != nil && model.isDone(step) }

    private var stepIsDone: Bool {
        if case .step(let step) = model.current { return isDone(step) }
        return false
    }

    private var title: String {
        switch model.current {
        case .welcome: "Welcome to Bellboy"
        case .step(let step): step.title
        case .finish: "You're all set"
        }
    }

    /// What he says. It changes while he waits for you, and once more when the step is done.
    private var speech: String {
        switch model.current {
        case .welcome:
            "I'm your bellboy. I look after four small jobs from one icon in your menu bar. Pick the ones you want."
        case .step(let step):
            if isDone(step) {
                "That's done. Thank you!"
            } else if model.isWaiting(step), !step.instructions().isEmpty {
                "Take your time. I notice by myself when it's on, and bring this window back."
            } else {
                step.explanation
            }
        case .finish:
            "I'm on duty in your menu bar, at the top right of your screen. Click my icon whenever you need me."
        }
    }

    private var pose: BellhopPose {
        switch model.current {
        case .welcome: return .hello
        case .finish: return .salute
        case .step(let step):
            if isDone(step) { return .done }
            if model.isWaiting(step) { return .wait }
            switch step.gesture {
            case .explain: return .explain
            case .look: return .look
            case .preen: return .preen
            }
        }
    }

    /// The small icon next to the title: the step's own, which changes once the step is done.
    private var symbol: String? {
        switch model.current {
        case .welcome: nil
        case .step(let step): isDone(step) ? step.doneSymbol ?? step.symbol : step.symbol
        case .finish: "checkmark"
        }
    }

    // MARK: Colour and motion

    /// The colour of the screen: the part's own on its steps, green at the end.
    private var accent: Color {
        switch model.current {
        case .welcome: .indigo
        case .step(let step): step.color
        case .finish: .green
        }
    }

    /// Three soft lights behind the top of the screen.
    private var backdrop: [Color] {
        switch model.current {
        case .welcome: [.indigo, .orange, .teal]
        case .step(let step): [step.color, step.color, .purple]
        case .finish: [.green, .mint, .yellow]
        }
    }

    /// Screens come in from the side you're heading to.
    private var slide: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let forward = model.movedForward
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 8) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(model.modules, id: \.info.id) { module in
                    PartCard(info: module.info, isOn: Binding(get: { model.isOn(module) }, set: { model.set(module, on: $0) }))
                }
            }
            Text("You can change this any time in Settings.").font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: A part's step

    private func stepPage(_ step: SetupStep) -> some View {
        let done = isDone(step)
        let waiting = model.isWaiting(step)
        let lines = step.instructions()
        return VStack(spacing: 10) {
            if let picture = step.picture {
                picture
                    .padding(.vertical, 12)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            }
            if done {
                // The bellboy says it's done. Only a look at what was just allowed goes under him.
                if let view = step.doneView { view }
            } else {
                if !lines.isEmpty {
                    InstructionList(heading: waiting ? "Now do this" : "What happens next", lines: lines, color: step.color)
                }
                if waiting, let fallback = step.fallback {
                    Button(fallback.title, action: fallback.open).buttonStyle(.link)
                }
                if model.isSlow(step), let hint = step.slowHint {
                    SetupNote(symbol: "lightbulb.fill", color: .orange, text: hint)
                } else if let note = step.note, !waiting {
                    SetupNote(symbol: "info.circle.fill", color: .secondary, text: note)
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.35), value: done)
    }

    // MARK: The last screen

    private var finish: some View {
        VStack(spacing: 12) {
            MenuBarPicture(still: reduceMotion)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open Bellboy when I log in")
                    Text("So it's there after every restart.").font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("Open Bellboy when I log in", isOn: $model.openAtLogin).labelsHidden().toggleStyle(.switch).tint(.green)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            .contentShape(.rect)
            .onTapGesture { model.openAtLogin.toggle() }
        }
    }

    // MARK: Buttons

    /// Where you are: the current screen is a longer pill in its own colour.
    @ViewBuilder private var progress: some View {
        if model.pages.count > 1 {
            HStack(spacing: 6) {
                ForEach(Array(model.pages.enumerated()), id: \.element.id) { position, _ in
                    Capsule()
                        .fill(position == model.index ? accent : Color.primary.opacity(position < model.index ? 0.35 : 0.16))
                        .frame(width: position == model.index ? 22 : 6, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(model.index + 1) of \(model.pages.count)")
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            if model.canGoBack { Button("Back") { model.back() } }
            // Next to Back, where no button can ever grow over it.
            progress.padding(.leading, 6)
            Spacer()
            if model.canSkip { Button("Not Now") { model.skip() } }
            Button(model.primaryTitle) { model.primary() }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .keyboardShortcut(.defaultAction)
                .disabled(model.busy)
        }
        .controlSize(.large)
        .padding(.horizontal, 18)
        .frame(height: 56)
    }
}

// MARK: - Pieces

/// What the bellboy says: a short title and one or two sentences, in a bubble that points at him.
private struct SpeechBubble: View {
    let symbol: String?
    let color: Color
    let title: String
    let text: String
    /// A finished step gets a green tick in front of his words.
    var done = false
    var still = false
    @Environment(\.colorScheme) private var scheme
    @State private var bounce = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                if let symbol { SetupTile(symbol: symbol, color: color, size: 22) }
                Text(title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: bounce)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                        .onAppear { if !still { bounce += 1 } }
                        .accessibilityHidden(true)
                }
                Text(text)
                    .foregroundStyle(.primary.opacity(done ? 0.9 : 0.72))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            .font(.system(size: 14, weight: done ? .medium : .regular))
        }
        .padding(.leading, 14 + BubbleShape.tail)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            BubbleShape()
                .fill(scheme == .dark ? Color(white: 0.2) : .white)
                .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.08), radius: 6, y: 2)
        )
        .overlay(BubbleShape().stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
}

/// A rounded box with a small point on its left side, towards the bellboy.
nonisolated private struct BubbleShape: Shape {
    static let tail: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        let box = Path(roundedRect: CGRect(x: rect.minX + Self.tail, y: rect.minY, width: rect.width - Self.tail, height: rect.height),
                       cornerRadius: 16, style: .continuous)
        var point = Path()
        point.move(to: CGPoint(x: rect.minX + Self.tail + 1, y: rect.midY - 8))
        point.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        point.addLine(to: CGPoint(x: rect.minX + Self.tail + 1, y: rect.midY + 8))
        point.closeSubpath()
        return box.union(point)
    }
}

struct SetupTile: View {
    let symbol: String
    let color: Color
    let size: CGFloat
    /// Change it to make the symbol bounce.
    var bounce = 0

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: bounce)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// One part on the first screen: a card in its colour. Clicking anywhere on it picks it or lets it go.
private struct PartCard: View {
    let info: ModuleInfo
    @Binding var isOn: Bool
    @State private var bounce = 0

    var body: some View {
        Button {
            isOn.toggle()
            bounce += 1
        } label: {
            HStack(alignment: .top, spacing: 10) {
                SetupTile(symbol: info.symbol, color: isOn ? info.color : .gray, size: 32, bounce: bounce)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.name).font(.headline)
                    Text(info.tagline)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? info.color : Color.secondary.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
            .background(isOn ? info.color.opacity(0.15) : Color.primary.opacity(0.05), in: .rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isOn ? info.color.opacity(0.6) : .clear, lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(PressDown())
        .animation(.spring(duration: 0.3, bounce: 0.3), value: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(info.name): \(info.tagline)")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// A button that gives a little under the pointer.
private struct PressDown: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Soft coloured lights behind the top of the screen. They drift slowly and change colour with the screen.
private struct SetupBackdrop: View {
    let colors: [Color]
    let still: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var drift = false

    var body: some View {
        let strength = scheme == .dark ? 0.42 : 0.3
        ZStack(alignment: .top) {
            ForEach(0..<3, id: \.self) { position in
                let color = colors[position % colors.count]
                // A light that fades out by itself, so it stays soft and the words below stay easy to read.
                Circle()
                    .fill(RadialGradient(colors: [color.opacity(strength), color.opacity(0)], center: .center, startRadius: 0, endRadius: 210))
                    .frame(width: 420, height: 420)
                    .offset(x: [-200, 0, 200][position] + (drift ? 24 : -24) * (position == 1 ? -1 : 1),
                            y: -250 + (drift ? 16 : -6) * (position == 1 ? 1 : -1))
            }
        }
        // Takes exactly the room it is given, however little: the lights must never make the screen taller.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.7), value: colors)
        .onAppear {
            guard !still else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { drift = true }
        }
        .accessibilityHidden(true)
    }
}

/// Numbered lines for something you finish in a window macOS opens.
struct InstructionList: View {
    let heading: String
    let lines: [String]
    var footer: String?
    var color: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { position, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(position + 1)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(color, in: .circle)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let footer { Text(footer).font(.callout).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
    }
}

private struct SetupNote: View {
    let symbol: String
    let color: Color
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10, style: .continuous))
    }
}

/// A drawing of the menu bar with Bellboy's icon pointed out. The icon pulses and the arrow nudges at it.
private struct MenuBarPicture: View {
    let still: Bool
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 16) {
                Image(nsImage: StatusIcon.image(.awake)).renderingMode(.template)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.22), in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.green, lineWidth: 1.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.green.opacity(pulse ? 0 : 0.7), lineWidth: 2)
                            .scaleEffect(pulse ? 1.7 : 1)
                    )
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("9:41").font(.system(size: 13, weight: .medium))
            }
            .font(.system(size: 15))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 10))
            HStack(spacing: 4) {
                Image(systemName: "arrow.up").offset(y: pulse ? -3 : 1)
                Text("This is Bellboy")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.green)
            .frame(width: 190, alignment: .leading)
            .padding(.leading, 24)
        }
        .onAppear {
            guard !still else { return }
            withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bellboy's icon is a small laptop in the menu bar.")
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
                SetupTile(symbol: step.symbol, color: step.color, size: 24)
                Text("Bellboy").font(.headline)
            }
            ForEach(Array(step.instructions().enumerated()), id: \.offset) { position, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(position + 1).").fontWeight(.semibold).foregroundStyle(.secondary)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
            }
            if model.isSlow(step), let hint = step.slowHint {
                Text(hint).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Waiting. Bellboy comes back by itself.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        // Solid, so it stays readable over whatever is behind it.
        .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.primary.opacity(0.12), lineWidth: 1))
    }
}
