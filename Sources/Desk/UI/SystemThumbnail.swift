import SwiftUI

/// Inert catalog artwork. No Tile, live clock, process, store or network client.
struct SystemThumbnail: View {
    private let kind = Kind.servers

    var body:some View {
        VStack(spacing:10) {
            header("TCP",ClockInk.mint)
            line("chevron.left.forwardslash.chevron.right","localhost:3000","Node",ClockInk.mint)
            line("terminal","localhost:8080","Python",ClockInk.ice)
        }.foregroundStyle(ClockInk.white)
            .font(.system(size:16,weight:.medium,design:.rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.76).frame(width:324,height:kind.tall ? 324:148)
            .allowsHitTesting(false)
    }

    private func badge(_ text:String,_ tint:Color)->some View {
        Text(text).font(.system(size:13,weight:.bold)).foregroundStyle(tint)
            .padding(.horizontal,10).frame(height:25).background(tint.opacity(0.15),in:Capsule())
    }
    private func header(_ detail:String,_ tint:Color)->some View {
        HStack {
            Label(orbitText(kind.name,kind.english),systemImage:kind.icon).font(.system(size:19,weight:.bold))
            Spacer()
            badge(detail,tint)
        }
    }
    private func line(_ symbol:String,_ title:String,_ value:String,_ tint:Color)->some View {
        HStack(spacing:10) {
            Image(systemName:symbol).foregroundStyle(tint).frame(width:24)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(tint).fontWeight(.semibold)
        }.frame(height:24)
    }
}
