import AppKit
import SwiftUI

/// The rain around the city in the last hour. The pictures lie on a plain dark
/// field, because the source sends rain only and no map.
struct RadarFace: View {
    static let field = CGSize(width: 288, height: 168)
    let reading: Reading
    let place: ForecastPlace
    let tint: Color
    var preview = false
    @State private var chosen: Int?
    @State private var playing = false
    @State private var visible = false
    @State private var over: Int?
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var ring = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(reading: Reading, place: ForecastPlace, tint: Color, preview: Bool = false, chosen: Int? = nil) {
        self.reading = reading
        self.place = place
        self.tint = tint
        self.preview = preview
        _chosen = State(initialValue: chosen ?? (preview ? RadarExamples.selected : nil))
    }
    private var track: RadarTrack { RadarTrack(reading.radarSlots) }
    private var steps: Bool { still || reduced }
    private func time(_ index: Int) -> String {
        let date = track.steps[index].time
        return preview ? RadarExamples.clock(date) : OrbitFormat.current.time(date)
    }

    var body: some View {
        let track = self.track
        if let index = track.shown(chosen) {
            VStack(spacing: 0) {
                picture(index)
                HStack(spacing: 8) {
                    clock(index).frame(maxWidth: .infinity, alignment: .leading)
                    if track.count > 1 {
                        WorkButton(playTitle, symbol: steps ? "chevron.right" : playing ? "pause.fill" : "play.fill", iconOnly: true, size: .regular) { play() }
                        WorkButton(orbitText("Son görüntüye geç", "Go to latest frame"), symbol: "forward.end.fill", iconOnly: true, size: .regular) { select(track.last) }
                            .keyboardRest(index == track.last)
                    }
                }.frame(height: 32).padding(.top, 6)
                timeline(index).padding(.top, 2)
            }
            .frame(width: Self.field.width)
            .background { if !preview { MeterVisibility(visible: $visible) } }
            .onChange(of: visible) { _, seen in if !seen { playing = false } }
            // A new answer starts at its newest picture.
            .onChange(of: track) { _, _ in select(nil) }
            .workHideSensitive { playing = false }
            .onDisappear { playing = false }
            .task(id: playing) { await run() }
        }
    }

    // MARK: Time

    private var playTitle: String {
        if steps { return orbitText("Sonraki görüntü", "Next frame") }
        return playing ? orbitText("Duraklat", "Pause") : orbitText("Oynat", "Play")
    }
    private func select(_ index: Int?) {
        playing = false
        chosen = index
    }
    /// Once from the oldest picture, or from this one if it is not the newest. With
    /// less motion every press goes one picture further.
    private func play() {
        let track = self.track
        guard let index = track.shown(chosen) else { return }
        let next = track.after(index)
        if steps {
            select(next ?? track.first)
        } else if playing {
            playing = false
        } else {
            if next == nil { chosen = track.first }
            playing = true
        }
    }
    private func run() async {
        guard playing else { return }
        while let index = track.shown(chosen), let next = track.after(index) {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            guard playing else { return }
            chosen = next
        }
        playing = false
    }

    // MARK: Picture

