import AVFoundation
import CoompanionCore

/// Plays a random clip from the requested category. No-op if the folder is empty.
final class AudioPlayer {
    private let library: AudioLibrary
    private var rng: any RandomNumberGenerator
    private var active: [AVAudioPlayer] = []

    init(library: AudioLibrary, rng: any RandomNumberGenerator) {
        self.library = library
        self.rng = rng
    }

    func play(_ category: SoundCategory) {
        guard let url = library.pick(category, using: &rng),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.prepareToPlay()
        player.play()
        active.append(player)
        active.removeAll { !$0.isPlaying }
    }
}
