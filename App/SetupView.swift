import AppKit
import BellboyCore
import SwiftUI

/// The setup window: one thing per screen, one main button, always in the same place.
/// It should feel alive, not like a form: every part has its colour, screens slide, icons react,
/// and a finished step gets a small celebration. With Reduce Motion on, all of that stays still.
struct SetupView: View {
    @Bindable var model: SetupModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let size = CGSize(width: 600, height: 640)

    var body: some View {
        // Read once a second, so a step ticks itself off when it was allowed in another window.
        let _ = model.tick
        ZStack {
            // Nothing is drawn or animated once the window is closed.
            if model.isShowing {
                SetupBackdrop(colors: backdrop, still: reduceMotion)
                VStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        page
                            .id(model.current.id)
                            .transition(slide)
                    }
                    .padding(.horizontal, 44)
                    .padding(.top, 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    progress.padding(.bottom, 14)
                    Divider()
                    bottomBar
                }
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.2), value: model.index)
                if !reduceMotion {
                    Confetti(trigger: model.celebrations, lively: isFinish)
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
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

    // MARK: Colour and motion

    private var isFinish: Bool {
        if case .finish = model.current { return true }
        return false
    }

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
        VStack(spacing: 18) {
            PartsOrbit(parts: model.modules.map { ($0.info, model.isOn($0)) }, still: reduceMotion)
            SetupHeader(title: "Welcome to Bellboy",
                        text: "Four small helpers in one menu bar icon. Pick the ones you want on duty. You can change this any time.")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(model.modules, id: \.info.id) { module in
                    PartCard(info: module.info, isOn: Binding(get: { model.isOn(module) }, set: { model.set(module, on: $0) }))
                }
            }
        }
    }

    // MARK: A part's step

    private func stepPage(_ step: SetupStep) -> some View {
        let done = step.button != nil && model.isDone(step)
        let waiting = model.isWaiting(step)
        let lines = step.instructions()
        return VStack(spacing: 18) {
            HeroTile(symbol: done ? step.doneSymbol ?? step.symbol : step.symbol, color: step.color, celebrate: done, still: reduceMotion)
            SetupHeader(title: step.title, text: step.explanation)
            if let picture = step.picture {
                picture
                    .padding(.vertical, 14)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            }
            if done {
                if let view = step.doneView { view }
                DoneBadge(still: reduceMotion)
            } else {
                if !lines.isEmpty {
                    InstructionList(heading: waiting ? "Now do this" : "What happens next", lines: lines,
                                    footer: "This window notices by itself and comes back.", color: step.color)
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
        VStack(spacing: 20) {
            HeroTile(symbol: "checkmark", color: .green, celebrate: true, still: reduceMotion)
            SetupHeader(title: "You're all set",
                        text: "Bellboy is on duty in your menu bar, at the top right of your screen. Click its icon whenever you need it.")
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
            Spacer()
            if model.canSkip { Button("Not Now") { model.skip() } }
            Button(model.primaryTitle) { model.primary() }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .keyboardShortcut(.defaultAction)
                .disabled(model.busy)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .frame(height: 64)
    }
}

// MARK: - Pieces

/// The words on every screen: a short title and one or two sentences.
private struct SetupHeader: View {
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 470)
        }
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

/// The big icon on a screen. It pops in, glows in its colour, and reacts when the step is done.
private struct HeroTile: View {
    let symbol: String
    let color: Color
    let celebrate: Bool
    let still: Bool
    @State private var arrived = false
    @State private var glowing = false
    @State private var bounce = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.55), color.opacity(0)], center: .center, startRadius: 20, endRadius: 78))
                .frame(width: 156, height: 156)
                .scaleEffect(glowing ? 1.12 : 0.9)
            SetupTile(symbol: symbol, color: color, size: 72, bounce: bounce)
                .shadow(color: color.opacity(0.35), radius: 10, y: 5)
        }
        .frame(height: 84)
        .scaleEffect(arrived || still ? 1 : 0.5)
        .rotationEffect(.degrees(arrived || still ? 0 : -14))
        .onAppear {
            guard !still else { return }
            withAnimation(.spring(duration: 0.55, bounce: 0.5)) { arrived = true }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { glowing = true }
            bounce += 1
        }
        .onChange(of: celebrate) { if !still { bounce += 1 } }
    }
}

