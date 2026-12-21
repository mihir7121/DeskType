import SwiftUI

@main
struct DeskTypeApp: App {
    @StateObject private var session = Session()
    var body: some Scene {
        Window("DeskType", id: "main") {
            Workspace(model: session)
                .frame(minWidth: 920, minHeight: 675)
                .preferredColorScheme(.dark)
                .onAppear { session.refresh() }
                .onDisappear { if session.active { session.stop() } }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 820)
    }
}

private let mint = Color(red: 0.52, green: 0.95, blue: 0.78)
private let ink = Color(red: 0.065, green: 0.075, blue: 0.085)

struct Workspace: View {
    @ObservedObject var model: Session

    var body: some View {
        VStack(spacing: 15) {
            HStack(spacing: 12) {
                Image(systemName: "hand.tap.fill").font(.title2).foregroundStyle(mint)
                Text("DeskType").font(.system(size: 21, weight: .semibold))
                Spacer()
                if model.active {
                    Label(model.mode == .starting ? "Connecting…" : "\(model.count) fingertips",
                          systemImage: "viewfinder")
                        .monospacedDigit().foregroundStyle(.secondary)
                    Button("Stop camera", systemImage: "video.slash") { model.stop() }
                } else {
                    Picker("Camera", selection: $model.selection) {
                        if model.devices.isEmpty { Text("Default camera").tag("") }
                        ForEach(model.devices, id: \.uniqueID) { device in
                            Text(device.localizedName).tag(device.uniqueID)
                        }
                    }.labelsHidden().frame(maxWidth: 225)
                    Button("Refresh cameras", systemImage: "arrow.clockwise") { model.refresh() }
                        .labelStyle(.iconOnly).help("Refresh cameras")
                    Toggle("Rotate 180°", isOn: $model.rotate)
                    Button("Start camera", systemImage: "video.fill") { model.start() }
                        .buttonStyle(.borderedProminent).tint(mint).foregroundStyle(ink)
                }
            }
            .controlSize(.large)
            if let message = model.message {
                HStack {
                    Text(message).foregroundStyle(.orange)
                    Spacer()
                    Button("Dismiss") { model.message = nil }
                }
            }
            Stage(model: model)
                .aspectRatio(model.size.width / model.size.height, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 14) {
                if model.ready {
                    Button(model.mode == .typing ? "Pause" : "Resume",
                           systemImage: model.mode == .typing ? "pause.fill" : "play.fill") {
                        model.togglePause()
                    }
                    Button("Recalibrate") { model.calibrate() }
                    Toggle("Guides", isOn: $model.guides)
                    Slider(value: $model.sensitivity, in: 0...1) { Text("Sensitivity") }
                        .frame(width: 190)
                    Toggle("Auto-space", isOn: $model.autoSpace)
                        .help("Add a space after a 0.85 second pause in camera typing")
                } else if model.mode == .setup || model.mode == .calibrating {
                    Button(model.mode == .setup ? "Calibrate" : "Restart calibration") { model.calibrate() }
                        .buttonStyle(.borderedProminent)
                    if model.mode == .calibrating {
                        ProgressView(value: model.progress).frame(width: 80)
                    }
                    Text("Hold ASDF and JKL⌫ still, fingers spread. Leave three key widths between F and J.")
                        .font(.callout)
                } else if model.mode == .practice {
                    Label("Click the keys to practice, or start an overhead camera to type on your desk.",
                          systemImage: "cursorarrow.click").foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                    Text("Waiting for the camera…")
                }
                Spacer()
                Toggle("Autocorrect", isOn: $model.typing.autocorrect)
            }
            .frame(height: 30)
            Divider()
            HStack(spacing: 12) {
                Text("\(model.typing.text.count) characters").monospacedDigit().foregroundStyle(.secondary)
                if model.typing.canUndo {
                    Button("Undo correction", systemImage: "arrow.uturn.backward") {
                        model.typing.undo()
                        model.copied = false
                    }
                }
                Spacer()
                Button("Space", systemImage: "space") { model.press("space") }
                    .keyboardShortcut(.space, modifiers: [])
                    .help("Tap either thumb, click here or press the spacebar")
                Group {
                    Button("Clear") { model.typing.clear(); model.copied = false }
                    Button("Delete", systemImage: "delete.left") { model.press("⌫") }
                    Button(model.copied ? "Copied" : "Copy text", systemImage: model.copied ? "checkmark" : "doc.on.doc") {
                        model.copy()
                    }.keyboardShortcut("c", modifiers: .command)
                }.disabled(model.typing.text.isEmpty)
            }
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 20)
        .background(ink)
        .tint(mint)
    }
}

