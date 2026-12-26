import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TiniWidgets: WidgetBundle {
    var body: some Widget { TiniLive() }
}

struct TiniLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TiniAttributes.self) { context in
            Adaptive(s: context.state)
                // Ücretsiz imzada iOS kartı kilitliyken gri kutularla gizliyor. İçerik yalnızca şarkı adı ve söz.
                .unredacted()
                .activityBackgroundTint(context.state.tint)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Cover(data: s.art, size: 48).unredacted() }
                DynamicIslandExpandedRegion(.center) {
                    Text(s.title).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).unredacted()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 3) {
                        Text(s.main).font(.system(size: 19, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
                        if !s.next.isEmpty { Text(s.next).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1) }
                    }.unredacted()
                }
            } compactLeading: {
                Cover(data: s.art, size: 22).unredacted()
            } compactTrailing: {
                Text(s.main).font(.system(size: 12, weight: .medium)).lineLimit(1).frame(maxWidth: 92).unredacted()
            } minimal: {
                Cover(data: s.art, size: 20).unredacted()
            }
        }
        // .small: CarPlay ve Apple Watch görünümü
        .supplementalActivityFamilies([.small])
    }
}

private struct Adaptive: View {
    @Environment(\.activityFamily) private var family
    let s: TiniAttributes.ContentState
    var body: some View {
        if family == .small { CarView(s: s) } else { LockView(s: s) }
    }
}
