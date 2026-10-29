import SwiftUI
import SwiftData
import MusicKit

/// Lays out the app with the large player beside it (landscape) or below it (portrait), so the content
/// is resized to stay fully visible rather than being covered. The compact bar always sits at the bottom.
struct NowPlayingContainer<Content: View>: View {
    @State private var music = MusicService.shared
    @AppStorage("player.large") private var isLarge = false
    /// A foldable is partly open, so the hinge sits mid-screen and the player should fill exactly one side.
    @State private var isHalfOpen = false
    @ViewBuilder let content: Content

    var body: some View {
        layout
            .alert("Couldn't Play Music", isPresented: Binding(
                get: { music.errorMessage != nil },
                set: { if !$0 { music.errorMessage = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(music.errorMessage ?? "")
            }
    }

    @ViewBuilder private var layout: some View {
        #if os(macOS)
        // On the Mac the player lives in its own window (see `NowPlayingWindow`).
        content.modifier(PlayerWindowOpener())
        #else
        NowPlayingLayout(isLarge: isLarge, splitsEvenly: isHalfOpen) {
            content
            if music.nowPlaying != nil {
                NowPlayingBar(style: isLarge ? .large : .compact)
            }
        }
        .modifier(HingeObserver(isHalfOpen: $isHalfOpen))
        #endif
    }
}

#if os(macOS)
/// Brings the player window forward when playback starts.
private struct PlayerWindowOpener: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @State private var music = MusicService.shared

    func body(content: Content) -> some View {
        content.onChange(of: music.isPlaying) { _, playing in
            if playing { openWindow(id: NowPlayingWindow.id) }
        }
    }
}

/// The Mac's player: a standalone window showing the compact bar or the large player.
struct NowPlayingWindow: View {
    static let id = "player"

    @State private var music = MusicService.shared
    @AppStorage("player.large") private var isLarge = false

    var body: some View {
        Group {
            if music.nowPlaying != nil {
                NowPlayingBar(style: isLarge ? .large : .compact)
            } else {
                ContentUnavailableView("Nothing Playing", systemImage: "music.note")
            }
        }
        .frame(minWidth: 360, maxWidth: .infinity, minHeight: isLarge ? 420 : nil)
        // The compact bar is exactly as tall as it needs; with `.contentSize` the window follows when switching back.
        .fixedSize(horizontal: false, vertical: !isLarge)
    }
}
#endif

/// Tracks whether the device's hinge is partially open, where the OS supports reporting it.
struct HingeObserver: ViewModifier {
    @Binding var isHalfOpen: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, new in
                isHalfOpen = new.hinge?.status == .partiallyOpen
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Places the content first and, if present, the player: large on the left (landscape) or bottom half
/// (portrait), compact along the bottom at its natural height. With `splitsEvenly` the large player
/// takes exactly half.
private struct NowPlayingLayout: Layout {
    let isLarge: Bool
    let splitsEvenly: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        guard subviews.count > 1 else {
            content.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
        let player = subviews[1]
        if !isLarge {
            let height = player.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            content.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height - height))
            player.place(
                at: CGPoint(x: bounds.minX, y: bounds.maxY - height),
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        } else if bounds.width > bounds.height {
            let width = (bounds.width * (splitsEvenly ? 0.5 : 0.4)).rounded()
            player.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: bounds.height))
            content.place(
                at: CGPoint(x: bounds.minX + width, y: bounds.minY),
                proposal: ProposedViewSize(width: bounds.width - width, height: bounds.height)
            )
        } else {
            let height = (bounds.height * 0.5).rounded()
            content.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height - height))
            player.place(
                at: CGPoint(x: bounds.minX, y: bounds.maxY - height),
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        }
    }
}

/// Now-playing controls: a compact bar above the tab bar, or the large player (see `NowPlayingContainer`).
struct NowPlayingBar: View {
    enum Style { case compact, large }
    let style: Style

    @State private var music = MusicService.shared
    /// Time under the user's finger while scrubbing; the player isn't moved until they let go.
    @State private var scrubTime: Double?
    /// Whether the big, glanceable player replaces the compact bar.
    @AppStorage("player.large") private var isLarge = false

    var body: some View {
        if let song = music.nowPlaying {
            if isLarge && style == .large {
                largePlayer(song)
            } else if !isLarge && style == .compact {
                compactPlayer(song)
            }
        }
    }

