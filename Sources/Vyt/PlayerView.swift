import AVKit
import SwiftUI
import Client

/// The watch page's video: the shared player with the app's own controls, or why it can't play.
struct PlayerSurface: View {
    let item: Item
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Color.black
            if model.nowPlaying?.id == item.id, let player = model.player {
                // Always in place, even while the video shows elsewhere: Picture in Picture runs from this layer.
                VideoLayer(player: player, model: model, runsPictureInPicture: true)
                if model.isPictureInPictureActive {
                    elsewhere("Playing in Picture in Picture", "pip") { model.pictureInPicture?.stopPictureInPicture() }
                } else if model.miniPlayerOpen {
                    elsewhere("Playing in the Mini Player", "rectangle.on.rectangle", action: nil)
                } else {
                    PlayerControls()
                }
            } else if model.nowPlaying?.id == item.id, let error = model.playError {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Theme.secondary)
                    Text(error).multilineTextAlignment(.center)
                    if !model.isSignedIn { SignInButton() }
                }
                .padding()
            } else {
                AsyncImage(url: item.thumbnail) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: {
                    Color.black
                }
                .blur(radius: 20)
                .opacity(0.5)
                ProgressView().controlSize(.large)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 18))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
    }

    private func elsewhere(_ text: String, _ icon: String, action: (() -> Void)?) -> some View {
        ZStack {
            Color.black.opacity(0.85)
            VStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 34, weight: .light))
                Text(text).font(.system(size: 14, weight: .medium))
                if let action {
                    Button("Bring It Back", action: action).buttonStyle(PillButtonStyle(kind: .quiet))
                }
            }
            .foregroundStyle(Theme.secondary)
        }
    }
}

/// The video alone, filling the window while `videoFullScreen` is on. Esc leaves.
struct FullScreenPlayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Color.black
            if let player = model.player {
                VideoLayer(player: player, model: model)
                PlayerControls()
            }
        }
        .ignoresSafeArea()
        .background {
            Button("Exit Full Screen") { model.setVideoFullScreen(false) }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}

struct MiniPlayerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Color.black
            if let player = model.player {
                VideoLayer(player: player, model: model)
                PlayerControls(compact: true)
            } else {
                Text("Nothing playing").foregroundStyle(Theme.secondary)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .frame(minWidth: 320, minHeight: 180)
        .ignoresSafeArea()
        .navigationTitle(model.nowPlaying?.title ?? "Mini Player")
        .playerKeys()
        .onAppear { model.miniPlayerOpen = true }
        .onDisappear { model.miniPlayerOpen = false }
    }
}

// MARK: - Controls

/// Glass controls over the video, as the TV app has them: they show while the pointer moves and fade
/// 2.5 seconds after it stops (never while paused). Click the video to play or pause, double-click for full screen.
struct PlayerControls: View {
    /// The mini player's: no full screen and no Picture in Picture.
    var compact = false
    @Environment(AppModel.self) private var model
    @State private var visible = true
    @State private var hide: Task<Void, Never>?
    @State private var scrubbing: Double?
    @AppStorage(Pref.controlsHideDelay) private var hideDelay = 2.5
    @AppStorage(Pref.showQualityButton) private var showsQuality = true
    @AppStorage(Pref.showAirPlayButton) private var showsAirPlay = true
    @AppStorage(Pref.showPictureInPictureButton) private var showsPictureInPicture = true
    @AppStorage(Pref.showSpeedButton) private var showsSpeed = true

