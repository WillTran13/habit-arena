// The break music's controls: a speaker button that mutes it or plays it, and the music's own
// volume. The same control is on the break screen, in the pill at the bottom of the window and in
// the menu bar, so the music can be muted or turned down with the screen hidden: it plays on when
// the screen hides (Will asked on November 27, 2026).

import SwiftUI

struct BreakSoundControl: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    /// The slider's color (the break screen gives its theme's accent).
    var tint: Color? = nil
    var width: CGFloat = 96

    var body: some View {
        let state = BreakAmbience.state
        // With the app's sound off (Settings > Sound) a break plays nothing: greyed, and it says why.
        // A snapshot plays nothing: it draws the switch as it is set.
        let control = BreakAmbience.control(appSound: SoundPlayer.shared.isOn, breakSound: snap ? BreakAmbience.isOn(model) : state.playing)
        let label = model.t(control.label)
        let pct = Int((state.volume * 100).rounded())
        let color = tint ?? p.gold.color
        HStack(spacing: 8) {
            Button { BreakAmbience.set(!state.playing, model) } label: {
                Image(systemName: control.on ? "speaker.wave.2" : "speaker.slash").frame(width: 16)
            }
            .arenaButton(.ghost, .sm).help(label).accessibilityLabel(label)
            Group {
                if snap {
                    // A Slider draws nothing in a snapshot: the same bar, drawn.
                    Capsule().fill(Color.gray.opacity(0.3)).frame(width: width, height: 4)
                        .overlay(alignment: .leading) { Capsule().fill(color).frame(width: width * state.volume, height: 4) }
                } else {
                    Slider(value: Binding(get: { state.volume }, set: { BreakAmbience.setVolume($0, model) }), in: 0...1)
                        .tint(color).controlSize(.small).frame(width: width)
                }
            }
            .help(model.t("recall.volume_value", ["pct": pct]))
            .accessibilityLabel(model.t("recall.volume"))
            .accessibilityValue("\(pct)%")
        }
        .disabled(!control.enabled)
        .opacity(control.enabled ? 1 : 0.45)
    }
}
