import SwiftUI

private extension OrbitPeerCircle.Person {
    var tint: Color { status == .study ? Color.rgb(0x86eed1) : status == .rest ? Color.rgb(0xffc080) : Color.rgb(0xb2b4be) }
    var text: String {
        if status == .study { return orbitText("Çalışıyor", "Studying") }
        if status == .rest { return orbitText("Molada", "On break") }
        return orbitText("Durum yok", "No status")
    }
    var symbol: String { status == .study ? "waveform" : status == .rest ? "cup.and.saucer.fill" : "minus" }
}

private struct OrbitPeerGlyph: View {
    let person: OrbitPeerCircle.Person
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Circle().stroke(person.tint.opacity(0.18), lineWidth: 1.5)
            Circle().trim(from: 0.07, to: person.status == nil ? 0.19 : 0.76)
                .stroke(person.tint, style: .init(lineWidth: 1.7, lineCap: .round)).rotationEffect(.degrees(-55))
            Image(systemName: person.symbol).font(.system(size: 12, weight: .semibold))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion && person.status == .study)
        }.foregroundStyle(person.tint).frame(width: 30, height: 30).accessibilityHidden(true)
    }
}

struct OrbitPeerStrip: View {
    @ObservedObject var circle: OrbitPeerCircle
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                ForEach(circle.people) { person in
                    VStack(spacing: 4) {
                        OrbitPeerGlyph(person: person)
                        Text(person.alias).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(person.text).font(.system(size: 11, weight: .medium)).foregroundStyle(person.tint)
                    }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).help(orbitText("Arkadaşlarını yönet", "Manage friends"))
    }
}

private struct OrbitPeerSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 7) {
                configuration.label.font(.callout.weight(.medium))
                Capsule()
                    .fill(configuration.isOn ? Color.rgb(0x91ecd5) : Color.rgb(0x454953))
                    .frame(width: 38, height: 22)
                    .overlay {
                        Circle().fill(configuration.isOn ? Color.rgb(0x10352b) : Color.white)
                            .frame(width: 16, height: 16).offset(x: configuration.isOn ? 8 : -8)
                    }
            }.frame(minHeight: 30).contentShape(Rectangle())
        }.buttonStyle(.plain)
         .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: configuration.isOn)
         .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

struct OrbitPeerPane: View {
    @ObservedObject var circle: OrbitPeerCircle
    var account: (() -> Void)?
    let close: () -> Void

    @State private var joining = false
    @State private var alias = ""
    @State private var ticket = ""
    @State private var copied = false
    @State private var details = false
    @State private var removing: UUID?
    @State private var adding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let accent = Color.rgb(0x91ecd5)
    private var line: Color { Color.white.opacity(0.12) }
    private var addingNew: Bool { adding || circle.people.isEmpty }

