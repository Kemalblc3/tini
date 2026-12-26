import ActivityKit
import SwiftUI

/// Yalnızca derleme testinde kullanılır (-demo): örnek etkinlik başlatır, görünümleri resme çevirir.
@MainActor
enum Demo {
    static let on = ProcessInfo.processInfo.arguments.contains("-demo")
    static func run() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            let art = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { c in
                let g = CGGradient(colorsSpace: nil, colors: [UIColor.systemOrange.cgColor, UIColor.systemPink.cgColor, UIColor.systemPurple.cgColor] as CFArray, locations: nil)!
                c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 300, y: 300), options: [])
            }
            var s = TiniAttributes.ContentState(title: "Gece Yolu", artist: "Örnek Sanatçı", line: "Şehir geride kalır usulca", next: "Camda yağmurun izleri")
            s.art = Artwork.tiny(art); (s.r, s.g, s.b) = Artwork.tint(art)
            s.start = .now.addingTimeInterval(-60); s.end = .now.addingTimeInterval(140)
            let size = (try? JSONEncoder().encode(s).count) ?? 0
            let parsed = Engine.parse("[00:01.50]bir\n[00:03.00][00:09.00]iki\n[ar:x]")
            var log = "boyut=\(size) kapak=\(s.art?.count ?? 0) satir=\(parsed.map { "\(Int($0.t)):\($0.words)" })\n"
            save(CarView(s: s).frame(width: 172, height: 76).background(s.tint), "car")
            save(LockView(s: s).frame(width: 370).background(s.tint), "lock")
            // Telefon kilitliyken iOS'un uyguladığı gizleme: control gizlenmeli, diğerleri okunmalı
            let hide: RedactionReasons = [.placeholder, .privacy]
            save(HStack { Cover(data: s.art, size: 46); Text(s.main).foregroundStyle(.white) }.padding().background(s.tint).redacted(reason: hide), "gizli_control")
            save(CarView(s: s).frame(width: 172, height: 76).background(s.tint).redacted(reason: hide), "gizli_car")
            save(LockView(s: s).frame(width: 370).background(s.tint).redacted(reason: hide), "gizli_lock")
            await Engine.shared.publish(s)
            for (i, line) in ["Camda yağmurun izleri", "Radyoda eski bir şarkı"].enumerated() {
                try? await Task.sleep(for: .seconds(2)); s.line = line; s.next = i == 0 ? "Radyoda eski bir şarkı" : "Yol uzun, gece sakin"; await Engine.shared.publish(s)
            }
            log += "etkinlik=\(Activity<TiniAttributes>.activities.map { "\($0.activityState) \($0.content.state.line)" })\n"
            try? log.write(to: URL.documentsDirectory.appending(path: "log.txt"), atomically: true, encoding: .utf8)
            // arka planda da güncelleniyor mu
            var bg = ""
            for i in 0..<20 {
                try? await Task.sleep(for: .seconds(2)); s.line = "\(i). satır"; await Engine.shared.publish(s); try? await Task.sleep(for: .milliseconds(400))
                bg += "durum=\(UIApplication.shared.applicationState.rawValue) \(i) \(Activity<TiniAttributes>.activities.first?.content.state.line ?? "-")\n"
                try? bg.write(to: URL.documentsDirectory.appending(path: "bg.txt"), atomically: true, encoding: .utf8)
            }
            let before = Activity<TiniAttributes>.activities.count
            bg += "durum bilgisi=\(Engine.shared.status)\n"
            AppDelegate.endAll(); try? await Task.sleep(for: .seconds(1))
            bg += "kapanis: \(before) -> \(Activity<TiniAttributes>.activities.filter { $0.activityState == .active }.count)\n"
            try? bg.write(to: URL.documentsDirectory.appending(path: "bg.txt"), atomically: true, encoding: .utf8)
        }
        Task { let quiet = Silence(); while true { quiet.keep(); try? await Task.sleep(for: .seconds(1)) } }
    }
    private static func save(_ view: some View, _ name: String) {
        let r = ImageRenderer(content: view); r.scale = 3
        try? r.uiImage?.pngData()?.write(to: URL.documentsDirectory.appending(path: name + ".png"))
    }
}
