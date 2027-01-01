import SwiftUI

struct SensorDriveArt: View {
    var body: some View {
        ZStack {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(InkColor.hex(0x192239)).frame(width: 88, height: 75)
            shape.fill(LinearGradient(colors: [InkColor.hex(0x97A4DC), InkColor.hex(0x3B5382)],
                                      startPoint: .top, endPoint: .bottom))
                .frame(width: 88, height: 65).offset(y: -5)
            shape.fill(LinearGradient(colors: [InkColor.hex(0x90BFEA), InkColor.hex(0x677AA8)],
                                      startPoint: .top, endPoint: .bottom))
                .frame(width: 82, height: 59).offset(y: -5)
            ZStack {
                Circle().fill(LinearGradient(colors: [InkColor.hex(0xD8F0FF), InkColor.hex(0x91A2EC)],
                                             startPoint: .leading, endPoint: .trailing))
                    .overlay(Circle().strokeBorder(InkColor.hex(0x415780), lineWidth: 2))
                Circle().fill(InkColor.hex(0x5369A6)).frame(width: 16)
                Circle().fill(InkColor.hex(0xD6F3FF)).frame(width: 6)
                Capsule().fill(InkColor.hex(0x2B3C6E)).frame(width: 23, height: 4)
                    .rotationEffect(.degrees(34)).offset(x: 18, y: 11)
                Capsule().fill(.white).frame(width: 21, height: 2)
                    .rotationEffect(.degrees(34)).offset(x: 18, y: 10)
            }.frame(width: 44, height: 44).offset(y: -6)
            Capsule().fill(InkColor.hex(0x090F20)).frame(width: 28, height: 3).offset(x: -18, y: 32)
            Circle().fill(InkColor.hex(0x91F5D2)).frame(width: 4, height: 4).offset(x: 30, y: 32)
        }.frame(width: 88, height: 75).accessibilityHidden(true)
    }
}

extension MeterReadings.Disk {
    /// Standalone storage always describes free space. Never reconstruct
    /// a ratio by parsing an old label or reversing a rounded percentage.
    var freeFraction: Double? {
        guard let free, let total, total > 0, (0...total).contains(free) else { return nil }
        return Double(free) / Double(total)
    }
    var freeLabel: String {
        if let free { return free < 0 ? "—" : SystemText.bytes(free) }
        return available.isEmpty ? "—" : available
    }
    var detailLines: [String] {
        let freeText = freeLabel + orbitText(" boş", " free")
        guard let total, total > 0, freeFraction != nil else { return [freeText] }
        return [freeText, SystemText.bytes(total) + orbitText(" toplam", " total")]
    }
    var summary: String { detailLines.joined(separator: " · ") }
    var spoken: String {
        let full = name + ", " + summary
        guard let fraction = freeFraction else { return full }
        return full + ", " + OrbitFormat.current.percent(fraction * 100, digits: 1) + orbitText(" boş", " free")
    }
}

/// The same mount point may hold a different volume after unplugging,
/// and cloned volumes may share a UUID. A detail always needs both keys.
struct MountedVolume: Equatable {
    let id: String
    let path: String?
    init?(_ disk: MeterReadings.Disk) {
        guard let id = disk.volumeID, !id.isEmpty else { return nil }
        self.id = id
        path = disk.url?.path
    }
    func matches(_ disk: MeterReadings.Disk) -> Bool {
        id == disk.volumeID && path == disk.url?.path
    }
}

/// Names for the rows of a list. Two of the same kind keep two names, so a row that comes or leaves moves its neighbours.
enum RowKeys {
    static func unique(_ keys: [String]) -> [String] {
        var seen = [String: Int]()
        return keys.map { key in
            let before = seen[key, default: 0]
            seen[key] = before + 1
            return before == 0 ? key : key + " #" + String(before)
        }
    }
}

/// One row of a list that comes as a wave, with the first one in the lead.
struct RowWave: ViewModifier, Animatable {
    /// Where the arrival of the card stands.
    var run: Double
    let index: Int
    let count: Int
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    func body(content: Content) -> some View {
        let share = CardArrival.share(run, index, of: count)
        content.opacity(share).offset(y: 8 * (1 - share))
    }
}