    private var shown: Bool { visible || !model.isPlaying || scrubbing != nil }
    private var isLive: Bool { model.duration.isInfinite || model.nowPlaying?.isLive == true }

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(.rect)
                .onTapGesture(count: 2) { if !compact { model.setVideoFullScreen(!model.videoFullScreen) } }
                .onTapGesture { model.togglePlay() }
            if !model.isPlaying {
                Button { model.togglePlay() } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: compact ? 20 : 30, weight: .semibold))
                        .frame(width: compact ? 52 : 76, height: compact ? 52 : 76)
                        .glass(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play")
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            VStack {
                Spacer()
                bar
            }
            .opacity(shown ? 1 : 0)
        }
        .animation(.easeOut(duration: 0.25), value: shown)
        .animation(.spring(duration: 0.3), value: model.isPlaying)
        .onContinuousHover { phase in
            if case .active = phase { reveal() } else { visible = false }
        }
        .onAppear { reveal() }
        .onChange(of: model.playerKeyPresses) { reveal() }
    }

    private var bar: some View {
        VStack(spacing: compact ? 6 : 10) {
            if !isLive { scrubber }
            // A narrow player drops the volume slider, then the time, rather than squeezing them: a squeezed
            // time wrapped a character a line, and the row (and its glass) grew as tall as the video.
            ViewThatFits(in: .horizontal) {
                row(time: true, slider: true)
                row(time: true, slider: false)
                row(time: false, slider: false)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, compact ? 12 : 18)
        .padding(.vertical, compact ? 8 : 12)
        .glass(in: .rect(cornerRadius: compact ? 16 : 22))
        .padding(compact ? 8 : 14)
    }

    private func row(time: Bool, slider: Bool) -> some View {
            HStack(spacing: compact ? 12 : 18) {
                control(model.isPlaying ? "Pause" : "Play", model.isPlaying ? "pause.fill" : "play.fill") {
                    model.togglePlay()
                }
                if !isLive {
                    control("Back 10 Seconds", "gobackward.10") { model.skip(by: -10) }
                    control("Forward 10 Seconds", "goforward.10") { model.skip(by: 10) }
                }
                if isLive {
                    Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.live, in: .capsule)
                } else if !compact, time {
                    Text("\(Self.clock(scrubbing ?? model.currentTime)) / \(Self.clock(model.duration))")
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: 0)
                volumeControl(slider: slider)
                if !compact {
                    if showsSpeed, !isLive { SpeedMenu() }
                    if showsQuality, model.qualities.count > 1 { QualityMenu() }
                    if showsAirPlay, let player = model.player {
                        AirPlayButton(player: player).frame(width: 26, height: 26).help("AirPlay")
                    }
                    if showsPictureInPicture, AVPictureInPictureController.isPictureInPictureSupported() {
                        control("Picture in Picture", model.isPictureInPictureActive ? "pip.exit" : "pip.enter") {
                            model.togglePictureInPicture()
                        }
                    }
                    control(model.videoFullScreen ? "Exit Full Screen" : "Full Screen",
                            model.videoFullScreen ? "arrow.down.right.and.arrow.up.left"
                                : "arrow.up.left.and.arrow.down.right") {
                        model.setVideoFullScreen(!model.videoFullScreen)
                    }
                }
            }
    }

    private var scrubber: some View {
        GeometryReader { geometry in
            let total = model.duration.isFinite && model.duration > 0 ? model.duration : 1
            let progress = min(max((scrubbing ?? model.currentTime) / total, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white).frame(width: geometry.size.width * progress)
                Circle().fill(.white)
                    .frame(width: 12, height: 12)
                    .offset(x: geometry.size.width * progress - 6)
                    .opacity(scrubbing != nil ? 1 : 0)
            }
            .frame(height: scrubbing != nil ? 6 : 4)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { scrubbing = min(max($0.location.x / geometry.size.width, 0), 1) * total }
                .onEnded { _ in
                    if let scrubbing { model.seek(to: scrubbing) }
                    scrubbing = nil
                })
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(Self.clock(model.currentTime)) of \(Self.clock(model.duration))")
        .accessibilityAdjustableAction { direction in
            model.skip(by: direction == .increment ? 10 : -10)
        }
    }

    private func volumeControl(slider: Bool) -> some View {
        HStack(spacing: 6) {
            control(model.isMuted ? "Unmute" : "Mute",
                    model.isMuted || model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                model.isMuted.toggle()
            }
            if !compact, slider {
                Slider(value: Binding(get: { Double(model.volume) }, set: {
                    model.volume = Float($0)
                    if model.isMuted, $0 > 0 { model.isMuted = false }
                }), in: 0...1)
                .controlSize(.mini)
                .tint(.white)
                .frame(width: 80)
                .accessibilityLabel("Volume")
            }
        }
    }

    private func control(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: compact ? 14 : 17, weight: .semibold))
                .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func reveal() {
        visible = true
        hide?.cancel()
        hide = Task {
            try? await Task.sleep(for: .seconds(hideDelay))
            if !Task.isCancelled { visible = false }
        }
    }

    /// "3:17", "1:05:32"; "--:--" until the length is known.
    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds)
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// The speed menu, 0.25× to 2×: its button shows the speed, a hare once it's faster than normal.
struct SpeedMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Menu {
            Picker("Speed", selection: $model.speed) {
                ForEach(AppModel.speeds.reversed(), id: \.self) { speed in
                    Text(speed == 1 ? "Normal" : Self.name(speed)).tag(speed)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: model.speed > 1 ? "hare.fill" : model.speed < 1 ? "tortoise.fill" : "speedometer")
                    .font(.system(size: 11, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(Self.name(model.speed)).font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(model.speed == 1 ? .clear : .white.opacity(0.18), in: .capsule)
            .glass(in: Capsule(), interactive: true)
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Playback speed")
        .accessibilityLabel("Playback speed")
        .accessibilityValue(Self.name(model.speed))
    }

    /// "1×", "1.25×", "0.5×".
    static func name(_ speed: Float) -> String {
        Double(speed).formatted(.number.precision(.fractionLength(0...2))) + "×"
    }
}

/// The quality menu: Auto, or the most the stream may use. Its button says what plays now.
struct QualityMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Menu {
            Picker("Quality", selection: $model.quality) {
                Text(model.playingHeight.map { "Auto (\(Self.name($0)))" } ?? "Auto").tag(Int?.none)
                ForEach(model.qualities, id: \.self) { height in
                    Text(Self.name(height) + (height >= 720 ? "  HD" : "")).tag(Int?.some(height))
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "gearshape.fill").font(.system(size: 11, weight: .semibold))
                Text(model.quality.map(Self.name) ?? model.playingHeight.map(Self.name) ?? "Auto")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                if model.quality == nil {
                    Text("AUTO").font(.system(size: 8, weight: .heavy)).opacity(0.7)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .glass(in: Capsule(), interactive: true)
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Quality")
        .accessibilityLabel("Quality")
    }

    /// "1080p", "4K"; the common names for 2160 and 4320.
    static func name(_ height: Int) -> String {
        switch height {
        case 2160...: height >= 4320 ? "8K" : "4K"
        default: "\(height)p"
        }
    }
}

// MARK: - Video layer and AirPlay

/// An `AVPlayerLayer`, with no controls of its own. The watch page's runs Picture in Picture: AVPlayerView's
/// button for it hides behind its "More Controls" menu, and it has no API to start it.
struct VideoLayer: NSViewRepresentable {
    let player: AVPlayer
    let model: AppModel
    var runsPictureInPicture = false

    func makeNSView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.player = player
        if runsPictureInPicture, let controller = AVPictureInPictureController(playerLayer: view.playerLayer) {
            controller.delegate = context.coordinator
            context.coordinator.controller = controller
            model.pictureInPicture = controller
        }
        return view
    }

    func updateNSView(_ view: LayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    static func dismantleNSView(_ view: LayerView, coordinator: Coordinator) {
        // Picture in Picture outlives the page it started from; otherwise the controller goes with its layer.
        if let controller = coordinator.controller, !controller.isPictureInPictureActive,
           coordinator.model.pictureInPicture === controller {
            coordinator.model.pictureInPicture = nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
        let model: AppModel
        var controller: AVPictureInPictureController?
        init(model: AppModel) { self.model = model }

        func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
            model.pictureInPicture = controller
            model.pictureInPictureDelegate = self
            model.isPictureInPictureActive = true
        }

        func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
            guard model.pictureInPicture === controller else { return }  // an old one, already replaced
            model.isPictureInPictureActive = false
            model.pictureInPictureDelegate = nil
        }

        func pictureInPictureController(
            _ controller: AVPictureInPictureController,
            restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
        ) {
            completionHandler(true)
        }
    }

    final class LayerView: NSView {
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }  // makeBackingLayer makes it one

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            playerLayer.videoGravity = .resizeAspect
        }

        required init?(coder: NSCoder) { nil }

        override func makeBackingLayer() -> CALayer { AVPlayerLayer() }
    }
}

