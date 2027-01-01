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

struct SensorStorage: View {
    let data: MeterReadings
    let compact: Bool
    @State private var page = 0
    @State var selection: MountedVolume?
    @State private var failed = false
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    private var count: Int { (data.disks.count + 1) / 2 }
    private var current: MeterReadings.Disk? {
        guard let selection else { return nil }
        return data.disks.first(where: selection.matches)
    }

    var body: some View {
        VStack(spacing: 4) {
            if !compact {
                HStack {
                    Text(orbitText("Depolama", "Storage")).font(.system(size: 16, weight: .bold))
                    Spacer()
                    if current != nil || failed { close }
                    else {
                        SystemPages(count: count, page: $page)
                        Text(SystemText.freeSpace).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                    }
                }
            }
            if data.disks.isEmpty || failed {
                HStack {
                    Text(data.volumesUnavailable || failed ? orbitText("Disk okunamadı", "Drive unavailable") :
                            orbitText("Disk bulunamadı", "No drives found"))
                    if compact && failed { close }
                }.font(.system(size: 13)).frame(maxHeight: .infinity)
            } else {
                HStack(spacing: compact ? 9 : 18) {
                    VStack(spacing: 3) {
                        SensorDriveArt().scaleEffect(compact ? 0.82 : 1)
                            .frame(width: compact ? 75 : 88, height: compact ? 63 : 75)
                        if current == nil && compact {
                            Text(SystemText.freeSpace).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                            SystemPages(count: count, page: $page)
                        }
                    }
                    if let selected = current { detail(selected) }
                    else {
                        VStack(spacing: compact ? 12 : 16) {
                            let first = max(0, min(count-1, page)) * 2
                            ForEach(first..<min(first+2, data.disks.count), id: \.self) { index in
                                row(data.disks[index], tint: index % 2 == 0 ? p.aqua : p.lilac)
                            }
                        }
                    }
                }.frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, compact ? 12 : 3).padding(.vertical, compact ? 6 : 3)
        .foregroundStyle(p.text).buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.78)
        .onChange(of: data.disks.compactMap(MountedVolume.init)) { _, mounted in
            if let selection, !mounted.contains(selection) { self.selection = nil }
            page = max(0, min(page, count - 1))
        }
    }

    private var close: some View {
        Button { selection = nil; failed = false } label: {
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                .frame(width: 23, height: 23).background(p.plate, in: Circle())
        }.accessibilityLabel(orbitText("Kapat", "Close"))
    }