struct Stage: View {
    @ObservedObject var model: Session

    private var title: String {
        switch model.mode {
        case .practice: return "Practice"
        case .starting: return "Connecting"
        case .setup: return "Position your hands"
        case .calibrating: return "Hold still"
        case .typing: return "Live"
        case .paused: return "Paused"
        }
    }

    var body: some View {
        GeometryReader { area in
            let scale = area.size.width / model.size.width
            ZStack(alignment: .topLeading) {
                if let frame = model.frame {
                    Image(decorative: frame.image, scale: 1).resizable()
                } else {
                    RadialGradient(colors: [Color(red: 0.13, green: 0.24, blue: 0.24),
                                            Color(red: 0.07, green: 0.11, blue: 0.13)],
                                   center: .bottom, startRadius: 0, endRadius: area.size.width * 0.8)
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.67), location: 0),
                                       .init(color: .clear, location: 0.48)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Circle().fill(model.mode == .paused ? Color.orange : mint).frame(width: 7, height: 7)
                        Text(title.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(1.5)
                        if model.ready && model.guides {
                            Text(model.autoSpace ? "Pause briefly for Space" : "Tap either thumb for Space").font(.callout)
                                .foregroundStyle(.white.opacity(0.85)).padding(.leading, 8)
                        }
                        if model.flash == "space" {
                            Text("Space").font(.callout.bold()).foregroundStyle(ink)
                                .padding(.horizontal, 8).background(mint, in: Capsule())
                        }
                    }
                    transcript(width: area.size.width)
                }
                .padding(.horizontal, area.size.width * 0.065).padding(.top, area.size.height * 0.055)
                if model.mode == .practice || (model.ready && model.guides) {
                    KeyGuides(layout: model.keyboard, scale: scale, practice: model.mode == .practice,
                              flash: model.flash, press: model.press)
                        .equatable()
                }
                if model.guides, let frame = model.frame {
                    Canvas { context, _ in
                        for hand in frame.hands {
                            for p in hand.tips.values {
                                let dot = Path(ellipseIn: CGRect(x: p.x * scale - 6, y: p.y * scale - 6,
                                                               width: 12, height: 12))
                                context.fill(dot, with: .color(mint))
                                context.stroke(dot, with: .color(.black.opacity(0.6)), lineWidth: 1.5)
                            }
                        }
                    }.allowsHitTesting(false)
                }
            }
            .frame(width: area.size.width, height: area.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.12)))
        }
    }

    private func transcript(width: CGFloat) -> some View {
        let placeholder = model.active ? "Rest both hands on the desk" : "Try typing here"
        let empty = model.typing.text.isEmpty
        let hint = model.ready ? "Tap a key to begin" : placeholder
        return (Text(empty ? hint : model.typing.text).foregroundColor(.white.opacity(empty ? 0.65 : 1))
                + Text("▏").foregroundColor(mint))
            .font(.system(size: width * 0.036, weight: .medium))
            .lineLimit(3).truncationMode(.head)
            .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
            .textSelection(.enabled)
    }

}

// Frame updates change the video and dots, but the keycaps only need to
// redraw when the layout, size, mode or highlighted key changes.
private struct KeyGuides: View, Equatable {
    let layout: Keyboard
    let scale: CGFloat
    let practice: Bool
    let flash: String
    let press: (String) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layout == rhs.layout && lhs.scale == rhs.scale &&
            lhs.practice == rhs.practice && lhs.flash == rhs.flash
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.keys) { key in keyView(key) }
        }
    }

    private func keyView(_ key: Key) -> some View {
        let lit = flash == key.id
        let height = key.height * scale
        let clickable = practice || key.id == "space"
        return Button {
            if clickable { press(key.id) }
        } label: {
            Text(key.id)
                .font(.system(size: height * (key.id == "space" ? 0.22 : 0.32), weight: .medium, design: .rounded))
                .foregroundStyle(lit ? ink : .white)
                .frame(width: (key.width - 0.1 * key.height) * scale, height: height * 0.9)
                .background(lit ? mint : (practice ? .white.opacity(0.085) : .black.opacity(0.23)),
                            in: RoundedRectangle(cornerRadius: height * 0.19))
                .overlay(RoundedRectangle(cornerRadius: height * 0.19).stroke(.white.opacity(practice ? 0.18 : 0.5)))
                .overlay(alignment: .bottom) {
                    if key.id == "F" || key.id == "J" {
                        Capsule().fill(mint).frame(width: height * 0.24, height: 2).padding(.bottom, height * 0.13)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).allowsHitTesting(clickable)
        .position(x: key.center.x * scale, y: key.center.y * scale)
    }
}
