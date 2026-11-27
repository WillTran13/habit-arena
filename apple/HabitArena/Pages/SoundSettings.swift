// Settings > Sound (docs/SOUND.md section 4): on by default, a volume, and one switch per kind,
// each with a preview. These live on this Mac (like the window size), not in the event log.

import ArenaCore
import ArenaSound
import SwiftUI

struct SoundGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State private var on = SoundPlayer.shared.isOn
    @State private var volume = SoundPlayer.shared.volume
    @State private var kinds: [SoundKind: Bool] = Dictionary(uniqueKeysWithValues: SoundKind.allCases.map { ($0, SoundPlayer.shared.isOn($0)) })

    /// What each kind's preview plays.
    private func sample(_ k: SoundKind) -> SoundCue {
        switch k { case .interface: .tap; case .actions: .questDone; case .cues: .timesUp; case .moments: .win; case .rest: .breakEnd }
    }

    var body: some View {
        SettingsGroup(title: model.t("settings.sound_title")) {
            SettingRow(label: model.t("settings.sound"), hint: model.t("settings.sound_hint")) {
                SoundSwitch(on: on) { v in
                    on = v; SoundPlayer.shared.isOn = v
                    if v { Sound.play(.toggleOn) } else { BreakAmbience.stop() }   // a break's music too
                }
            }
            SettingRow(label: model.t("settings.sound_volume")) {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill").font(.system(size: 11)).foregroundStyle(p.faint.color)
                    if snap {
                        Capsule().fill(p.well.color).frame(width: 180, height: 6)
                            .overlay(alignment: .leading) { Capsule().fill(p.gold.color).frame(width: 180 * volume, height: 6) }
                    } else {
                        Slider(value: $volume, in: 0...1) { editing in
                            SoundPlayer.shared.volume = volume
                            if !editing { SoundPlayer.shared.play(.questDone, force: true) }
                        }
                        .tint(p.gold.color).frame(width: 180)
                    }
                    Image(systemName: "speaker.wave.3.fill").font(.system(size: 11)).foregroundStyle(p.faint.color)
                }
                .opacity(on ? 1 : 0.45).disabled(!on)
            }
            ForEach(SoundKind.allCases, id: \.self) { k in
                SettingRow(label: model.t("settings.sound_kind.\(k.rawValue)"), hint: model.t("settings.sound_kind_hint.\(k.rawValue)")) {
                    HStack(spacing: 10) {
                        Button { SoundPlayer.shared.play(sample(k), force: true) } label: {
                            Label(model.t("settings.sound_preview"), systemImage: "play.fill").labelStyle(.titleAndIcon)
                        }
                        .arenaButton(.ghost, .sm)
                        .help(model.t("settings.sound_preview"))
                        SoundSwitch(on: kinds[k] ?? true) { v in
                            kinds[k] = v; SoundPlayer.shared.set(k, v)
                            // Break is the break music's own switch: a running break follows it.
                            if k == .rest { BreakAmbience.set(v, model) }
                            if v { SoundPlayer.shared.play(sample(k), force: true) }
                        }
                    }
                    .opacity(on ? 1 : 0.45).disabled(!on)
                }
            }
        }
    }
}

/// A switch for a setting kept on this Mac (it works in shadow mode too).
struct SoundSwitch: View {
    var on: Bool
    var change: (Bool) -> Void
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap {
            Capsule().fill(on ? p.gold.color : p.well.color).frame(width: 38, height: 22)
                .overlay(alignment: on ? .trailing : .leading) { Circle().fill(Color.white).frame(width: 18, height: 18).padding(2) }
                .overlay(Capsule().strokeBorder(p.ivory.color(0.12), lineWidth: 1))
        } else {
            Toggle("", isOn: Binding(get: { on }, set: { change($0) })).toggleStyle(.switch).labelsHidden().tint(p.gold.color)
        }
    }
}