    private func row(_ disk: MeterReadings.Disk, tint: Color) -> some View {
        return Button {
            selection = MountedVolume(disk)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                HStack(spacing: 3) {
                    Text(disk.name).truncationMode(.middle)
                    Spacer(minLength: 2)
                    Text(disk.freeLabel).monospacedDigit().foregroundStyle(tint).layoutPriority(1)
                }.font(.system(size: compact ? 12 : 13, weight: .semibold))
                if let fraction = disk.freeFraction {
                    SystemBar(value: fraction, color: tint, height: 6)
                        .id(disk.volumeID ?? disk.name)
                }
            }.contentShape(Rectangle())
        }.disabled(MountedVolume(disk) == nil)
            .accessibilityLabel(disk.spoken)
    }

    private func detail(_ disk: MeterReadings.Disk) -> some View {
        return VStack(alignment: .leading, spacing: compact ? 5 : 9) {
            HStack {
                Text(disk.name).font(.system(size: compact ? 14 : 16, weight: .bold)).truncationMode(.middle)
                Spacer(minLength: 3)
                if compact { close }
            }
            ViewThatFits(in: .horizontal) {
                if !compact { Text(disk.summary).fixedSize() }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(disk.detailLines, id: \.self) { line in
                        Text(line).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }.font(.system(size: compact ? 12 : 13, weight: .semibold)).foregroundStyle(p.lilac)
            if let url = disk.url, let id = disk.volumeID {
                SystemAction(label: orbitText("Finder’da aç", "Show in Finder"), prominent: true, height: compact ? 27 : 32) {
                    // Never open a replacement volume at an old mount path.
                    let fresh = URL(fileURLWithPath: url.path, isDirectory: true)
                    guard let verified = SystemReadings.disk(fresh), verified.volumeID == id,
                          NSWorkspace.shared.open(verified.id) else {
                        failed = true
                        selection = nil
                        return
                    }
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
    @Environment(\.colorScheme) private var scheme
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

    var body: some View {
        let rows = compact ? data.devices : data.connections.filter(group.matches)
        let limit = compact ? 4 : 3
        let count = (rows.count + limit - 1) / limit
        let start = max(0, min(page, count - 1)) * limit
        let palette = [p.aqua, p.lilac, p.warm, p.mint]
        VStack(spacing: compact ? 11 : 6) {
            HStack(spacing: 4) {
                Text(compact ? orbitText("Bağlı aygıtlar", "Connected devices") : orbitText("USB ve ekranlar", "USB & displays"))
                    .font(.system(size: 16, weight: .bold))
                Spacer(minLength: 2)
                if !compact {
                    SystemPages(count: count, page: $page)
                    if refresh != nil {
                        Button { chooseGroup.toggle() } label: {
                            HStack(spacing: 5) {
                                Text(group.name)
                                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                            }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                                .background(p.plate, in: Capsule())
                        }.buttonStyle(.plain)
                            .popover(isPresented: $chooseGroup) {
                                VStack(alignment: .leading, spacing: 5) {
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
                                            }.frame(height: 24).contentShape(Rectangle())
                                        }.buttonStyle(.plain)
                                    }
                                }.padding(12).frame(width: 154)
                            }
                    }
                }
                if let refresh {
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                            .frame(width: 24, height: 24).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(orbitText("Yenile", "Refresh"))
                }
            }
            if rows.isEmpty {
                let unknown = data.connectionsUnavailable || (compact && data.volumesUnavailable)
                Text(unknown ? orbitText("Aygıtlar okunamadı", "Devices unavailable") : orbitText("Aygıt bulunamadı", "No devices found"))
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(p.sub)
            }
            ForEach(start..<min(rows.count, start + limit), id: \.self) { index in
                let row = rows[index]
                let name = row.localizedName
                let value = row.localizedValue
                HStack(spacing: 11) {
                    Image(systemName: symbol(row)).font(.system(size: 18, weight: .medium))
                        .foregroundStyle(palette[index % 4]).frame(width: 31, height: 31)
                        .background(p.plate, in: RoundedRectangle(cornerRadius: 9))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(p.mint, lineWidth: row.fresh ? 1.5 : 0)
                                .readingChange(row.fresh)
                        }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(.system(size: 14, weight: .medium)).truncationMode(.middle)
                        if row.fresh {
                            Text(orbitText("Yeni", "New")).font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(p.mint)
                        }
                    }
                    Spacer(minLength: 2)
                    if let value {
                        Text(value).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub).layoutPriority(1)
                    }
                }.help([name, value].compactMap { $0 }.joined(separator: " · "))
            }
            Spacer(minLength: 0)
            if compact { SystemPages(count: count, page: $page) }
        }.padding(compact ? 14 : 2).lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(p.text)
            .onChange(of: rows) { _, latest in
                page = latest.first?.fresh == true ? 0 : min(page, max(0, count - 1))
            }
    }
}

