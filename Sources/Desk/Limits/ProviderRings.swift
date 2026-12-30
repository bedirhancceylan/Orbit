import SwiftUI

extension Tile {
    var alternateLimit:LimitProvider? {
        get {
            guard let raw=options["limitsSecond"], let other=LimitProvider(rawValue:raw), other != limitProvider else{return nil}
            return other
        }
        set { options["limitsSecond"] = newValue == limitProvider ? nil:newValue?.rawValue }
    }
    var ringProviders:[LimitProvider] {
        guard let other=alternateLimit else{return [limitProvider]}
        if limitProvider == .claude && other == .codex {return [.codex,.claude]}
        return [limitProvider,other]
    }
    func chooseFirstLimit(_ value:LimitProvider) {
        let second=alternateLimit
        let previous=limitProvider
        limitProvider=value
        alternateLimit = second == value ? previous:second
    }
}

extension LimitReading {
    func weekly(at date:Date)->LimitWindowDisplay? {
        guard !isStale(at:date) else{return nil}
        let week=windows.firstIndex{$0.minutes==10080}.map{firstIndex+$0}
            ?? (unmeasured?.minutes == 10080 ? unmeasured?.index:nil)
        guard let week else{return nil}
        return presentation(at:date).first{$0.id==week}
    }
}

struct RingSelection:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Picker(orbitText("Sağlayıcı","Provider"),selection:Binding(get:{tile.limitProvider},set:tile.chooseFirstLimit)) {
            ForEach(LimitProvider.allCases) { Text($0.name).tag($0) }
        }
        Picker(orbitText("İkinci sağlayıcı","Second provider"),selection:$tile.alternateLimit) {
            Text(orbitText("Yok","None")).tag(nil as LimitProvider?)
            ForEach(LimitProvider.allCases.filter{$0 != tile.limitProvider}) { Text($0.name).tag(Optional($0)) }
        }
    }
}

/// Only the connected Codex account supplies allowance measurements. A
/// dashboard is an action, never a measured zero or a copy of another ring.
struct PairedLimits:View {
    let providers:[LimitProvider]
    let weekly:LimitWindowDisplay?
    let actionTitle:String?
    let live:Bool
    let select:(LimitProvider)->Void
    var date:Date = .now
    var retry:String?=nil
    var measured:Date?=nil
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        HStack(spacing:16) {
            ForEach(providers) { provider in
                let codex=provider == .codex
                let value=codex ? weekly:nil
                let title=codex ? "Chat":provider.name
                let caption=(codex || provider == .claude) ? orbitText("Haftalık","Weekly"):
                    provider == .cursor ? orbitText("Harcama","Spending"):orbitText("Kredi","Credits")
                let action=codex ? actionTitle:orbitText("Web’de aç","Open web")
                let tint=provider.ringTint
                Button {if !codex || retry == nil {select(provider)}} label:{
                    VStack(spacing:2) {
                        ZStack {
                            if codex {
                                QuotaWater(level:(value?.remaining ?? 0)/100,time:0.65,x:66,right:false,
                                           live:live && !reduced)
                                    .frame(width:132,height:144)
                            } else {
                                Circle().fill(tint.opacity(0.065))
                                    .overlay(Circle().strokeBorder(tint.opacity(0.44),lineWidth:1.5))
                                    .overlay(Circle().inset(by:4).strokeBorder(tint.opacity(0.13)))
                                    .frame(width:112,height:112)
                            }
                            if let action {
                                VStack(spacing:6) {
                                    Image(systemName:codex ? "person.crop.circle":"arrow.up.right")
                                        .font(.system(size:21,weight:.semibold)).foregroundStyle(tint)
                                    Text(action).font(.system(size:13,weight:.semibold))
                                }
                            } else if value?.refreshing == true {
                                Text(orbitText("Yenileniyor","Refreshing")).font(.system(size:14,weight:.semibold))
                            } else {
                                VStack(spacing:3) {
                                    Text(value?.percentage ?? "—").font(.system(size:29,weight:.bold,design:.rounded))
                                    if let retry {Text(retry).font(.system(size:11)).foregroundStyle(.orange)}
                                    else if let clock=LimitClock.remaining(until:value?.reset,at:date) {
                                        Text(clock).font(.system(size:12,weight:.semibold))
                                    }
                                }.monospacedDigit().frame(width:94).shadow(color:.black.opacity(0.65),radius:3)
                            }
                        }.frame(width:132,height:116)
                        Text(caption).font(.system(size:13,weight:.semibold)).foregroundStyle(tint)
                        Text(title).font(.system(size:15,weight:.bold))
                    }.frame(width:132,height:160).contentShape(Rectangle())
                }.buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(InkColor.white)
                .accessibilityLabel(provider.name + ", " + caption)
                .accessibilityValue(action ?? value?.percentage ?? orbitText("Ölçüm yok","No reading"))
                .help(codex ? [orbitText("Codex haftalık kalan hak","Codex weekly allowance remaining"),value?.renewal,
                                measured.map{LimitClock.age($0,at:date)}].compactMap{$0}.joined(separator:" · "):LimitProvider.usageAction)
            }
        }.frame(width:320,height:168).background(InkColor.black)
    }
}

extension LimitProvider {
    var ringTint:Color {
        switch self {
        case .codex:return InkColor.hex(0xf58ca6)
        case .claude:return InkColor.hex(0xffae8b)
        case .cursor:return InkColor.hex(0xc5a7ff)
        case .copilot:return InkColor.mint
        }
    }
}
