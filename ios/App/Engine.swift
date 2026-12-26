import ActivityKit
import AVFoundation
import Foundation
import UIKit

/// Çalan şarkıyı izler, sözleri bulur ve Canlı Etkinliği (kilit ekranı + CarPlay) satır satır günceller.
@MainActor
final class Engine {
    static let shared = Engine()

    struct Line { let t: Double; let words: String }
    private struct Player: Decodable {
        struct Item: Decodable { let id: String?; let name: String; let duration_ms: Double; let artists: [Named]?; let album: Album? }
        struct Named: Decodable { let name: String }
        struct Album: Decodable { let name: String; let images: [Picture] }
        struct Picture: Decodable { let url: String; let width: Int? }
        let progress_ms: Double?; let is_playing: Bool; let item: Item?
    }
    private struct Lyric: Decodable { let syncedLyrics: String?; let duration: Double? }

    private var loop: Task<Void, Never>?
    private var polling = false
    private var nextPoll = Date.distantPast
    private var trackKey = ""
    private var state = TiniAttributes.ContentState()
    private var lines: [Line] = []
    private var duration = 0.0, position = 0.0, stamp = Date.now
    private var shown: (key: String, index: Int, playing: Bool, start: Date)?
    private var pausedSince: Date? = .now
    private var activity: Activity<TiniAttributes>?
    private let silence = Silence()

    /// Kart kullanıcı tarafından kapatılabilir
    var enabled: Bool { !UserDefaults.standard.bool(forKey: "cardOff") }
    func setEnabled(_ on: Bool) async {
        UserDefaults.standard.set(!on, forKey: "cardOff")
        if on { foreground() } else { loop?.cancel(); loop = nil; shown = nil; silence.stop(); await endActivity() }
    }

