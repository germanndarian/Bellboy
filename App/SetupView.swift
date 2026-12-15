import AppKit
import BellboyCore
import SwiftUI

/// The setup window: one thing per screen, one main button, always in the same place.
struct SetupView: View {
    @Bindable var model: SetupModel
    static let size = CGSize(width: 600, height: 620)

    var body: some View {
        // Read once a second, so a step ticks itself off when it was allowed in another window.
        let _ = model.tick
        VStack(spacing: 0) {
            page
                .padding(.horizontal, 48)
                .padding(.top, 40)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            dots.padding(.bottom, 14)
            Divider()
            bottomBar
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

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 22) {
            SetupHeader(title: "Welcome to Bellboy",
                        text: "Four small tools in one menu bar icon. Switch on the ones you want. You can change this any time.") {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
            }
            VStack(spacing: 0) {
                ForEach(Array(model.modules.enumerated()), id: \.element.info.id) { position, module in
                    if position > 0 { Divider().padding(.leading, 56) }
                    PartRow(info: module.info, isOn: Binding(get: { model.isOn(module) }, set: { model.set(module, on: $0) }))
                }
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: A part's step

    private func stepPage(_ step: SetupStep) -> some View {
        let done = step.button != nil && model.isDone(step)
        let waiting = model.isWaiting(step)
        let lines = step.instructions()
        return VStack(spacing: 20) {
            SetupHeader(title: step.title, text: step.explanation) {
                SetupTile(symbol: step.symbol, color: step.color, size: 64)
            }
            if let picture = step.picture {
                picture
                    .padding(.vertical, 14)
                    .padding(.horizontal, 20)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            }
            if done {
                if let view = step.doneView { view }
                Label("Done", systemImage: "checkmark.circle.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.top, step.doneView == nil ? 6 : 0)
            } else {
                if !lines.isEmpty {
                    InstructionList(heading: waiting ? "Now do this" : "What happens next", lines: lines,
                                    footer: "This window notices by itself and comes back.")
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
    }

    // MARK: The last screen

    private var finish: some View {
        VStack(spacing: 22) {
            SetupHeader(title: "You're all set",
                        text: "Bellboy lives in your menu bar, at the top right of your screen. Click its icon whenever you need it.") {
                SetupTile(symbol: "checkmark", color: .green, size: 64)
            }
            MenuBarPicture()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open Bellboy when I log in")
                    Text("So it's there after every restart.").font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("Open Bellboy when I log in", isOn: $model.openAtLogin).labelsHidden().toggleStyle(.switch)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
            .contentShape(.rect)
            .onTapGesture { model.openAtLogin.toggle() }
        }
    }

    // MARK: Buttons

    /// Where you are. Above the buttons, so a long button never runs into it.
    @ViewBuilder private var dots: some View {
        if model.pages.count > 1 {
            HStack(spacing: 7) {
                ForEach(Array(model.pages.enumerated()), id: \.element.id) { position, _ in
                    Circle().fill(position == model.index ? Color.primary.opacity(0.75) : Color.primary.opacity(0.18)).frame(width: 6, height: 6)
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
                .keyboardShortcut(.defaultAction)
                .disabled(model.busy)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .frame(height: 64)
    }
}

// MARK: - Pieces

/// The top of every screen: a picture, a short title and one or two sentences.
private struct SetupHeader<Icon: View>: View {
    let title: String
    let text: String
    @ViewBuilder var icon: Icon

    var body: some View {
        VStack(spacing: 12) {
            icon
            Text(title)
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460)
        }
    }
}

struct SetupTile: View {
    let symbol: String
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// One part on the first screen. The whole row flips the switch, so it's hard to miss.
private struct PartRow: View {
    let info: ModuleInfo
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            SetupTile(symbol: info.symbol, color: info.color, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(info.name).fontWeight(.semibold)
                    Text(info.role).foregroundStyle(.secondary)
                }
                Text(info.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(info.name, isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .onTapGesture { isOn.toggle() }
    }
}

/// Numbered lines for something you finish in a window macOS opens.
struct InstructionList: View {
    let heading: String
    let lines: [String]
    var footer: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { position, line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(position + 1)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.accentColor, in: .circle)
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

/// A drawing of the menu bar with Bellboy's icon pointed out.
private struct MenuBarPicture: View {
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 16) {
                Image(nsImage: StatusIcon.image(.awake)).renderingMode(.template)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.22), in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: 1.5))
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("9:41").font(.system(size: 13, weight: .medium))
            }
            .font(.system(size: 15))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 10))
            HStack(spacing: 4) {
                Image(systemName: "arrow.up")
                Text("This is Bellboy")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: 190, alignment: .leading)
            .padding(.leading, 24)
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
