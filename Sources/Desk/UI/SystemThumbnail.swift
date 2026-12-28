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
        case .system:
            VStack(spacing:13) {
                HStack(spacing:12) {
                    gauge("CPU",26,sky)
                    gauge("GPU",18,lilac)
                    gauge("RAM",62,mint)
                    gauge("Disk",43,gold)
                }
                HStack {
                    Text("CPU").foregroundStyle(sky)
                    Spark(values:levels,color:sky,width:2.6,dot:true,area:0.32).frame(height:38)
                    Text("9.9 GB").opacity(0.8)
                }.font(.system(size:13,weight:.bold))
            }
        case .activity:
            VStack(spacing:8) {
                HStack {
                    Text("CPU").fontWeight(.bold)
                    Text("31%").font(.system(size:24,weight:.bold))
                    Spacer()
                    badge("CPU   /   RAM",sky)
                }
                HStack(spacing:5) {
                    ForEach(levels.indices,id:\.self) { i in
                        RoundedRectangle(cornerRadius:3).fill(.white.opacity(0.13))
                            .overlay(alignment:.bottom) {
                                RoundedRectangle(cornerRadius:3).fill(levels[i]>0.65 ? gold:mint)
                                    .frame(height:43*CGFloat(levels[i]))
                            }
                    }
                }.frame(height:43)
                line("hammer.fill","Xcode","28%",sky)
                line("safari.fill","Safari","12%",lilac)
            }
        case .battery:
            HStack(spacing:22) {
                ZStack {
                    GaugeRing(value:0.84,color:mint,width:8)
                    VStack(spacing:1) {
                        Image(systemName:"bolt.fill").foregroundStyle(mint)
                        number("84%",32)
                    }
                }.frame(width:124,height:124)
                VStack(alignment:.leading,spacing:9) {
                    Text(orbitText("Şarj oluyor","Charging")).font(.system(size:21,weight:.bold))
                    Text(orbitText("Adaptör · 67 W","Adapter · 67 W")).opacity(0.8)
                    badge(orbitText("126 döngü","126 cycles"),mint)
                }
                Spacer(minLength:0)
            }
        case .energy,.temperature:
            let power=kind == .energy
            let tint=power ? gold:mint
            VStack(alignment:.leading,spacing:14) {
                header(power ? orbitText("Pilde","On battery"):"Normal",tint)
                HStack(spacing:16) {
                    number(power ? "8.4 W":"32.1 °C",34)
                    Spark(values:power ? levels:[0.23,0.24,0.31,0.30,0.38,0.55,0.54,0.63,0.64,0.58,0.60],
                          color:tint,width:3,dot:true,area:0.4).frame(height:63)
                }
                Text(power ? orbitText("Net güç · 5 sn","Net power · 5 s"):orbitText("Isıl durum · macOS","Thermal state · macOS")).opacity(0.72)
            }
        case .devices:
            HStack(spacing:8) {
                gauge(orbitText("Klavye","Keyboard"),86,mint,"keyboard")
                gauge(orbitText("Fare","Mouse"),68,sky,"computermouse.fill")
                gauge(orbitText("İzleme dörtgeni","Trackpad"),44,gold,"rectangle.bottomthird.inset.filled")
            }
        case .cameraMic:
            HStack(spacing:14) {
                privacy("video.fill",orbitText("Kamera","Camera"),orbitText("Kapalı","Off"),sky)
                privacy("mic.fill",orbitText("Mikrofon","Microphone"),"02:18",gold)
            }
        case .network:
            VStack(spacing:10) {
                header("192.0.2.18",mint)
                HStack(spacing:14) {
                    VStack(alignment:.leading,spacing:12) {
                        Label("12.4 MB/s",systemImage:"arrow.down").foregroundStyle(mint)
                        Label("860 KB/s",systemImage:"arrow.up").foregroundStyle(sky)
                    }.font(.system(size:18,weight:.bold))
                    ZStack {
                        Spark(values:levels,color:mint,width:3,dot:true,area:0.22)
                        Spark(values:[0.06,0.1,0.12,0.05,0.19,0.24,0.15,0.1,0.19,0.16],color:sky,width:2.5,dash:[5,4])
                    }.frame(height:92)
                }
            }
        case .disks:
            VStack(spacing:15) {
                capacity("Macintosh HD","214 GB",0.58,mint)
                capacity(orbitText("Projeler","Projects"),"1.2 TB",0.39,sky)
            }
        case .ports:
            VStack(spacing:13) {
                line("desktopcomputer",orbitText("Ekran","Display"),"4K · 60 Hz",sky)
                line("cable.connector","USB-C Hub","USB 3.1",lilac)
                line("powerplug.fill",orbitText("Adaptör","Adapter"),"67 W",mint)
            }
        case .timeMachine:
            HStack(spacing:20) {
                ZStack {
                    Circle().fill(mint.opacity(0.18))
                    Image(systemName:"clock.arrow.circlepath").font(.system(size:55,weight:.medium)).foregroundStyle(mint)
                }.frame(width:106,height:106)
                VStack(alignment:.leading,spacing:9) {
                    Text("Time Machine").font(.system(size:22,weight:.bold))
                    Text(orbitText("Son yedek","Last backup")).opacity(0.7)
                    Label(orbitText("Bugün 10:42","Today 10:42"),systemImage:"checkmark.circle.fill").foregroundStyle(mint)
                }
                Spacer(minLength:0)
            }
        case .appTime:
            VStack(spacing:9) {
                header(orbitText("Bugün","Today"),lilac)
                time("Xcode","1:25",0.87,sky)
                time("Safari","0:48",0.50,mint)
                time(orbitText("Notlar","Notes"),"0:23",0.24,gold)
            }
        case .speedTest:
            VStack(spacing:19) {
                header("Wi-Fi",sky)
                HStack {
                    metric("↓","382","Mb/s",mint)
                    metric("↑","86","Mb/s",sky)
                    metric("↔","14","ms",lilac)
                }
            }
        case .audio:
            VStack(alignment:.leading,spacing:10) {
                line("headphones",orbitText("Kulaklık","Headphones"),"72%",sky)
                bar(0.72,sky)
                line("mic.fill",orbitText("MacBook mikrofonu","MacBook microphone"),"45%",mint)
                bar(0.45,mint)
            }
        case .servers:
            VStack(spacing:10) {
                header("TCP",mint)
                line("chevron.left.forwardslash.chevron.right","localhost:3000","Node",mint)
                line("terminal","localhost:8080","Python",sky)
            }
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