struct SensorStorage: View {
    let data: MeterReadings
    let compact: Bool
    @State private var page = 0
    @State var selection: MountedVolume?
    @State private var failed = false
    @State private var way = PageWay()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    private var count: Int { (data.disks.count + 1) / 2 }
    private var first: Int { max(0, min(count - 1, page)) * 2 }
    private var current: MeterReadings.Disk? {
        guard let selection else { return nil }
        return data.disks.first(where: selection.matches)
    }
    /// Less than a tenth is free, which is worth a look.
    nonisolated static func scarce(_ free: Double?) -> Bool { free.map { $0 < 0.1 } ?? false }

    var body: some View {
        Group {
            if compact { card.cardInset().inCardPoints(.wide) }
            // The card of a tool already leaves 16 points around its content.
            else { card.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).padding(.bottom, CardLook.inset - WidgetSize.inset) }
        }
        .foregroundStyle(p.text).buttonStyle(CardPress())
        .onChange(of: data.disks.compactMap(MountedVolume.init)) { _, mounted in
            if let selection, !mounted.contains(selection) { self.selection = nil }
            page = max(0, min(page, count - 1))
        }
    }

    private var card: some View {
        Arriving(ready: !data.disks.isEmpty) { run in
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    if let current { Text(current.name).cardText(.title, p.text).truncationMode(.middle) }
                    else if compact { Text(SystemText.freeSpace).cardText(.label, p.sub) }
                    else { Text(Kind.disks.localizedToolName).cardText(.title, p.text) }
                    Spacer(minLength: 0)
                    if current != nil || failed { close }
                    else {
                        SystemPages(count: count, page: Binding(get: { page }, set: { turn($0) }))
                        if !compact && !data.disks.isEmpty {
                            Text(orbitText("Boş / Toplam", "Free / Total")).cardText(.label, p.sub)
                        }
                    }
                }.frame(height: 20).padding(.top, -2)
                Spacer(minLength: 0)
                if data.disks.isEmpty || failed {
                    Text(data.volumesUnavailable || failed ? orbitText("Disk okunamadı", "Drive unavailable") : orbitText("Disk bulunamadı", "No drives found"))
                        .cardText(.title, p.text)
                    Spacer(minLength: 0)
                } else {
                    HStack(spacing: 16) {
                        // Storage illustrates free space. Volumes uses the whole row for the drive and its capacity.
                        if compact { SensorDriveArt() }
                        ZStack(alignment: .leading) {
                            if let current { detail(current).transition(PagePassage(way: way)) }
                            else { list(run).id(first).transition(PagePassage(way: way)) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 82)
                }
            }
        }
    }

    /// The next page comes from the side of its dot, a drive from the right, and the list from where it went.
    private func move(_ side: CGFloat, _ change: () -> Void) {
        way.side = side
        withTransaction(PagePassage.change(still: reduced, after: NSApp?.currentEvent?.type), change)
    }
    private func turn(_ next: Int) { move(next < page ? -1 : 1) { page = next } }

    private var close: some View {
        Button { move(-1) { selection = nil; failed = false } } label: {
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }.accessibilityLabel(orbitText("Kapat", "Close")).help(orbitText("Kapat", "Close")).padding(.trailing, -9)
    }

    private func list(_ run: Double) -> some View {
        let keys = RowKeys.unique(data.disks.map { $0.volumeID ?? $0.name }), last = min(first + 2, data.disks.count)
        let rows = Array(zip(keys, data.disks))[first..<last], single = data.disks.count == 1
        return VStack(spacing: 20) {
            ForEach(Array(rows.enumerated()), id: \.element.0) { index, row in
                Button { move(1) { selection = MountedVolume(row.1) } } label: {
                    Group {
                        if single { lead(row.1, run) } else { line(row.1, run) }
                    }.contentShape(Rectangle())
                }.disabled(MountedVolume(row.1) == nil).accessibilityLabel(row.1.spoken)
                    .modifier(RowWave(run: run, index: index, count: rows.count))
                    .transition(.offset(x: PagePassage.room).combined(with: .opacity))
            }
        }.animation(CardLook.travel(reduced: reduced), value: keys)
    }
    private func bar(_ disk: MeterReadings.Disk, _ run: Double, height: CGFloat) -> some View {
        SystemBar(value: disk.freeFraction, color: Self.scarce(disk.freeFraction) ? p.warm : p.lilac, height: height, run: run)
            .id(disk.volumeID ?? disk.name)
    }
    @ViewBuilder private func capacity(_ disk: MeterReadings.Disk) -> some View {
        if !compact, let total = disk.total, disk.freeFraction != nil {
            Text("/ " + SystemText.bytes(total)).cardText(.label, p.sub).layoutPriority(1)
        }
    }
    private func line(_ disk: MeterReadings.Disk, _ run: Double) -> some View {
        VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(disk.name).cardText(.label, p.sub).truncationMode(.middle)
                Spacer(minLength: 0)
                Text(disk.freeLabel).cardText(.title, Self.scarce(disk.freeFraction) ? p.warm : p.text).layoutPriority(1)
                capacity(disk)
            }
            if disk.freeFraction != nil { bar(disk, run, height: 6) }
        }
    }
    /// The only drive of a Mac has the whole card for its number.
    private func lead(_ disk: MeterReadings.Disk, _ run: Double) -> some View {
        let parts = disk.freeLabel.split(separator: " ").map(String.init), unit = parts.count > 1 ? parts[1] : ""
        let sizes: [String: Double] = ["TB": 1e12, "GB": 1e9, "MB": 1e6, "kB": 1e3]
        let free = Double(disk.free ?? 0) / (sizes[unit] ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text(disk.name).cardText(.label, p.sub).truncationMode(.middle)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CardNumber(run: run, value: free, unit: unit, color: Self.scarce(disk.freeFraction) ? p.warm : p.text, quiet: p.sub) {
                    // It counts in whole numbers and ends with the same words as everywhere.
                    $0 == free ? parts.first ?? "—" : OrbitFormat.current.number($0)
                }
                capacity(disk)
            }.padding(.top, 4)
            Spacer(minLength: 0)
            if disk.freeFraction != nil { bar(disk, run, height: 8) }
        }
    }

    private func detail(_ disk: MeterReadings.Disk) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(disk.detailLines.enumerated()), id: \.offset) { index, line in
                Text(line).cardText(.label, index == 0 ? p.text : p.sub)
            }
            Spacer(minLength: 0)
            if let url = disk.url, let id = disk.volumeID {
                Button {
                    // Never open a replacement volume at an old mount path.
                    let fresh = URL(fileURLWithPath: url.path, isDirectory: true)
                    guard let verified = SystemReadings.disk(fresh), verified.volumeID == id,
                          NSWorkspace.shared.open(verified.id) else {
                        failed = true
                        selection = nil
                        return
                    }
                } label: {
                    Text(orbitText("Finder’da aç", "Show in Finder")).cardText(.label, p.onMint).frame(maxWidth: .infinity).frame(height: 36)
                        .background(p.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }
            }
        }
    }
}