struct AirPlayButton: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(.white, for: .normal)
        picker.setRoutePickerButtonColor(.white, for: .active)
        picker.player = player
        return picker
    }

    func updateNSView(_ picker: AVRoutePickerView, context: Context) {
        if picker.player !== player { picker.player = player }
    }
}

// MARK: - Up next

/// Over the finished video: the next one, a ring that fills for 5 seconds, then it plays.
struct UpNextOverlay: View {
    let next: Item
    var seconds = 5
    let play: () -> Void
    let cancel: () -> Void
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            AsyncImage(url: next.thumbnail) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.black }
                .blur(radius: 30)
                .overlay(Color.black.opacity(0.55))
            VStack(spacing: 16) {
                Text("UP NEXT")
                    .font(.system(size: 12, weight: .semibold))
                    .kerning(1.2)
                    .foregroundStyle(Theme.secondary)
                Button(action: play) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.2), lineWidth: 4)
                        Circle().trim(from: 0, to: progress)
                            .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "play.fill").font(.system(size: 26, weight: .semibold))
                    }
                    .frame(width: 76, height: 76)
                    .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play now")
                Text(next.title)
                    .font(.system(size: 18, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 460)
                Text([next.channel, next.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundStyle(Theme.secondary)
                Button("Cancel", action: cancel).buttonStyle(PillButtonStyle(kind: .quiet))
            }
            .foregroundStyle(.white)
            .padding()
        }
        .clipShape(.rect(cornerRadius: 18))
        .onAppear { withAnimation(.linear(duration: Double(seconds))) { progress = 1 } }
        .task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { play() }
        }
    }
}
