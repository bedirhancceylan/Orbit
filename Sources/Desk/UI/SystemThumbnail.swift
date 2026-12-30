import SwiftUI

/// Inert catalog artwork. No Tile, live clock, process, store or network client.
struct SystemThumbnail: View {
    let kind:Kind
    private let mint=Color.rgb(0x70edb5), sky=Color.rgb(0x88d9ff), lilac=Color.rgb(0xc5adff)
    private let gold=Color.rgb(0xffcf72), rose=Color.rgb(0xff979f)
    private let levels:[Double]=[0.16,0.22,0.47,0.34,0.24,0.66,0.84,0.46,0.41,0.58,0.29,0.34,0.67,0.49,0.32,0.38,0.26]

    var body:some View {
        content.font(.system(size:16,weight:.medium,design:.rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.76).frame(width:324,height:kind.tall ? 324:148)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var content:some View {
        switch kind {
        case .system, .activity, .battery, .energy, .temperature, .devices, .cameraMic, .network,
             .disks, .ports, .timeMachine, .appTime, .speedTest, .audio:
            SensorTool(kind:kind,data:SystemPreview.sample)
        case .servers:
            VStack(spacing:10) {
                header("TCP",ClockInk.mint)
                line("chevron.left.forwardslash.chevron.right","localhost:3000","Node",ClockInk.mint)
                line("terminal","localhost:8080","Python",ClockInk.ice)
            }.foregroundStyle(ClockInk.white)
        case .github,.git,.pulls: repository
        case .uptime: uptime
        case .terminal,.compare: code
        default: EmptyView()
        }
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
    private func number(_ value:String,_ size:CGFloat)->some View {
        Text(value).font(.system(size:size,weight:.bold,design:.rounded))
    }
    private func gauge(_ name:String,_ value:Int,_ color:Color,_ icon:String?=nil)->some View {
        VStack(spacing:6) {
            ZStack {
                GaugeRing(value:Double(value)/100,color:color,width:icon == nil ? 5:6)
                if let icon {Image(systemName:icon).font(.system(size:26))}
                else {number("\(value)",20)}
            }.frame(width:icon == nil ? 59:81,height:icon == nil ? 59:81)
            if icon != nil {number("\(value)%",20)}
            Text(name).font(.system(size:14,weight:.semibold)).opacity(0.82)
        }.frame(maxWidth:.infinity)
    }
    private func line(_ symbol:String,_ title:String,_ value:String,_ tint:Color)->some View {
        HStack(spacing:10) {
            Image(systemName:symbol).foregroundStyle(tint).frame(width:24)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(tint).fontWeight(.semibold)
        }.frame(height:24)
    }
    private func bar(_ fill:CGFloat,_ tint:Color)->some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.16)).overlay(alignment:.leading) {
                Capsule().fill(tint.gradient).frame(width:g.size.width*fill)
            }
        }.frame(height:8)
    }
    private func capacity(_ label:String,_ value:String,_ fill:CGFloat,_ tint:Color)->some View {
        VStack(spacing:9) {
            line("internaldrive.fill",label,value+orbitText(" boş"," free"),tint)
            bar(fill,tint)
        }
    }
    private func time(_ name:String,_ value:String,_ fill:CGFloat,_ tint:Color)->some View {
        HStack {
            Text(name).frame(width:75,alignment:.leading)
            bar(fill,tint)
            Text(value).frame(width:52,alignment:.trailing)
        }
    }
    private func metric(_ symbol:String,_ value:String,_ units:String,_ tint:Color)->some View {
        VStack(spacing:5) {
            HStack(spacing:2) {
                Text(symbol).foregroundStyle(tint)
                number(value,31)
            }
            Text(units).opacity(0.7)
        }.frame(maxWidth:.infinity)
    }
    private func privacy(_ symbol:String,_ name:String,_ value:String,_ tint:Color)->some View {
        VStack(spacing:8) {
            Image(systemName:symbol).font(.system(size:27)).foregroundStyle(tint)
            Text(name).opacity(0.82)
            number(value,22)
        }.frame(maxWidth:.infinity).frame(height:134).background(tint.opacity(0.13),in:RoundedRectangle(cornerRadius:17))
    }

    private var repository:some View {
        let git=kind == .git, pulls=kind == .pulls
        let color=git ? gold:pulls ? lilac:mint
        let titles=[orbitText("Takvimi güncelle","Update calendar"),orbitText("Koyu tema","Dark theme"),orbitText("Aramayı hızlandır","Speed up search")]
        let details=git ? ["d4f29b2","d9215a1","028cd49"]:["#148","#143","#139"]
        return VStack(alignment:.leading,spacing:15) {
            header(git ? "main":orbitText("3 açık","3 open"),color)
            number(git ? "Atlas":"studio / atlas",25)
            if kind == .github {
                HStack {
                    Label("1 286",systemImage:"star.fill").foregroundStyle(gold)
                    Spacer()
                    Label("87",systemImage:"arrow.triangle.branch")
                    Spacer()
                    Text("main")
                }
            } else if git {
                line("arrow.up.arrow.down","origin/main","↑ 2    ↓ 0",mint)
            }
            ForEach(titles.indices,id:\.self) { i in
                Divider().overlay(.white.opacity(0.16))
                HStack(spacing:13) {
                    Image(systemName:git ? "circle.inset.filled":pulls ? "arrow.triangle.branch":"exclamationmark.circle")
                        .foregroundStyle(color).font(.system(size:20))
                    VStack(alignment:.leading,spacing:3) {
                        Text(titles[i]).fontWeight(.semibold)
                        Text(details[i]+"  ·  "+["Ada","Can","Elif"][i]).font(.system(size:13,design:.monospaced)).opacity(0.72)
                    }
                    Spacer()
                    if !git {Image(systemName:"arrow.up.right").opacity(0.55)}
                }
            }
        }
    }

    private var uptime:some View {
        VStack(alignment:.leading,spacing:20) {
            header("HTTPS",mint)
            Text("studio.example").opacity(0.83)
            HStack {
                number("HTTP 200",30).foregroundStyle(mint)
                Spacer()
                number("84 ms",21)
            }
            HStack(spacing:4) {
                ForEach(0..<24,id:\.self) { i in
                    Capsule().fill(i == 6 || i == 7 ? gold:mint)
                }
            }.frame(height:49)
            HStack {
                Text(orbitText("2 sa önce","2 h ago"))
                Spacer()
                Text(orbitText("Şimdi","Now"))
            }.opacity(0.65)
            Divider()
            line("clock",orbitText("Son kontrol","Last check"),"10:42",sky)
        }
    }

    private var code:some View {
        let diff=kind == .compare
        let lines=diff ?
            ["   struct Theme {","−    let gap = 8","+    let gap = 12","+    let tint = .mint","     let radius = 16","   }"] :
            ["$ sw_vers","ProductName     macOS","ProductVersion  15.0","", "$ uname -m","arm64","▍"]
        return VStack(alignment:.leading,spacing:16) {
            header(diff ? "+2   −1":"zsh",mint)
            if diff {
                line("doc.text","Theme.swift","v1  →  v2",sky)
            }
            VStack(alignment:.leading,spacing:6) {
                ForEach(lines.indices,id:\.self) { i in
                    let color:Color=diff ? (i == 1 ? rose:i == 2 || i == 3 ? mint:.white) :
                        (i == 0 || i >= 4 && i != 5 ? mint:.white)
                    Text(lines[i]).font(.system(size:16,weight:.medium,design:.monospaced))
                        .foregroundStyle(color).padding(.horizontal,8).frame(maxWidth:.infinity,alignment:.leading)
                        .frame(height:26).background(diff && (1...3).contains(i) ? color.opacity(0.14):.clear,in:RoundedRectangle(cornerRadius:5))
                }
            }.padding(10).background(.black.opacity(0.32),in:RoundedRectangle(cornerRadius:15))
        }
    }
}
