import ScurryCore
import SwiftUI

extension ModifierKey {
    var symbol: String { switch self { case .shift: "⇧"; case .control: "⌃"; case .option: "⌥"; case .command: "⌘" } }
    var title: String { switch self { case .shift: "Shift"; case .control: "Control"; case .option: "Option"; case .command: "Command" } }
}

/// Chooses which key's settings the Buttons page shows.
struct HeldKeyPicker: View {
    var title: String
    @Binding var key: ModifierKey?
    var body: some View {
        // In one line, or below the title where the words are long.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { name; Spacer(minLength: 0); hint; choice }
            VStack(alignment: .leading, spacing: 10) { name; HStack(spacing: 12) { hint; choice } }
            VStack(alignment: .leading, spacing: 10) { name; hint; choice }
        }
    }
    private var name: some View { Text(title).face(.system(size: 15, weight: .semibold)) }
    private var hint: some View { Text("While holding").foregroundStyle(Color.secondaryText).fixedSize() }
    private var choice: some View {
        Picker("While holding", selection: $key) {
            Text("No key").tag(ModifierKey?.none)
            ForEach(ModifierKey.allCases, id: \.self) { Text($0.symbol).accessibilityLabel($0.title).tag(ModifierKey?.some($0)) }
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
    }
}

/// What holding a key does to the wheel, in every app.
struct WheelKeysCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Hold a key and scroll").face(.system(size: 15, weight: .semibold))
            row(.zoom, L("Zoom"), L("In the app in front, such as Safari, Preview, Maps or Figma."))
            row(.fast, L("Scroll fast"), L("Three times as far."))
            row(.precise, L("Scroll precisely"), L("Small steps that stop at once."))
            row(.sideways, L("Scroll sideways"), nil)
            Text("Each key does one thing, in every app. macOS can use Control to zoom the whole screen, so Scurry leaves Control alone unless you choose it here.")
                .face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
        }.card()
    }

    private func row(_ use: WheelKeys.Use, _ title: String, _ detail: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).face(.callout).foregroundStyle(Color.secondaryText) }
            }
            Spacer()
            Picker(title, selection: Binding(
                get: { (model.config.wheelKeys ?? WheelKeys())[use] },
                set: { key in
                    var keys = model.config.wheelKeys ?? WheelKeys()
                    keys[use] = key
                    withAnimation(.smooth) { model.config.wheelKeys = keys == WheelKeys() ? nil : keys }
                })) {
                Text("Off").tag(ModifierKey?.none)
                ForEach(ModifierKey.allCases, id: \.self) { Text($0.symbol).accessibilityLabel($0.title).tag(ModifierKey?.some($0)) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }
}
