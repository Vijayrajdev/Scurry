import ScurryCore
import SwiftUI

/// How windows snap, for every button that does it.
struct SnapCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Window snapping").face(.system(size: 15, weight: .semibold))
            option(L("Snap the window under the pointer"), L("Otherwise, Scurry snaps the window in front."), $model.config.snapsUnderPointer)
            option(L("Show where the window will land"), L("Drag to see an outline, and let go to snap. Drag back to cancel."), $model.config.snapPreview)
            option(L("Change size when you snap again"), L("Repeat a half to get two thirds, then one third."), $model.config.snapCycles)
            SliderRow(title: model.config.snapGap == 0 ? L("Space around windows, none") : L("Space around windows, \(Int(model.config.snapGap)) points"), low: L("None"), high: L("Wide"),
                      value: Binding(get: { model.config.snapGap }, set: { model.config.snapGap = ($0 / 2).rounded() * 2 }), range: 0...40, spoken: { L("\(Int($0)) points") })
        }.toggleStyle(TrailingSwitchStyle()).card()
    }
}

func option(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
        VStack(alignment: .leading, spacing: 2) { Text(title); Text(detail).face(.callout).foregroundStyle(Color.secondaryText) }
    }
}