extension MeterReadings.Device {
    var localizedName: String {
        if icon == .display && name == "Harici ekran" { return orbitText("Harici ekran", "External display") }
        if icon == .plug { return orbitText("Adaptör", "Adapter") }
        return name
    }
    var localizedValue: String? {
        switch icon {
        case .display: return details.isEmpty ? "—" : details
        case .plug: return details.hasSuffix(" W kapasite") ? String(details.dropLast(" kapasite".count)) : "—"
        case .hub, .usb:
            guard let speed = details.components(separatedBy: " · ").dropFirst().first else { return "—" }
            return "USB · " + speed.replacingOccurrences(of: "1.5", with: OrbitFormat.current.number(1.5, digits: 1))
        case .disk:
            if let free { return SystemText.bytes(free) + orbitText(" boş", " free") }
            if details.hasSuffix(" free") {
                return String(details.dropLast(5)) + orbitText(" boş", " free")
            }
            return details
        default: return nil
        }
    }
}

struct SensorDevices: View {
    let data: MeterReadings
    let compact: Bool
    var refresh: (() -> Void)?
    @State private var page = 0
    @State private var way = PageWay()
    /// How often the arrow has gone round.
    @State private var turns = 0.0
    @State private var over = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    enum DeviceGroup: CaseIterable {
        case all, usb, display, power
        var name: String {
            switch self {
            case .all: return orbitText("Tümü", "All")
            case .usb: return "USB"
            case .display: return orbitText("Ekran", "Display")
            case .power: return orbitText("Adaptör", "Adapter")
            }
        }
        func matches(_ item: MeterReadings.Device) -> Bool {
            switch self {
            case .all: return true
            case .usb: return item.icon == .usb || item.icon == .hub
            case .display: return item.icon == .display
            case .power: return item.icon == .plug
            }
        }
    }
    @State private var group = DeviceGroup.all
    @State private var chooseGroup = false
    private func symbol(_ row: MeterReadings.Device) -> String {
        switch row.icon {
        case .display: return "display"
        case .disk: return "externaldrive"
        case .hub: return "externaldrive.connected.to.line.below"
        case .plug: return "powerplug"
        case .battery: return "battery.100"
        case .usb:
            let name = row.name.lowercased()
            if name.contains("mouse") || name.contains("fare") { return "computermouse" }
            if name.contains("keyboard") || name.contains("klavye") { return "keyboard" }
            return "cable.connector"
        }
    }