    /// Ayarlardaki CarPlay satırı için: neyin eksik olduğunu söyler
    var status: [String: Any] {
        let plugins = Bundle.main.builtInPlugInsURL.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        return ["ios": UIDevice.current.systemVersion, "widget": plugins.contains { $0.hasSuffix(".appex") }, "allowed": ActivityAuthorizationInfo().areActivitiesEnabled,
                "enabled": enabled, "login": Auth.shared.ready, "playing": state.playing && !trackKey.isEmpty,
                "live": Activity<TiniAttributes>.activities.contains { $0.activityState == .active || $0.activityState == .stale },
                "car": AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .carAudio }]
    }

    func setOffset(id: String, ms: Double) {
        var all = UserDefaults.standard.dictionary(forKey: "offsets") as? [String: Double] ?? [:]
        all[id] = ms == 0 ? nil : ms
        UserDefaults.standard.set(all, forKey: "offsets"); shown = nil
    }
    private var offset: Double { (UserDefaults.standard.dictionary(forKey: "offsets") as? [String: Double])?[trackKey] ?? 0 }

    /// Uygulama öne gelince çağrılır. Canlı Etkinlik yalnızca bu sırada başlatılabilir.
    func foreground() {
        UIApplication.shared.isIdleTimerDisabled = true
        if Demo.on { return }
        if activity == nil { Task { for old in Activity<TiniAttributes>.activities where old.id != self.activity?.id { await old.end(nil, dismissalPolicy: .immediate) } } }
        guard Auth.shared.ready, enabled else { return }
        nextPoll = .distantPast; shown = nil
        if loop == nil { loop = Task { [weak self] in while !Task.isCancelled { await self?.step(); try? await Task.sleep(for: .milliseconds(160)) } } }
    }

    func stop() async {
        loop?.cancel(); loop = nil; trackKey = ""; lines = []; shown = nil; silence.stop(); await endActivity()
    }

    private func step() async {
        if Date() >= nextPoll, !polling { polling = true; Task { let wait = await self.poll(); self.nextPoll = Date().addingTimeInterval(wait); self.polling = false } }
        if state.playing, !trackKey.isEmpty { pausedSince = nil } else if pausedSince == nil { pausedSince = .now }
        // 10 dakika duraklarsa pili yorma: sessiz sesi kapat, etkinliği bitir
        if let since = pausedSince, Date().timeIntervalSince(since) > 600 { if silence.on { silence.stop(); await endActivity() } } else { silence.keep() }
        await show()
    }

    // MARK: Spotify

    private func poll() async -> Double {
        do {
            var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!, timeoutInterval: 10)
            request.setValue("Bearer \(try await Auth.shared.token())", forHTTPHeaderField: "Authorization")
            let sent = Date()
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return 5 }
            switch http.statusCode {
            case 200: break
            case 204: state.playing = false; return 6
            case 401: _ = try await Auth.shared.token(force: true); return 0.5
            case 429: return Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 15
            default: return 10
            }
            let player = try JSONDecoder().decode(Player.self, from: data)
            guard let item = player.item, let artists = item.artists, !artists.isEmpty else { state.playing = false; return 6 }
            let now = Date()
            position = (player.progress_ms ?? 0) + (player.is_playing ? now.timeIntervalSince(sent) * 500 : 0); stamp = now
            duration = item.duration_ms; state.playing = player.is_playing
            let key = item.id ?? item.name
            if key != trackKey { change(to: item, key: key) }
            let left = (duration - position) / 1000
            return player.is_playing ? min(5, max(1, left + 0.6)) : 5
        } catch let error as Auth.Failure where (400..<500).contains(error.status) { await stop(); return 60 } catch { return 5 }
    }

    private func change(to item: Player.Item, key: String) {
        trackKey = key; lines = []
        state.title = String(item.name.prefix(80)); state.artist = String((item.artists ?? []).map(\.name).joined(separator: ", ").prefix(80))
        state.line = ""; state.next = ""; state.art = nil; shown = nil
        Task { let found = await self.lyrics(item); if self.trackKey == key { self.lines = found; self.shown = nil } }
        let pictures = item.album?.images ?? []
        if let url = (pictures.filter { ($0.width ?? 0) >= 160 }.last ?? pictures.first).flatMap({ URL(string: $0.url) }) {
            Task { if let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data), self.trackKey == key { self.paint(image) } }
        }
    }

    func paint(_ image: UIImage) {
        state.art = Artwork.tiny(image)
        (state.r, state.g, state.b) = Artwork.tint(image)
        shown = nil
    }

    // MARK: Sözler (LRCLIB)

    private func get<T: Decodable>(_ path: String, _ items: [String: String], as type: T.Type) async -> T? {
        var parts = URLComponents(string: "https://lrclib.net/api/" + path)!
        parts.queryItems = items.map { URLQueryItem(name: $0, value: $1) }
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, timeoutInterval: 15)
        request.setValue("Tini/1.0 (https://github.com/Kemalblc3/tini)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func lyrics(_ item: Player.Item) async -> [Line] {
        let artist = item.artists?.first?.name ?? "", seconds = (item.duration_ms / 1000).rounded()
        if let hit = await get("get", ["track_name": item.name, "artist_name": artist, "album_name": item.album?.name ?? "", "duration": String(Int(seconds))], as: Lyric.self), let text = hit.syncedLyrics { return Self.parse(text) }
        let name = item.name.replacingOccurrences(of: #"\s+-\s+.*$|\s*[(\[](feat|ft|with|remaster).*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        let all = await get("search", ["track_name": name, "artist_name": artist], as: [Lyric].self) ?? []
        let best = all.filter { $0.syncedLyrics != nil && abs(($0.duration ?? 0) - seconds) <= 4 }.min { abs(($0.duration ?? 0) - seconds) < abs(($1.duration ?? 0) - seconds) }
        return best?.syncedLyrics.map(Self.parse) ?? []
    }

    static func parse(_ text: String) -> [Line] {
        var out: [Line] = []
        for row in text.split(whereSeparator: \.isNewline) {
            let marks = row.matches(of: /\[(\d+):(\d+(?:\.\d+)?)\]/)
            let words = String(row.replacing(/\[[\d:.]+\]/, with: "")).trimmingCharacters(in: .whitespaces)
            for mark in marks { out.append(Line(t: ((Double(mark.1) ?? 0) * 60 + (Double(mark.2) ?? 0)) * 1000, words: words)) }
        }
        return out.sorted { $0.t < $1.t }
    }

    // MARK: Canlı Etkinlik

    private func show() async {
        guard !trackKey.isEmpty else { return }
        let now = Date(), ms = position + (state.playing ? now.timeIntervalSince(stamp) * 1000 : 0)
        // Ekrana ulaşma payı: 200 ms erken
        let index = lines.lastIndex { $0.t <= ms + offset + 200 } ?? -1
        let start = now.addingTimeInterval(-ms / 1000)
        if let s = shown, s.key == trackKey, s.index == index, s.playing == state.playing, abs(s.start.timeIntervalSince(start)) < 1.5 { return }
        shown = (trackKey, index, state.playing, start)
        state.start = start; state.end = start.addingTimeInterval(max(1, duration / 1000))
        state.line = index >= 0 ? String((lines[index].words.isEmpty ? "♪" : lines[index].words).prefix(140)) : ""
        state.next = index + 1 < lines.count && !lines.isEmpty ? String(lines[index + 1].words.prefix(100)) : ""
        await publish(state)
    }

    func publish(_ value: TiniAttributes.ContentState) async {
        var value = value
        if let size = try? JSONEncoder().encode(value).count, size > 3700 { value.art = nil }
        let content = ActivityContent(state: value, staleDate: nil, relevanceScore: 100)
        if let activity, activity.activityState == .active || activity.activityState == .stale { await activity.update(content); return }
        guard UIApplication.shared.applicationState != .background, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        for old in Activity<TiniAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
        activity = try? Activity.request(attributes: TiniAttributes(), content: content, pushType: nil)
    }

    private func endActivity() async {
        for item in Activity<TiniAttributes>.activities { await item.end(nil, dismissalPolicy: .immediate) }
        activity = nil
    }
}