    private var desiredHeight: CGFloat {
        let compact: CGFloat
        if circle.offer != nil { compact = 394 }
        else if addingNew { compact = 353 + (joining ? 54 : 0) + (circle.people.isEmpty ? 0 : 31) }
        else { compact = 193 + CGFloat(circle.people.count) * 54 + (circle.full ? 0 : 32) }
        return min(compact + (account == nil ? 0 : 32) + (circle.issue == nil ? 0 : 45) + (details ? 162 : 0),
                   (NSScreen.main?.visibleFrame.height ?? 700) - 100)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "person.2.fill").foregroundStyle(accent)
                    .font(.system(size: 19)).frame(width: 40, height: 40)
                    .background(accent.opacity(0.11), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(orbitText("Yakınlar", "Close friends")).font(.system(size: 21, weight: .bold, design: .rounded))
                    Text(header).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").fontWeight(.semibold).frame(width: 28, height: 28)
                        .background(line, in: Circle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
                    .accessibilityLabel(orbitText("Kapat", "Close"))
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let problem = circle.issue {
                        Label(message(problem), systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(Color.rgb(0xffc080)).fixedSize(horizontal: false, vertical: true)
                    }
                    if let offer = circle.offer {
                        invitation(offer)
                    } else if addingNew {
                        entry
                    } else {
                        ForEach(circle.people) { person in row(person) }
                        if !circle.full {
                            Button { adding = true } label: {
                                Label(orbitText("Arkadaş ekle", "Add friend"), systemImage: "plus")
                                    .fontWeight(.semibold)
                            }.buttonStyle(.borderless).tint(accent)
                        }
                    }
                    Divider()
                    DisclosureGroup(isExpanded: $details) {
                        Text(orbitText(
                            "En fazla üç kişi ekleyebilirsin. Paylaşımı her arkadaş için ayrı açarsın. Sadece çalışma veya mola durumun görünür. Adlar ve süreler bu Mac’te kalır. Bağlantı kesilirse durumun en geç beş dakika içinde kaybolur. Ücretsiz ntfy.sh servisi IP adresini, rastgele kanal adını ve ileti saatini görebilir. Şifreli iletileri genellikle 12 saat saklar. Günlük sınır dolarsa güncellemeler bekler.",
                            "Add up to three friends. Enable sharing separately for each. Only study or break status is visible. Names and durations stay on this Mac. On disconnect, status expires within five minutes. The free ntfy.sh relay can see your IP, random topic and message times. It usually caches encrypted packets for 12 hours. Daily limits can delay updates."
                        )).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    } label: {
                        Label(orbitText("Neler paylaşılır?", "What gets shared?"), systemImage: "lock.shield")
                            .font(.callout.weight(.medium))
                    }
                    if let account {
                        Button(action: account) {
                            Label(orbitText("Özel sunucu ve hesap", "Private server and account"), systemImage: "server.rack")
                        }.buttonStyle(.borderless).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
        }
        .frame(width: 374, height: desiredHeight)
        .background(Color.rgb(0x111417)).environment(\.colorScheme, .dark).tint(accent)
        .buttonStyle(.automatic)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: circle.people.map(\.id))
        .onChange(of: circle.offer) { _, offer in
            if offer == nil { adding = false; copied = false }
        }
    }

    private var header: String {
        if circle.offer != nil { return orbitText("Tek kullanımlık davet", "Single-use invite") }
        if circle.people.isEmpty { return orbitText("Hesap gerekmez · Uçtan uca şifreli", "No account · End-to-end encrypted") }
        if !circle.connected { return orbitText("Bağlanıyor…", "Connecting…") }
        let count = circle.people.filter(\.sharing).count
        return count > 0 ? orbitText("\(count) kişiyle paylaşıyorsun", "Sharing with \(count)") : orbitText("Paylaşım kapalı", "Sharing off")
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $joining) {
                Text(orbitText("Davet oluştur", "Create invite")).tag(false)
                Text(orbitText("Davetim var", "Use invite")).tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            TextField(orbitText("Arkadaşının adı", "Friend’s name"), text: $alias)
                .textFieldStyle(.plain).padding(12).background(line, in: RoundedRectangle(cornerRadius: 11))
                .onChange(of: alias) { _, value in alias = String(value.prefix(28)) }
            if joining {
                SecureField(orbitText("Davet kodunu yapıştır", "Paste invitation code"), text: $ticket)
                    .textFieldStyle(.plain).padding(12).background(line, in: RoundedRectangle(cornerRadius: 11))
                    .onChange(of: ticket) { _, value in ticket = String(value.prefix(128)) }
            }
            Text(orbitText("Adı yalnız sen görürsün. Eşleştiğinde paylaşım kapalı başlar.", "Only you see this name. Turn on sharing after pairing."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            primary(joining ? orbitText("İstek gönder", "Send request") : orbitText("Kod oluştur", "Create code")) {
                if joining ? circle.join(ticket, alias: alias) : circle.invite(alias: alias) {
                    alias = ""; ticket = ""; copied = false
                }
            }.disabled(alias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (joining && ticket.isEmpty))
            if !circle.people.isEmpty {
                Button(orbitText("Geri", "Back")) { adding = false; ticket = "" }.buttonStyle(.borderless)
            }
        }
    }

    @ViewBuilder private func invitation(_ offer: OrbitPeerCircle.Offer) -> some View {
        HStack {
            Text(offer.alias).font(.headline).lineLimit(1)
            Spacer()
            Text(timerInterval: Date.distantPast...offer.expiry, countsDown: true)
                .font(.callout.monospacedDigit()).foregroundStyle(accent).frame(width: 68, alignment: .trailing)
                .accessibilityLabel(orbitText("Davetin kalan süresi", "Time left to pair"))
        }
        if let ticket = offer.ticket {
            Text(orbitText("Kodu özel bir mesajla arkadaşına gönder. Ardından ikinizde de aynı altı rakamı gördüğünü kontrol et.",
                           "Send the code in a private message. Then check that you both see the same six digits."))
                .fixedSize(horizontal: false, vertical: true)
            primary(copied ? orbitText("Kopyalandı", "Copied") : orbitText("Daveti kopyala", "Copy invitation")) {
                let clipboard = NSPasteboard.general
                let item = NSPasteboardItem()
                item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
                item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
                item.setString(ticket, forType: .string)
                clipboard.clearContents()
                copied = clipboard.writeObjects([item])
            }
        } else if let check = offer.check {
            Text(check).font(.system(size: 38, weight: .semibold, design: .rounded).monospacedDigit())
                .tracking(6).foregroundStyle(accent).frame(maxWidth: .infinity).padding(.vertical, 10)
                .accessibilityLabel(check.map(String.init).joined(separator: " "))
            Text(offer.issuer ?
                 orbitText("Rakamları arkadaşınla karşılaştır. Yalnızca aynıysa onayla.", "Compare digits with your friend. Accept only if they match.") :
                    orbitText("Arkadaşın bu rakamları doğruladığında eşleşeceksiniz.", "Your friend needs to confirm these digits before you pair."))
                .fixedSize(horizontal: false, vertical: true)
            if offer.issuer { primary(orbitText("Rakamlar aynı, onayla", "Digits match, accept")) { circle.approve() } }
        }
        Button(orbitText("Vazgeç", "Cancel")) { circle.cancel() }.buttonStyle(.borderless).foregroundStyle(.secondary)
    }

    private func row(_ person: OrbitPeerCircle.Person) -> some View {
        HStack(spacing: 10) {
            OrbitPeerGlyph(person: person)
            VStack(alignment: .leading, spacing: 4) {
                Text(person.alias).lineLimit(1).font(.headline)
                Text(person.text).font(.caption).foregroundStyle(person.tint)
            }
            Spacer(minLength: 6)
            if removing == person.id {
                Button(orbitText("Çıkar", "Remove"), role: .destructive) { circle.remove(person.id); removing = nil }
                Button(orbitText("İptal", "Cancel")) { removing = nil }
            } else {
                Toggle(orbitText("Paylaş", "Share"), isOn: Binding(
                    get: { person.sharing },
                    set: { circle.share($0, with: person.id) }))
                    .toggleStyle(OrbitPeerSwitch())
                    .accessibilityLabel(orbitText("\(person.alias) ile durumunu paylaş", "Share status with \(person.alias)"))
                Button { removing = person.id } label: {
                    Image(systemName: "person.fill.xmark").frame(width: 24, height: 26)
                }.buttonStyle(.plain).foregroundStyle(.secondary).help(orbitText("Arkadaşlıktan çıkar", "Remove friend"))
            }
        }.padding(.vertical, 4)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.black)
                .frame(maxWidth: .infinity).frame(height: 38).background(accent, in: Capsule())
        }.buttonStyle(.plain)
    }

    private func message(_ issue: OrbitPeerCircle.Issue) -> String {
        switch issue {
        case .invalid: return orbitText("Kod geçersiz veya süresi doldu.", "Invalid or expired code.")
        case .name: return orbitText("Farklı bir ad gir.", "Choose another name.")
        case .full: return orbitText("En fazla üç arkadaş ekleyebilirsin.", "You can add up to three friends.")
        case .expired: return orbitText("Davet sona erdi.", "Invitation expired.")
        case .declined: return orbitText("İstek iptal edildi.", "Request cancelled.")
        case .disconnected: return orbitText("Bağlantı kesildi. Yeniden deniyoruz.", "Connection lost. Retrying.")
        case .storage: return orbitText("Eşleşmeler kaydedilemedi. Orbit’i yeniden aç.", "Couldn’t save pairings. Reopen Orbit.")
        case .limited: return orbitText("Günlük sınıra ulaşıldı. Paylaşım bekliyor.", "Rate limit reached. Sharing is waiting.")
        case .removed: return orbitText("Bir eşleşme kaldırıldı.", "A pairing was removed.")
        }
    }
}