    /// What makes a row the same device. Its speed or its free space may change.
    nonisolated static func key(_ row: MeterReadings.Device) -> String {
        [row.name, "\(row.icon)", row.service.map { String($0) } ?? ""].joined(separator: " ")
    }
    private var rows: [MeterReadings.Device] { compact ? data.devices : data.connections.filter(group.matches) }
    private var limit: Int { compact ? 4 : 3 }
    private var count: Int { (rows.count + limit - 1) / limit }
    private var first: Int { max(0, min(page, count - 1)) * limit }

    var body: some View {
        Group {
            if compact { card.cardInset().inCardPoints(.square) }
            // The card of a tool already leaves 16 points around its content.
            else { card.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).padding(.bottom, CardLook.inset - WidgetSize.inset) }
        }.foregroundStyle(p.text).buttonStyle(CardPress())
            .onChange(of: rows) { _, latest in
                page = latest.first?.fresh == true ? 0 : min(page, max(0, count - 1))
            }
    }

    private var card: some View {
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                header.frame(height: 20).padding(.top, -2)
                if rows.isEmpty {
                    let unknown = data.connectionsUnavailable || (compact && data.volumesUnavailable)
                    Text(unknown ? orbitText("Aygıtlar okunamadı", "Devices unavailable") : orbitText("Aygıt bulunamadı", "No devices found"))
                        .cardText(.label, p.sub).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
                } else {
                    ZStack(alignment: .top) {
                        list(run).id(first).transition(PagePassage(way: way))
                    }.padding(.top, compact ? 22 : 13)
                }
                Spacer(minLength: 0)
                // The dots stand in the middle of a taller place for the pointer.
                if compact { pages.padding(.bottom, -6) }
            }
        }
    }

    private var pages: some View {
        SystemPages(count: count, page: Binding(get: { page }, set: { next in
            way.side = next < page ? -1 : 1
            withTransaction(PagePassage.change(still: reduced, after: NSApp?.currentEvent?.type)) { page = next }
        }))
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text(compact ? orbitText("Bağlı aygıtlar", "Connected devices") : orbitText("USB ve ekranlar", "USB & displays")).cardText(.title, p.text)
            Spacer(minLength: 4)
            if !compact {
                pages
                if refresh != nil { chooser }
            }
            if let refresh {
                Button {
                    withAnimation(CardLook.travel(reduced: reduced)) { turns += 1 }
                    refresh()
                } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                        .rotationEffect(.degrees(turns * 360)).frame(width: 28, height: 28).contentShape(Rectangle())
                }.accessibilityLabel(orbitText("Yenile", "Refresh")).help(orbitText("Yenile", "Refresh")).padding(.trailing, -7)
            }
        }
    }

    private var chooser: some View {
        Button { chooseGroup.toggle() } label: {
            HStack(spacing: 4) {
                Text(group.name).cardText(.label, over ? p.text : p.sub)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(p.sub)
            }.fixedSize().padding(.horizontal, 6).frame(height: 28).contentShape(Rectangle())
        }.onHover { over = $0 }.animation(CardLook.motion(.press, reduced: reduced), value: over)
            .popover(isPresented: $chooseGroup) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(DeviceGroup.allCases, id: \.self) { item in
                        Button {
                            group = item
                            page = 0
                            chooseGroup = false
                        } label: {
                            HStack {
                                Text(item.name)
                                Spacer()
                                if item == group { Image(systemName: "checkmark") }
                            }.font(CardLook.Role.label.font).frame(height: 24).contentShape(Rectangle())
                        }.buttonStyle(CardPress()).accessibilityAddTraits(item == group ? [.isSelected] : [])
                    }
                }.padding(12).frame(width: 154)
            }
    }

    /// A device that connects slides in and the others make room. One that leaves closes its gap.
    private func list(_ run: Double) -> some View {
        let all = rows, keys = RowKeys.unique(all.map(Self.key)), last = min(first + limit, all.count)
        let shown = Array(Array(zip(keys, all))[first..<last])
        return VStack(spacing: compact ? (count > 1 ? 13 : 21) : 8) {
            ForEach(Array(shown.enumerated()), id: \.element.0) { index, row in
                line(row.1).modifier(RowWave(run: run, index: index, count: shown.count))
                    .transition(.offset(x: PagePassage.room).combined(with: .opacity))
            }
        }.animation(CardLook.travel(reduced: reduced), value: keys)
    }

    private func line(_ row: MeterReadings.Device) -> some View {
        let name = row.localizedName, value = row.localizedValue, side: CGFloat = compact ? 44 : 28
        let plate = RoundedRectangle(cornerRadius: compact ? 12 : 9, style: .continuous)
        return HStack(spacing: 12) {
            Image(systemName: symbol(row)).font(.system(size: compact ? 18 : 13, weight: .medium)).foregroundStyle(p.text)
                .frame(width: side, height: side).background(p.plate, in: plate)
                .overlay { plate.strokeBorder(p.mint, lineWidth: 1.5).opacity(row.fresh ? 1 : 0) }
            if compact {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).cardText(.title, p.text).truncationMode(.middle)
                    if let value { Text(value).cardText(.label, p.sub) }
                }
                Spacer(minLength: 0)
                if row.fresh { fresh.transition(.opacity) }
            } else {
                Text(name).cardText(.label, p.text).truncationMode(.middle)
                if row.fresh { fresh.transition(.opacity) }
                Spacer(minLength: 0)
                if let value { Text(value).cardText(.label, p.sub).layoutPriority(1) }
            }
        }
        .frame(height: side).animation(CardLook.motion(.change, reduced: reduced), value: row.fresh)
        .accessibilityElement(children: .combine)
        .help([name, value].compactMap { $0 }.joined(separator: " · "))
    }
    private var fresh: some View { Text(orbitText("Yeni", "New")).cardText(.label, p.mint).fixedSize() }
}