/// The green tick of a finished step.
private struct DoneBadge: View {
    let still: Bool
    @State private var bounce = 0

    var body: some View {
        Label("Done", systemImage: "checkmark.circle.fill")
            .font(.title2.weight(.semibold))
            .foregroundStyle(.green)
            .symbolEffect(.bounce, value: bounce)
            .transition(.scale(scale: 0.4).combined(with: .opacity))
            .onAppear { if !still { bounce += 1 } }
    }
}

/// The app's icon with the four parts circling it. A part that is switched off goes grey.
private struct PartsOrbit: View {
    let parts: [(ModuleInfo, Bool)]
    let still: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let time = still ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Array(parts.enumerated()), id: \.element.0.id) { position, part in
                    let angle = time * 0.55 + Double(position) / Double(max(parts.count, 1)) * 2 * .pi
                    // How far towards you the tile is: 1 in front of the icon, 0 behind it.
                    let depth = (sin(angle) + 1) / 2
                    SetupTile(symbol: part.0.symbol, color: part.1 ? part.0.color : .gray, size: 34)
                        .scaleEffect(0.74 + 0.36 * depth)
                        .opacity(part.1 ? 0.55 + 0.45 * depth : 0.35)
                        .offset(x: cos(angle) * 150, y: sin(angle) * 16)
                        .zIndex(sin(angle) > 0 ? 1 : -1)
                }
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 76, height: 76)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    .zIndex(0)
            }
        }
        .frame(height: 88)
        .animation(.spring(duration: 0.4, bounce: 0.4), value: parts.map(\.1))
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
                SetupTile(symbol: info.symbol, color: isOn ? info.color : .gray, size: 36, bounce: bounce)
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
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.7), value: colors)
        .onAppear {
            guard !still else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { drift = true }
        }
        .accessibilityHidden(true)
    }
}

/// A burst of paper when something is done. It draws only while the paper is in the air.
private struct Confetti: View {
    let trigger: Int
    /// The last screen gets more of it.
    let lively: Bool
    @State private var started: Date?
    @State private var run = 0
    private static let colors: [Color] = [.indigo, .orange, .blue, .teal, .pink, .yellow, .green]
    private static let length = 2.4

    var body: some View {
        TimelineView(.animation(paused: started == nil)) { context in
            Canvas { canvas, size in
                guard let started else { return }
                let time = context.date.timeIntervalSince(started)
                guard time < Self.length else { return }
                var random = Dice(seed: UInt64(run) &* 7919 &+ 17)
                for piece in 0..<(lively ? 110 : 60) {
                    let side: Double = piece % 2 == 0 ? -1 : 1
                    let startX = size.width / 2 + random.next(-40...40)
                    let speedX = side * random.next(40...300)
                    let speedY = random.next(-620 ... -260)
                    let spin = random.next(-9...9)
                    let turn = random.next(0...6.28)
                    let width = random.next(5...9), height = random.next(8...14)
                    let color = Self.colors[piece % Self.colors.count]
                    let x = startX + speedX * time
                    let y = 120 + speedY * time + 0.5 * 980 * time * time
                    var layer = canvas
                    layer.opacity = max(0, min(1, (Self.length - time) / 0.7))
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(turn + spin * time))
                    layer.fill(Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: 1.5), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) {
            run = trigger
            started = .now
            let mine = trigger
            Task {
                try? await Task.sleep(for: .seconds(Self.length + 0.1))
                if run == mine { started = nil }
            }
        }
    }
}

/// Numbers that look random but come out the same for the same seed, so the paper doesn't jump between frames.
private struct Dice {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next(_ range: ClosedRange<Double>) -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let unit = Double(state >> 33) / Double(1 << 31)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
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
        .frame(maxWidth: 460, alignment: .leading)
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
