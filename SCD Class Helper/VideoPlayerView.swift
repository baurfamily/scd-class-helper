import SwiftUI
import WebKit
import Combine
import YouTubePlayerKit

// MARK: - Controllers

/// Drives a video hosted by a web player, exposing only the state our own controls need.
@MainActor @Observable
class VideoPlaybackController {
    static let rates: [Double] = [0.5, 0.75, 1, 1.25, 1.5]

    var isReady = false
    var isPlaying = false
    var currentTime: Double = 0
    var duration: Double = 0
    var rate: Double = 1
    var errorMessage: String?

    func play() async {}
    func pause() async {}
    func seek(to seconds: Double) async {}
    func setRate(_ rate: Double) async {}

    /// Keeps the observable state in sync with the player until cancelled.
    func run() async {}

    func togglePlayback() async {
        if isPlaying { await pause() } else { await play() }
    }

    func skip(by seconds: Double) async {
        await seek(to: min(max(currentTime + seconds, 0), duration > 0 ? duration : .infinity))
    }

    static func make(for url: URL) -> VideoPlaybackController? {
        if url.host()?.contains("vimeo.com") == true {
            return VimeoPlaybackController(url: url)
        }
        return YouTubePlaybackController(url: url)
    }
}

@MainActor
final class YouTubePlaybackController: VideoPlaybackController {
    let player: YouTubePlayer

    init?(url: URL) {
        guard let source = YouTubePlayer.Source(url: url) else { return nil }
        player = YouTubePlayer(
            source: source,
            parameters: .init(
                autoPlay: true,
                showControls: false,
                showFullscreenButton: false,
                keyboardControlsDisabled: true,
                restrictRelatedVideosToSameChannel: true
            ),
            configuration: .init(allowsPictureInPictureMediaPlayback: true)
        )
    }

    override func play() async { try? await player.play() }
    override func pause() async { try? await player.pause() }
    override func seek(to seconds: Double) async {
        currentTime = seconds
        try? await player.seek(to: .init(value: seconds, unit: .seconds))
    }
    override func setRate(_ rate: Double) async {
        self.rate = rate
        try? await player.set(playbackRate: .init(value: rate))
    }

