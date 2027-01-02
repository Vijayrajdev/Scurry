import ScurryCore
import SwiftUI

/// How windows snap, for every button that does it.
struct SnapCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Window snapping").face(.system(size: 15, weight: .semibold))
            option("Snap the window under the pointer", "Otherwise, Scurry snaps the window in front.", $model.config.snapsUnderPointer)
            option("Show where the window will land", "Drag to see an outline, and let go to snap. Drag back to cancel.", $model.config.snapPreview)
            option("Change size when you snap again", "Repeat a half to get two thirds, then one third.", $model.config.snapCycles)
            SliderRow(title: model.config.snapGap == 0 ? "Space around windows, none" : "Space around windows, \(Int(model.config.snapGap)) points", low: "None", high: "Wide",
                      value: Binding(get: { model.config.snapGap }, set: { model.config.snapGap = ($0 / 2).rounded() * 2 }), range: 0...40, spoken: { "\(Int($0)) points" })
        }.toggleStyle(TrailingSwitchStyle()).card()
    }
}

func option(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
        VStack(alignment: .leading, spacing: 2) { Text(title); Text(detail).face(.callout).foregroundStyle(Color.secondaryText) }
    }
}
