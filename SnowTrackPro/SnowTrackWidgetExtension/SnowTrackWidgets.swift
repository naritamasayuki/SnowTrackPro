import SwiftUI
import WidgetKit

@main
struct SnowTrackWidgets: WidgetBundle {
    var body: some Widget {
        SeasonSummaryWidget()
        SnowTrackLiveActivity()
    }
}
