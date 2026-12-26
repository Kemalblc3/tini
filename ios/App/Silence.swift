import AVFoundation

/// Uygulama arka plandayken iOS durdurmasın diye sessiz bir ses çalar. Diğer seslerle karışır, Spotify'ı kesmez.
@MainActor
final class Silence {
    private var player: AVAudioPlayer?
    private var checked = Date.distantPast
    private(set) var on = false

    init() {
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification, AVAudioSession.routeChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let reset = note.name == AVAudioSession.mediaServicesWereResetNotification
                Task { @MainActor in if reset { self?.player = nil }; self?.checked = .distantPast }
            }
        }
    }

    /// Sık çağrılabilir: çalmıyorsa yeniden başlatır
    func keep() {
        guard Date().timeIntervalSince(checked) > 3 else { return }
        checked = .now; on = true
        if player?.isPlaying == true { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        if player == nil { player = try? AVAudioPlayer(data: Self.wav); player?.numberOfLoops = -1; player?.volume = 0 }
        player?.play()
    }

    func stop() { on = false; player?.stop(); try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }

    private static let wav: Data = {
        let rate: UInt32 = 8000, bytes = rate * 2 * 10
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(bytes); d.append(Data(count: Int(bytes)))
        return d
    }()
}
