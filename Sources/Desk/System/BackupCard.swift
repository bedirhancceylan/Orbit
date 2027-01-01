import SwiftUI

/// Time Machine: how far the running backup is, or when the last one ended.
struct BackupCard: View {
    let backup: SystemReadings.Backup
    @State private var check = 0.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var running: Bool { backup.running == true }
    private var percent: Double? { running ? backup.percent.flatMap { (0...1).contains($0) ? $0 : nil } : nil }

    var body: some View {
        let p = SystemPalette(scheme)
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("Time Machine").cardText(.label, p.sub)
                    Spacer(minLength: 8)
                    if percent != nil { Text(orbitText("Yedekleniyor", "Backing up")).cardText(.label, p.sub) }
                    CheckMark().trim(from: 0, to: check).stroke(p.mint, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 11, height: 9).opacity(check > 0 ? 1 : 0).accessibilityHidden(true)
                }.padding(.bottom, 6)
                if let percent {
                    CardNumber(run: run, value: percent * 100, unit: "%", unitFirst: !OrbitFormat.current.english, color: p.text, quiet: p.sub) { OrbitFormat.current.number($0) }
                        .accessibilityElement(children: .ignore).accessibilityLabel(SystemText.percent(percent))
                } else if running {
                    Text(orbitText("Yedekleniyor", "Backing up")).cardText(.title, p.text).frame(height: 44)
                } else if let last = backup.last {
                    Text(SystemText.stamp(last)).cardText(.figure, p.text).frame(height: 44)
                } else {
                    Text(SensorBackup.missing(backup)).cardText(.title, p.text).frame(height: 44)
                }
                Spacer(minLength: 0)
                if running, let last = backup.last {
                    Text(orbitText("Son yedek ", "Last backup ") + SystemText.stamp(last)).cardText(.note, p.faint)
                } else if !running, backup.last != nil {
                    Text(orbitText("Son yedek", "Last backup")).cardText(.note, p.faint)
                }
                if let percent {
                    SystemBar(value: percent, color: p.mint, height: 8, run: run).padding(.top, 8).padding(.bottom, CardLook.inset - WidgetSize.inset)
                }
            // The card already leaves 16 points around its content.
            }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.foregroundStyle(p.text)
            // Once, when a newer backup has ended while the card was there. The first date that arrives is no news.
            .onChange(of: running) { _, now in if now { check = 0 } }
            .onChange(of: backup.last) { old, new in
                guard let old, let new, new > old, !running else { return }
                withAnimation(CardLook.motion(.arrive, reduced: reduced)) { check = 1 }
            }
    }
}