    private func picture(_ index: Int) -> some View {
        let frame = reading.radarPictures[track.steps[index].time], words = message(frame)
        return ZStack {
            Color.rgb(0x10151D)
            if preview {
                // The same drawn rain as on the hourly radar, one step of its way per picture.
                let way = CGFloat(index - track.steps.count + 1)
                Image(decorative: RadarTerrain.band, scale: 1).resizable().interpolation(.medium)
                    .frame(width: RadarScale.picture, height: RadarScale.picture).offset(x: way * 3, y: way * -2.5)
            } else if let image = frame?.image {
                Image(decorative: image, scale: 1).resizable().interpolation(.medium).frame(width: RadarScale.picture, height: RadarScale.picture)
            }
            ForEach(RadarScale.rings(place.latitude), id: \.kilometers) { ring in
                Circle().stroke(Color.white.opacity(0.4), lineWidth: 1).frame(width: ring.radius * 2, height: ring.radius * 2)
                note("\(ring.kilometers) km", size: 11, height: 14, inset: 4).offset(y: -ring.radius)
            }
            Circle().fill(tint).frame(width: 8, height: 8).overlay { Circle().stroke(Color.white, lineWidth: 2).padding(-1) }
            if let words { note(words, size: 13, height: 24, inset: 10).offset(y: Self.field.height / 2 - 18) }
        }
        .frame(width: Self.field.width, height: Self.field.height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(orbitText("Radar görüntüsü, ", "Radar image, ") + place.displayName)
        .accessibilityValue([time(index), words].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(.isImage)
    }
    /// The field is dark on every finish, so its words are always light.
    private func note(_ words: String, size: CGFloat, height: CGFloat, inset: CGFloat) -> some View {
        Text(verbatim: words).font(.system(size: size, weight: .semibold)).foregroundStyle(Color.white).lineLimit(1).fixedSize()
            .padding(.horizontal, inset).frame(height: height).background(Color.rgb(0x10151D).opacity(0.8), in: Capsule())
    }
    /// An empty picture is no promise of dry weather, the city may lie outside the coverage.
    private func message(_ frame: RadarPicture?) -> String? {
        if preview { return nil }
        guard let frame, frame.image != nil else { return orbitText("Radar görüntüsü okunamadı", "Radar frame unavailable") }
        return frame.wet ? nil : orbitText("Bu görüntüde yağış izi yok", "No rain in this frame")
    }

    // MARK: Clock and timeline

    private func clock(_ index: Int) -> some View {
        let stamp = time(index), parts = PlaceText.parts(stamp), words = track.relation(index)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if let before = parts.before { Text(verbatim: before).workType(14, WorkInk.white, .semibold) }
                Text(verbatim: parts.figures).clockType(28, WorkInk.white, minimum: 1).workReading(stamp)
                if let after = parts.after { Text(verbatim: after).workType(14, WorkInk.white, .semibold) }
            }.fixedSize()
            ViewThatFits(in: .horizontal) {
                Text(verbatim: words.first ?? "")
                Text(verbatim: words.last ?? "")
            }.workType(12, WorkInk.gray, minimum: 0.92).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func timeline(_ index: Int) -> some View {
        let track = self.track
        let bars = HStack(spacing: 4) {
            ForEach(track.steps.indices, id: \.self) { step in
                bar(step, selected: step == index, available: track.steps[step].available)
            }
        }.frame(width: Self.field.width, height: 18)
        if preview { bars } else {
            bars.focusable(true, interactions: .edit).focusEffectDisabled().focused($focused).takesKeys($focused)
                .onChange(of: focused) { _, now in ring = now && NSApp?.currentEvent?.type == .keyDown }
                .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { press in
                    switch press.key {
                    case .home: move(track.first)
                    case .end: move(track.last)
                    case .leftArrow: move(track.before(index))
                    default: move(track.after(index))
                    }
                    return .handled
                }
                .onKeyPress(.space) {
                    play()
                    return .handled
                }
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).padding(.horizontal, -4).opacity(ring ? 1 : 0).allowsHitTesting(false) }
                .accessibilityElement()
                .accessibilityLabel(orbitText("Radar zamanı", "Radar time"))
                .accessibilityValue(time(index) + orbitText(", \(index + 1) / \(track.steps.count)", ", \(index + 1) of \(track.steps.count)"))
                .accessibilityAdjustableAction { way in move(way == .increment ? track.after(index) : track.before(index)) }
        }
    }
    /// Keeps the picture at the end of the row and at a gap.
    private func move(_ index: Int?) {
        ring = focused
        if let index { select(index) }
    }
    @ViewBuilder private func bar(_ step: Int, selected: Bool, available: Bool) -> some View {
        let shape = Capsule()
        let line = ZStack {
            if available { shape.fill(selected ? WorkInk.ice : WorkInk.track) }
            else { shape.strokeBorder(WorkInk.track, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
        }
        .frame(height: available && over == step ? 8 : 6).frame(maxWidth: .infinity).frame(height: 18).contentShape(Rectangle())
        .animation(steps ? nil : .easeOut(duration: 0.12), value: over == step).workChange(selected)
        if preview { line }
        else if available {
            line.onTapGesture { select(step) }.onHover { inside in
                if inside { over = step } else if over == step { over = nil }
            }.help(time(step))
        }
        else { line.help(orbitText("Görüntü yok", "No frame")) }
    }
}
