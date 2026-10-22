import SwiftUI
import SwiftData
import MusicKit

/// Now-playing controls shown above the tab bar while something is playing.
struct NowPlayingBar: View {
    @State private var music = MusicService.shared
    /// Time under the user's finger while scrubbing; the player isn't moved until they let go.
    @State private var scrubTime: Double?

    var body: some View {
        if let song = music.nowPlaying {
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
            .background(.bar)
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
            Menu("More", systemImage: "ellipsis.circle") {
                Toggle("Return to Start When Pausing", systemImage: "arrow.counterclockwise", isOn: Binding(
                    get: { music.rewindOnPause },
                    set: { music.rewindOnPause = $0 }
                ))
                Button("Dismiss Player", systemImage: "xmark.circle") { music.stop() }
            }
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
