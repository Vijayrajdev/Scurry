import ScurryCore
import SwiftUI

/// Two samples to scroll, five times over, until the wheel feels right.
struct FeelSheet: View {
    var start: ScrollSettings, done: (ScrollSettings) -> Void
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Local var finder: FeelFinder
    init(start: ScrollSettings, done: @escaping (ScrollSettings) -> Void) {
        self.start = start; self.done = done; _finder = Local(wrappedValue: FeelFinder(from: start))
    }

    var body: some View {
        SheetFrame(title: finder.isDone ? L("This is your feel") : L("Find your feel"), width: 640) {
            if model.status != .active {
                Text("Turn Scurry on first, so these samples can use its scrolling.").foregroundStyle(Color.secondaryText)
                HStack { Spacer(); Button("Close") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction) }
            } else if let quality = finder.quality { question(quality) } else { result }
        }
        .onDisappear { model.engine.trySettings(nil) }
    }

    private func question(_ quality: FeelFinder.Quality) -> some View {
        let samples = finder.samples
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(quality.question).face(.system(size: 15, weight: .semibold))
                Text(quality.hint).foregroundStyle(Color.secondaryText)
            }.fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 16) {
                sample("A", samples.first, .first)
                sample("B", samples.second, .second)
            }
            .id(finder.round)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 30)), removal: .opacity))
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(0..<FeelFinder.rounds, id: \.self) { i in Capsule().fill(i <= finder.round ? Theme.accent : .ink.opacity(0.25)).sized(width: i == finder.round ? 26 : 12, height: 5) }
                }.accessibilityElement(children: .ignore).accessibilityLabel("Question \(finder.round + 1) of \(FeelFinder.rounds)")
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
                Button("They feel the same") { answer(.same) }.buttonStyle(PillButtonStyle())
            }
        }
    }

    private func sample(_ name: String, _ settings: ScrollSettings, _ answer: FeelFinder.Answer) -> some View {
        VStack(spacing: 12) {
            pad(name, settings, height: 250)
            Button("\(name) feels better") { self.answer(answer) }.buttonStyle(PillButtonStyle(prominent: true))
        }.frame(maxWidth: .infinity)
    }

    /// The wheel uses these settings only while the pointer is here.
    private func pad(_ name: String, _ settings: ScrollSettings, height: CGFloat) -> some View {
        TryScrolling(title: name, height: height)
            .onContinuousHover { phase in
                switch phase { case .active: model.engine.trySettings(settings); case .ended: model.engine.trySettings(nil) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Sample \(name)")
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Try it once more. You can still change everything under Fine-tune.").foregroundStyle(Color.secondaryText)
            HStack(alignment: .top, spacing: 16) {
                MotionCurve(settings: finder.settings).card()
                pad(L("Yours"), finder.settings, height: 226).sized(width: 230)
            }
            HStack(spacing: 12) {
                Button("Start again", systemImage: "arrow.counterclockwise") { step { finder = FeelFinder(from: start) } }.buttonStyle(PillButtonStyle())
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Use this feel") { done(finder.settings); dismiss() }.buttonStyle(PillButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
    }

    private func answer(_ a: FeelFinder.Answer) { step { finder.answer(a) } }
    private func step(_ change: () -> Void) {
        model.engine.trySettings(nil)
        withAnimation(.spring(duration: 0.4, bounce: 0.15), change)
    }
}

private extension FeelFinder.Quality {
    var question: String {
        switch self {
        case .glide: L("Which one stops the way you like?")
        case .speed: L("Which one moves the right amount?")
        case .adaptive: L("Which one follows your hand better?")
        }
    }
    var hint: String {
        switch self {
        case .glide: L("Turn your wheel over each list, then watch how it comes to rest.")
        case .speed: L("Try to land on a number you pick.")
        case .adaptive: L("Turn slowly for a few numbers, then flick to the end.")
        }
    }
}