    override func run() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in await self.observeState() }
            group.addTask { @MainActor in await self.poll() }
        }
    }

    private func observeState() async {
        for await state in player.statePublisher.values {
            switch state {
            case .ready: isReady = true
            case .error: errorMessage = "This video can’t be played in the app."
            case .idle: break
            }
        }
    }

    private func poll() async {
        while !Task.isCancelled {
            if isReady {
                if let state = try? await player.getPlaybackState() {
                    isPlaying = state == .playing || state == .buffering
                }
                if let time = try? await player.getCurrentTime() {
                    currentTime = time.converted(to: .seconds).value
                }
                if duration == 0, let length = try? await player.getDuration() {
                    duration = length.converted(to: .seconds).value
                }
                if let current = try? await player.getPlaybackRate() { rate = current.value }
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }
}

/// Vimeo has no native SDK, so we host its embed in a chromeless page and drive it with Player.js.
@MainActor
final class VimeoPlaybackController: VideoPlaybackController {
    let page = WebPage()
    private let html: String

    init?(url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let id = parts.first(where: { $0.allSatisfy(\.isNumber) }) else { return nil }
        // Unlisted videos carry a privacy hash after the id.
        let hash = parts.drop { $0 != id }.dropFirst().first
        var embed = "https://player.vimeo.com/video/\(id)?controls=0&title=0&byline=0&portrait=0&dnt=1&playsinline=1&autoplay=1"
        if let hash { embed += "&h=\(hash)" }
        html = """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
        iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style>
        <script src="https://player.vimeo.com/api/player.js"></script></head>
        <body><iframe id="v" src="\(embed)" allow="autoplay; fullscreen; picture-in-picture"></iframe>
        <script>
        window.S = {ready:false, playing:false, time:0, duration:0, rate:1, error:null};
        window.p = new Vimeo.Player(document.getElementById('v'));
        p.ready().then(function(){ S.ready = true; p.getDuration().then(function(d){ S.duration = d; }); });
        p.on('play', function(){ S.playing = true; });
        p.on('pause', function(){ S.playing = false; });
        p.on('ended', function(){ S.playing = false; });
        p.on('timeupdate', function(d){ S.time = d.seconds; S.duration = d.duration; });
        p.on('playbackratechange', function(d){ S.rate = d.playbackRate; });
        p.on('error', function(e){ S.error = e.message || 'error'; });
        </script></body></html>
        """
    }

    override func play() async { _ = try? await page.callJavaScript("await window.p.play()") }
    override func pause() async { _ = try? await page.callJavaScript("await window.p.pause()") }
    override func seek(to seconds: Double) async {
        currentTime = seconds
        _ = try? await page.callJavaScript("await window.p.setCurrentTime(t)", arguments: ["t": seconds])
    }
    override func setRate(_ rate: Double) async {
        self.rate = rate
        _ = try? await page.callJavaScript("await window.p.setPlaybackRate(r)", arguments: ["r": rate])
    }

    override func run() async {
        guard let baseURL = URL(string: "https://vimeo.com") else { return }
        do {
            for try await _ in page.load(html: html, baseURL: baseURL) {}
        } catch {
            errorMessage = "This video can’t be played in the app."
            return
        }
        while !Task.isCancelled {
            if let json = try? await page.callJavaScript("return JSON.stringify(window.S)") as? String,
               let data = json.data(using: .utf8),
               let state = try? JSONDecoder().decode(State.self, from: data) {
                isReady = state.ready
                isPlaying = state.playing
                currentTime = state.time
                duration = state.duration
                rate = state.rate
                if state.error != nil { errorMessage = "This video can’t be played in the app." }
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    private struct State: Decodable {
        let ready: Bool
        let playing: Bool
        let time: Double
        let duration: Double
        let rate: Double
        let error: String?
    }
}

// MARK: - View

/// Shows only the video, with our own play/pause, scrub, speed and full screen controls.
struct VideoPlayerView: View {
    /// All of the dance's videos, so the player can step between them.
    let videos: [DanceDetail.Video]
    @State private var video: DanceDetail.Video

    init(videos: [DanceDetail.Video], selected: DanceDetail.Video) {
        self.videos = videos
        _video = State(initialValue: selected)
    }

    private var videoIndex: Int? { videos.firstIndex { $0.id == video.id } }

    @State private var controller: VideoPlaybackController?
    @State private var controlsVisible = true
    @State private var isFullscreen = false
    @State private var scrubTime: Double?
    @State private var hideTask: Task<Void, Never>?
    /// A foldable is partly open and the window is portrait: video above, the other videos below the hinge.
    @State private var isHalfOpen = false
    @State private var windowIsLandscape = false

    private var showsVideoList: Bool { isHalfOpen && !windowIsLandscape && videos.count > 1 }

    var body: some View {
        VStack(spacing: 0) {
            playerPage
            if showsVideoList { videoList }
        }
        .modifier(HingeObserver(isHalfOpen: $isHalfOpen))
    }

    private var videoList: some View {
        List(videos) { item in
            Button {
                if item.id != video.id { show(item) }
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.title.isEmpty ? "Video" : item.title).font(.body)
                        if !item.credit.isEmpty {
                            Text(item.credit).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if item.id == video.id {
                        Image(systemName: "play.fill").foregroundStyle(.tint)
                    }
                }
            }
            .buttonStyle(.plain)
            .listRowBackground(item.id == video.id ? Color.accentColor.opacity(0.15) : nil)
        }
        .frame(maxHeight: .infinity)
    }

    private var playerPage: some View {
        ZStack {
            Color.black
            if let controller {
                surface(for: controller)
                    .id(video.id)
                    .allowsHitTesting(false)
                    .opacity(controller.isReady ? 1 : 0)
                if !controller.isReady && controller.errorMessage == nil {
                    ProgressView().tint(.white)
                }
                if let message = controller.errorMessage {
                    unavailable(message)
                } else {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture { toggleControls() }
                    if controlsVisible && controller.isReady {
                        VStack {
                            Spacer()
                            controls(for: controller)
                        }
                        .transition(.opacity)
                    }
                }
            } else {
                unavailable("This video can’t be played in the app.")
            }
        }
        .ignoresSafeArea(isFullscreen ? .all : [])
        .navigationTitle(video.title.isEmpty ? "Video" : video.title)
        .navigationSubtitle(videoIndex.map { videos.count > 1 ? "Video \($0 + 1) of \(videos.count)" : "" } ?? "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(isFullscreen ? .hidden : .automatic, for: .navigationBar)
        .toolbarVisibility(isFullscreen ? .hidden : .automatic, for: .tabBar)
        .statusBarHidden(isFullscreen)
        #endif
        .toolbar {
            if videos.count > 1, let index = videoIndex {
                ToolbarItemGroup {
                    Button("Previous Video", systemImage: "chevron.left") { show(videos[index - 1]) }
                        .disabled(index == 0)
                    Button("Next Video", systemImage: "chevron.right") { show(videos[index + 1]) }
                        .disabled(index == videos.count - 1)
                }
            }
            ToolbarItem {
                Link(destination: video.url) {
                    Label("Open in Browser", systemImage: "arrow.up.right.square")
                }
            }
        }
        .task(id: video.id) {
            // `show(_:)` has already made the controller for a video picked while playing.
            let controller = self.controller ?? VideoPlaybackController.make(for: video.url)
            self.controller = controller
            await controller?.run()
        }
        .onChange(of: controller?.isPlaying) { scheduleHide() }
        #if os(iOS)
        // Follow the window's shape (not this view's, which shares space with the sidebar on iPad).
        .onGeometryChange(for: Bool.self) { _ in Self.windowIsLandscape } action: { landscape in
            windowIsLandscape = landscape
            setFullscreen(landscape)
        }
        #endif
        .onDisappear {
            hideTask?.cancel()
            if isFullscreen { setFullscreen(false) }
            if let controller { Task { await controller.pause() } }
        }
        .animation(.default, value: controlsVisible)
    }

    @ViewBuilder
    private func surface(for controller: VideoPlaybackController) -> some View {
        if let controller = controller as? YouTubePlaybackController {
            YouTubePlayerView(controller.player)
        } else if let controller = controller as? VimeoPlaybackController {
            WebView(controller.page)
        }
    }

    private func unavailable(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Video Unavailable", systemImage: "play.slash")
        } description: {
            Text(message)
        } actions: {
            Link("Open in Browser", destination: video.url)
        }
        .foregroundStyle(.white)
    }

    private func controls(for controller: VideoPlaybackController) -> some View {
        VStack(spacing: 8) {
            Slider(
                value: Binding(
                    get: { scrubTime ?? controller.currentTime },
                    set: { scrubTime = $0 }
                ),
                in: 0...max(controller.duration, 1)
            ) { editing in
                if !editing, let time = scrubTime {
                    Task {
                        await controller.seek(to: time)
                        scrubTime = nil
                    }
                }
                scheduleHide()
            }
            HStack(spacing: 20) {
                Text(Self.format(scrubTime ?? controller.currentTime))
                Spacer()
                Button("Back 10 seconds", systemImage: "gobackward.10") {
                    Task { await controller.skip(by: -10) }
                }
                Button(controller.isPlaying ? "Pause" : "Play", systemImage: controller.isPlaying ? "pause.fill" : "play.fill") {
                    Task { await controller.togglePlayback() }
                }
                .font(.title)
                Button("Forward 10 seconds", systemImage: "goforward.10") {
                    Task { await controller.skip(by: 10) }
                }
                Spacer()
                Menu {
                    ForEach(VideoPlaybackController.rates, id: \.self) { rate in
                        Button {
                            Task { await controller.setRate(rate) }
                        } label: {
                            if rate == controller.rate {
                                Label(Self.format(rate: rate), systemImage: "checkmark")
                            } else {
                                Text(Self.format(rate: rate))
                            }
                        }
                    }
                } label: {
                    Text(Self.format(rate: controller.rate)).monospacedDigit()
                }
                .fixedSize()
                Button(isFullscreen ? "Exit Full Screen" : "Full Screen",
                       systemImage: isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                    setFullscreen(!isFullscreen)
                }
                Text("-" + Self.format(max(controller.duration - (scrubTime ?? controller.currentTime), 0)))
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding()
        .background(.black.opacity(0.55))
    }

    private func show(_ next: DanceDetail.Video) {
        let old = controller
        controller = VideoPlaybackController.make(for: next.url)
        scrubTime = nil
        controlsVisible = true
        video = next
        if let old { Task { await old.pause() } }
    }

    private func toggleControls() {
        controlsVisible.toggle()
        scheduleHide()
    }

    /// Controls fade out a few seconds after playback starts.
    private func scheduleHide() {
        hideTask?.cancel()
        guard controlsVisible, controller?.isPlaying == true else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled && scrubTime == nil { controlsVisible = false }
        }
    }

    private func setFullscreen(_ on: Bool) {
        isFullscreen = on
        #if os(macOS)
        if let window = NSApp.keyWindow, window.styleMask.contains(.fullScreen) != on {
            window.toggleFullScreen(nil)
        }
        #endif
    }

    #if os(iOS)
    private static var windowIsLandscape: Bool {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let bounds = scene?.keyWindow?.bounds else { return false }
        return bounds.width > bounds.height
    }
    #endif

    private static func format(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let hours = total / 3600, minutes = total % 3600 / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    private static func format(rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }
}
