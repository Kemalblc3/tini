import ActivityKit
import SwiftUI

/// Canlı Etkinlik verisi. iOS toplam 4 KB'a izin verir, bu yüzden kapak küçük tutulur.
struct TiniAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title = ""
        var artist = ""
        var line = ""
        var next = ""
        var art: Data?
        var r = 0.12, g = 0.12, b = 0.18
        var playing = true
        var start = Date.now
        var end = Date.now.addingTimeInterval(1)
    }
}

extension TiniAttributes.ContentState {
    var tint: Color { Color(red: r, green: g, blue: b) }
    /// Söz yoksa şarkı adını göster
    var main: String { line.isEmpty ? title : line }
}

struct Cover: View {
    let data: Data?
    let size: CGFloat
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
            } else {
                ZStack { Color.white.opacity(0.12); Image(systemName: "music.note").foregroundStyle(.white.opacity(0.8)) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.16, style: .continuous))
    }
}

/// CarPlay ekranı: tek bakışta okunacak kadar az şey
struct CarView: View {
    let s: TiniAttributes.ContentState
    var body: some View {
        HStack(spacing: 10) {
            Cover(data: s.art, size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.main)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .id(s.main).transition(.opacity)
                Text(s.line.isEmpty ? s.artist : s.title)
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .opacity(s.playing ? 1 : 0.6)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .unredacted()
    }
}

/// iPhone kilit ekranı
struct LockView: View {
    let s: TiniAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Cover(data: s.art, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.main)
                        .font(.system(size: 20, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.75)
                        .id(s.main).transition(.opacity)
                    Text(s.next.isEmpty ? s.artist : s.next)
                        .font(.system(size: 15)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text("\(s.title)  \(s.artist)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                Spacer(minLength: 8)
                if s.playing, s.end > s.start {
                    ProgressView(timerInterval: s.start...s.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .tint(.white).frame(width: 96)
                } else { Image(systemName: "pause.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)) }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .unredacted()
    }
}