    /// Half-screen player: a progress ring with play/pause in the middle, and a small speed control.
    private func largePlayer(_ song: Song) -> some View {
        let time = scrubTime ?? music.playbackTime
        let progress = music.duration > 0 ? min(1, max(0, time / music.duration)) : 0
        return VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text(song.title).font(.headline).lineLimit(1)
                    Text(song.artistName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if music.queueCount > 1 {
                    Button("Previous", systemImage: "backward.fill") { Task { await music.skipToPrevious() } }
                        .disabled(music.locksSongChanges)
                    Button("Next", systemImage: "forward.fill") { Task { await music.skipToNext() } }
                        .disabled(music.locksSongChanges)
                }
                Button("Back to Start", systemImage: "backward.end.fill") { music.restart() }
                moreMenu
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height) * 0.94
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: side * 0.07)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(music.isPlaying ? Color.accentColor : Color.orange,
                                style: StrokeStyle(lineWidth: side * 0.07, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 4) {
                        Button {
                            Task { await music.togglePlayback() }
                        } label: {
                            Image(systemName: music.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: side * 0.35, height: side * 0.35)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
                        Text(Self.format(time) + " / " + Self.format(music.duration))
                            .font(.system(size: max(12, side * 0.07)).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            speedControl
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar, ignoresSafeAreaEdges: .all)
    }

    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis.circle") {
            Toggle("Large Player", systemImage: "rectangle.expand.vertical", isOn: $isLarge)
            Toggle("Return to Start When Pausing", systemImage: "arrow.counterclockwise", isOn: Binding(
                get: { music.rewindOnPause },
                set: { music.rewindOnPause = $0 }
            ))
            Button("Dismiss Player", systemImage: "xmark.circle") { music.stop() }
        }
    }

    private func compactPlayer(_ song: Song) -> some View {
        Group {
            VStack(spacing: 4) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(song.title).font(.subheadline.bold()).lineLimit(1)
                        Text(song.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    controls
                }
                scrubber
                speedControl
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar, ignoresSafeAreaEdges: .all)
        }
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if music.queueCount > 1 {
                Button("Previous", systemImage: "backward.fill") { Task { await music.skipToPrevious() } }
                    .disabled(music.locksSongChanges)
            }
            Button("Back to Start", systemImage: "backward.end.fill") { music.restart() }
            Button(music.isPlaying ? "Pause" : "Play", systemImage: music.isPlaying ? "pause.fill" : "play.fill") {
                Task { await music.togglePlayback() }
            }
            .font(.title3)
            if music.queueCount > 1 {
                Button("Next", systemImage: "forward.fill") { Task { await music.skipToNext() } }
                    .disabled(music.locksSongChanges)
            }
            moreMenu
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private var scrubber: some View {
        if music.duration > 0 {
            HStack(spacing: 8) {
                Text(Self.format(scrubTime ?? music.playbackTime))
                Slider(
                    value: Binding(get: { scrubTime ?? music.playbackTime }, set: { scrubTime = $0 }),
                    in: 0...music.duration
                ) { editing in
                    if !editing, let time = scrubTime {
                        music.seek(to: time)
                        scrubTime = nil
                    }
                }
                Text("-" + Self.format(max(0, music.duration - (scrubTime ?? music.playbackTime))))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var speedControl: some View {
        HStack(spacing: 8) {
            Image(systemName: "tortoise.fill")
            Slider(
                value: Binding(get: { music.playbackRate }, set: { music.setPlaybackRate($0) }),
                in: 0.75...1.25,
                step: 0.05
            )
            Image(systemName: "hare.fill")
            Button("\(Int((music.playbackRate * 100).rounded()))%") { music.setPlaybackRate(1) }
                .frame(minWidth: 44, alignment: .trailing)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .accessibilityElement(children: .contain)
    }

    private static func format(_ time: TimeInterval) -> String {
        let seconds = Int(time.rounded(.down))
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}

/// A toolbar button to start, pause and restart a dance's saved music, for use on the expanded crib.
struct DanceMusicMenu: View {
    let danceID: Int

    @Query private var songs: [DanceMusic]
    @State private var music = MusicService.shared

    init(danceID: Int) {
        self.danceID = danceID
        _songs = Query(filter: #Predicate<DanceMusic> { $0.danceID == danceID }, sort: \.createdAt)
    }

    /// Something is already playing, so this screen only controls it; it never swaps the song.
    private var isPlayingSomething: Bool { music.nowPlaying != nil }

    var body: some View {
        Menu {
            if isPlayingSomething {
                Button("Back to Start", systemImage: "backward.end.fill") { music.restart() }
            } else if songs.isEmpty {
                Text("No music saved for this dance")
            } else {
                ForEach(songs) { song in
                    Button(song.title, systemImage: "play") {
                        Task { await music.play(saved: songs, startingAt: song) }
                    }
                }
            }
        } label: {
            Label("Music", systemImage: music.isPlaying ? "pause.fill" : "play.fill")
        } primaryAction: {
            Task {
                if isPlayingSomething {
                    await music.togglePlayback()
                } else if !songs.isEmpty {
                    await music.play(saved: songs)
                }
            }
        }
    }
}