struct SensorBackup: View {
    let backup: SystemReadings.Backup
    /// Why no date stands on the card.
    static func missing(_ backup: SystemReadings.Backup) -> String {
        backup.unset == true ? orbitText("Yedek diski seçilmemiş", "No backup disk chosen")
            : orbitText("Yedek tarihi alınamadı", "Backup date unavailable")
    }
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        VStack(alignment: .leading, spacing: 8) {
            Text("Time Machine").font(.system(size: 16, weight: .bold))
            HStack(spacing: 19) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 50, weight: .medium))
                    .foregroundStyle(InkColor.hex(0x91F5D2)).frame(width: 83, height: 83)
                    .background(InkColor.hex(0x103142), in: Circle())
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [InkColor.hex(0x8DECCF), InkColor.hex(0x147271)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 3))
                VStack(alignment: .leading, spacing: 8) {
                    Text(orbitText("Son yedek", "Last backup")).font(.system(size: 12)).foregroundStyle(p.sub)
                    Text(backup.last.map(SystemText.stamp) ?? "—").font(.system(size: 18, weight: .bold)).monospacedDigit()
                    if backup.running == true {
                        let percent = backup.percent.flatMap { (0...1).contains($0) ? $0 : nil }
                        HStack {
                            Text(orbitText("Yedekleniyor", "Backing up"))
                            Spacer()
                            if let percent { Text(SystemText.percent(percent)) }
                        }.font(.system(size: 14, weight: .medium)).foregroundStyle(p.mint)
                        if let percent { SystemBar(value: percent, color: p.mint) }
                    } else if backup.last == nil {
                        Text(Self.missing(backup)).font(.system(size: 13)).foregroundStyle(p.sub)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(5).frame(maxHeight: .infinity)
        }.padding(3).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.76)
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
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    var body: some View {
        VStack(spacing: 11) {
            Text(orbitText("Kamera ve mikrofon", "Camera & microphone")).font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                indicator(.camera, orbitText("Kamera", "Camera"), "video", privacy.camera, p.mint)
                Rectangle().fill(p.line).frame(width: 1, height: 102)
                indicator(.microphone, orbitText("Mikrofon", "Microphone"), "mic", privacy.microphone, p.warm)
            }
        }.padding(3).foregroundStyle(p.text)
        .onChange(of: privacy.camera.active) { _, on in if on != true && selected == .camera { selected = nil } }
        .onChange(of: privacy.microphone.active) { _, on in if on != true && selected == .microphone { selected = nil } }
    }

    @ViewBuilder private func indicator(_ input: Input, _ label: String, _ icon: String,
                                        _ signal: SensorPrivacy.Signal, _ tint: Color) -> some View {
        let active = signal.active == true
        let status = signal.active == nil ? orbitText("Durum bilinmiyor", "Status unknown") :
            active ? orbitText("Kullanımda", "In use") : orbitText("Kullanılmıyor", "Not in use")
        let duration = orbitText("Gözlenen süre", "Observed time")
        let symbol = symbol(icon, tint, active)
        let name = Text(label).font(.system(size: 14, weight: .semibold))
        if let time = signal.observedTime {
            let open = selected == input
            let subtitle = status + ", " + duration + ", " + time
            Button { selected = open ? nil : input } label: {
                VStack(spacing: 5) {
                    if open {
                        HStack(spacing: 6) {
                            Image(systemName: icon).foregroundStyle(tint)
                            name
                        }
                        Text(status).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                        Text(time).font(.system(size: 26, weight: .bold)).monospacedDigit().foregroundStyle(tint)
                        Text(duration).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                    } else {
                        symbol
                        name
                        Text(status + " · " + time).monospacedDigit().font(.system(size: 13, weight: .medium))
                            .foregroundStyle(tint)
                    }
                }.lineLimit(1).minimumScaleFactor(0.82).frame(maxWidth: .infinity).frame(height: 106)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel(label).accessibilityValue(subtitle)
                .accessibilityHint(open ? orbitText("Kapat", "Close") : duration)
        } else {
            VStack(spacing: 5) {
                symbol
                name
                Text(status).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.82).foregroundStyle(p.sub)
            }.frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label).accessibilityValue(status)
        }
    }

    private func symbol(_ icon: String, _ tint: Color, _ active: Bool) -> some View {
        Image(systemName: icon).font(.system(size: 23, weight: .medium))
            .foregroundStyle(active ? tint : p.sub).frame(width: 58, height: 58)
            .background(LinearGradient(colors: [p.line, p.plate], startPoint: .top, endPoint: .bottom), in: Circle())
            .overlay {
                if active {
                    Circle().inset(by: 4).stroke(tint, lineWidth: 1.5)
                    Circle().fill(tint).frame(width: 8, height: 8).offset(x: 21, y: -20)
                }
            }
    }
}