struct SensorBackup: View {
    let backup: SystemReadings.Backup
    /// Why no date stands on the card.
    static func missing(_ backup: SystemReadings.Backup) -> String {
        backup.unset == true ? orbitText("Yedek diski seçilmemiş", "No backup disk chosen")
            : orbitText("Yedek tarihi alınamadı", "Backup date unavailable")
    }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    private var percent: Double? { backup.running == true ? backup.percent.flatMap { (0...1).contains($0) ? $0 : nil } : nil }

    var body: some View {
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                Text("Time Machine").cardText(.label, p.sub)
                Spacer(minLength: 0)
                HStack(spacing: 16) {
                    clock
                    VStack(alignment: .leading, spacing: 4) {
                        Text(orbitText("Son yedek", "Last backup")).cardText(.note, p.faint)
                        Text(backup.last.map(SystemText.stamp) ?? "—").cardText(.title, p.text)
                            .contentTransition(.opacity).animation(CardLook.motion(.change, reduced: reduced), value: backup.last)
                        if backup.last == nil, backup.running != true { Text(Self.missing(backup)).cardText(.label, p.sub) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                if backup.running == true { progress(run).transition(.opacity) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).padding(.bottom, CardLook.inset - WidgetSize.inset)
            .animation(CardLook.motion(.change, reduced: reduced), value: backup.running)
    }

    private var clock: some View {
        Image(systemName: "clock.arrow.circlepath").font(.system(size: 24, weight: .medium)).foregroundStyle(backup.running == true ? p.mint : p.sub)
            .frame(width: 52, height: 52).background(p.plate, in: Circle()).accessibilityHidden(true)
    }
    /// Only while macOS really writes a backup.
    private func progress(_ run: Double) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(orbitText("Yedekleniyor", "Backing up")).cardText(.label, p.text)
                Spacer(minLength: 0)
                if let percent { RollingDigits(text: SystemText.percent(percent), height: 16, down: false, still: reduced).cardText(.label, p.text) }
            }
            if let percent { SystemBar(value: percent, color: p.mint, height: 6, run: run) }
        }
    }
}

extension SensorPrivacy.Signal {
    var observedTime: String? {
        guard active == true, seconds.isFinite, seconds >= 0, seconds < Double(Int.max) else { return nil }
        let elapsed = Int(seconds)
        let minutes = String(format: "%02d:%02d", elapsed / 60 % 60, elapsed % 60)
        guard elapsed >= 3_600 else { return minutes }
        return String(format: "%02ld:", elapsed / 3_600) + minutes
    }
}

struct SensorPrivacyFace: View {
    enum Input { case camera, microphone }
    let privacy: SensorPrivacy
    @State var selected: Input?
    @State private var over: Input?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    var body: some View {
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                Text(orbitText("Kamera ve mikrofon", "Camera & microphone")).cardText(.title, p.text)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    // Green and orange are the lights that macOS itself shows for the two.
                    indicator(.camera, orbitText("Kamera", "Camera"), "video", privacy.camera, p.mint).modifier(RowWave(run: run, index: 0, count: 2))
                    Rectangle().fill(p.plate).frame(width: 1, height: 88)
                    indicator(.microphone, orbitText("Mikrofon", "Microphone"), "mic", privacy.microphone, p.warm).modifier(RowWave(run: run, index: 1, count: 2))
                }
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).padding(.bottom, CardLook.inset - WidgetSize.inset - 4)
            .foregroundStyle(p.text)
            .onChange(of: privacy.camera.active) { _, on in if on != true && selected == .camera { selected = nil } }
            .onChange(of: privacy.microphone.active) { _, on in if on != true && selected == .microphone { selected = nil } }
    }

    /// One view for both states, so the ring can draw itself and go back. Only an input in use has something to open.
    private func indicator(_ input: Input, _ label: String, _ icon: String, _ signal: SensorPrivacy.Signal, _ tint: Color) -> some View {
        let active = signal.active == true, time = signal.observedTime, open = time != nil && selected == input
        let status = signal.active == nil ? orbitText("Durum bilinmiyor", "Status unknown") :
            active ? orbitText("Kullanımda", "In use") : orbitText("Kullanılmıyor", "Not in use")
        let duration = orbitText("Gözlenen süre", "Observed time")
        return Button { show(open ? nil : input) } label: {
            ZStack {
                if open, let time {
                    observed(label, time, duration, tint).transition(.scale(scale: 0.96).combined(with: .opacity))
                } else {
                    VStack(spacing: 2) {
                        symbol(icon, tint, active, time != nil && over == input).padding(.bottom, 6)
                        Text(label).cardText(.label, p.text)
                        line(status, time).cardText(.note, active ? tint : p.faint)
                    }.transition(.scale(scale: 0.96).combined(with: .opacity))
                }
            }.frame(maxWidth: .infinity).frame(height: 100).contentShape(Rectangle())
        }.buttonStyle(CardPress()).disabled(time == nil).onHover { over = $0 ? input : over == input ? nil : over }
            .accessibilityRepresentation {
                if let time {
                    Button(label) { show(open ? nil : input) }.accessibilityValue(status + ", " + duration + ", " + time)
                        .accessibilityHint(open ? orbitText("Kapat", "Close") : duration)
                } else { Text(label).accessibilityValue(status) }
            }
    }
    private func show(_ next: Input?) { withAnimation(CardLook.motion(.change, reduced: reduced)) { selected = next } }
    private func observed(_ label: String, _ time: String, _ duration: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Text(label).cardText(.label, p.sub)
            digits(time, 28).cardText(.figure, tint)
            Text(duration).cardText(.note, p.faint)
        }
    }
    private func line(_ status: String, _ time: String?) -> some View {
        HStack(spacing: 0) {
            Text(time == nil ? status : status + " · ")
            if let time { digits(time, 15) }
        }
    }
    private func digits(_ time: String, _ height: CGFloat) -> some View { RollingDigits(text: time, height: height, down: false, still: reduced) }

    /// The ring draws itself when a program starts to listen or to look, and goes the same way back.
    private func symbol(_ icon: String, _ tint: Color, _ active: Bool, _ raised: Bool) -> some View {
        Image(systemName: icon).font(.system(size: 21, weight: .medium))
            .foregroundStyle(active ? tint : p.sub).frame(width: 52, height: 52)
            .background(raised ? p.line : p.plate, in: Circle())
            .overlay { Circle().inset(by: 1).trim(from: 0, to: active ? 1 : 0).stroke(tint, style: .init(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(-90)) }
            .animation(CardLook.travel(reduced: reduced), value: active)
            .animation(CardLook.motion(.press, reduced: reduced), value: raised)
    }
}
