import SwiftUI
import CoreGraphics

/// Local content for the examples in the catalog. A card mounted from the
/// catalog reads these values, but they are never part of its record. The card
/// that lands on the desktop starts empty and only shows its owner's content.
enum CardSamples {
    static func options(_ kind:Kind,now:Date = .now)->[String:String] {
        switch kind {
        case .stopwatch:return ["elapsed":"31.42","laps":"11.18,22.41,31.42"]
        case .water:return week(now,[6,8,5,7,8,4,5]).merging(["goal":"8"]){a,_ in a}
        case .breathe:return week(now,[120,60,0,180,120,60,120])
        case .note:return items([orbitText("Sergi afişini bitir.\nBaskı için iki renk seç.\n\nCuma: provayı al.",
                                           "Finish the poster.\nPick two colors for print.\n\nFriday: collect the proof."),
                                 orbitText("Kütüphane","Library")])
        case .reading:return items(["https://example.org/"+orbitText("g%C3%BCn-%C4%B1%C5%9F%C4%B1%C4%9F%C4%B1nda-renk","color-in-daylight"),
                                    "https://example.com/"+orbitText("kent-%C3%A7izimleri","city-sketches")])
        case .web:return ["publicSource":"https://example.org/"]
        case .shortcut:return items([orbitText("Odak","Focus"),orbitText("Akşam","Evening"),
                                     orbitText("Not al","Note"),orbitText("Sunum","Present")])
        case .home:return items([orbitText("Gece","Night"),orbitText("Masa lambası","Desk lamp"),
                                 orbitText("Perdeler","Curtains"),orbitText("Film","Movie")])
        case .apps:return items(["Calendar","Notes","Music","Mail","Maps","Photos"].map(app))
        case .dropZone:return items([orbitText("Taslak.pdf","Draft.pdf"),orbitText("Deney.csv","Data.csv"),
                                     orbitText("Kıyı.jpg","Coast.jpg")].map{"/"+$0})
        case .folder:return ["source":orbitText("/Stüdyo","/Studio")]
        case .git:return ["source":"/atlas"]
        default:return [:]
        }
    }
    /// What the example of a day card counted on one day of its last week.
    static func count(_ kind:Kind,on day:Date,at now:Date)->Int {
        options(kind,now:now)[ClockMath.dayKey(day)].flatMap(Int.init) ?? 0
    }
    private static func app(_ name:String)->String {"/System/Applications/\(name).app"}
    /// Two of the apps above are open, so that the mark explains itself.
    static var running:Set<String> {[app("Notes"),app("Music")]}
    private static func items(_ list:[String])->[String:String] {
        guard let data=try? JSONEncoder().encode(list) else{return [:]}
        return ["workItems":String(decoding:data,as:UTF8.self)]
    }
    private static func week(_ now:Date,_ values:[Int])->[String:String] {
        Dictionary(zip(ClockMath.week(now).map{ClockMath.dayKey($0)},values.map(String.init))){a,_ in a}
    }

    static func folder(_ source:String)->WorkFileIndex.Snapshot {
        var list=WorkFileIndex.Snapshot()
        list.update([.init(path:source+orbitText("/Sunum.pdf","/Slides.pdf"),size:4_200_000),
                     .init(path:source+"/Atlas.png",size:1_860_000),
                     .init(path:source+orbitText("/Notlar.txt","/Notes.txt"),size:3_100)],source:source)
        list.newPaths=[source+"/Atlas.png"]
        return list
    }
    static var clipboard:WorkClipboardHistory {
        var history=WorkClipboardHistory()
        history.start(at:0)
        let texts=[orbitText("Yarın saat 10.00, atölye","Tomorrow at 10 AM, studio"),"https://example.org",
                   orbitText("Tasarım taslağı","Design draft")]
        for (i,text) in texts.enumerated() {_=history.receive(text,at:i+1,blocked:false)}
        return history
    }
    static var diff:WorkDiffResult? {
        WorkDiffResult.compare(orbitText("Buluşma salı 14.00\nYer: B salonu\nSunumu Ece yapacak\nSüre: bir saat",
                                         "Meet Tuesday 2:00\nRoom B\nEce presents\nLength: one hour"),
                               orbitText("Buluşma salı 15.30\nYer: B salonu\nSunumu Ece yapacak\nSüre: iki saat",
                                         "Meet Tuesday 3:30\nRoom B\nEce presents\nLength: two hours"),words:false)
    }
    static var git:WorkStatus {
        WorkStatus("""
        # branch.oid 4f2a91c07be3
        # branch.head feature/atlas
        # branch.upstream origin/feature/atlas
        # branch.ab +2 -0
        1 M. map
        1 M. week
        1 A. icon
        1 .M notes
        ? draft
        ? export
        """,truncated:false)
    }
    static var commits:[String] {
        ["4f2a91c "+orbitText("Harita kontrastı","Improve map contrast"),"9be07d1 "+orbitText("Hafta görünümü","Add week view"),
         "17c3e5a "+orbitText("Saat dilimi","Fix time zone")]
    }
    static let calendar="""
       December 2026
    Su Mo Tu We Th Fr Sa
           1  2  3  4  5
     6  7  8  9 10 11 12
    13 14 15 16 17 18 19
    20 21 22 23 24 25 26
    27 28 29 30 31
    """
    static func reminders(now:Date = .now,calendar:Calendar = .current)->[WorkReminderItem] {
        func due(_ day:Int,_ hour:Int?=nil,_ minute:Int?=nil)->DateComponents? {
            calendar.date(byAdding:.day,value:day,to:now).map {
                var parts=calendar.dateComponents([.year,.month,.day],from:$0)
                parts.hour=hour
                parts.minute=minute
                return parts
            }
        }
        let list=orbitText("Kişisel","Personal")
        return [.init(id:"1",title:orbitText("Kitabı iade et","Return the book"),due:due(1,16,0),list:list,priority:1,readOnly:false),
                .init(id:"2",title:orbitText("Çiçekleri sula","Water the plants"),due:due(1,18,30),list:list,priority:0,readOnly:false),
                .init(id:"3",title:orbitText("Bilet al","Buy the ticket"),due:due(3,12,0),list:list,priority:0,readOnly:false),
                .init(id:"4",title:orbitText("Diş hekimini ara","Call the dentist"),due:due(6),list:list,priority:0,readOnly:false)]
    }
    static var revenueRead:Date {
        Calendar(identifier:.gregorian).date(from:.init(year:2026,month:12,day:29,hour:14,minute:5)) ?? .distantPast
    }
    static var revenue:LocalRevenue {
        let calendar=Calendar(identifier:.gregorian)
        func row(_ day:Int,_ amount:Decimal)->LocalRevenue.Entry {
            .init(date:calendar.date(from:.init(year:2026,month:12,day:day,hour:12)),currency:"TRY",amount:amount)
        }
        var data=LocalRevenue()
        data.entries=[row(3,40),row(9,35),row(14,25),row(17,-25)]
        return data
    }
    static let listeners:[SystemReadings.Listener]=[
        .init(pid:501,program:"Node",port:3000,address:"127.0.0.1"),
        .init(pid:502,program:"Python",port:8080,address:"127.0.0.1"),
        .init(pid:503,program:"Postgres",port:5432,address:"127.0.0.1")
    ]
    static var usage:UsageDay {
        var day=UsageDay(now:.now)
        day.values=["Draft":4_320,"Sketch":2_700,"Read":1_080]
        return day
    }
    static let speed=SystemReadings.Speed(down:82.4,up:18.7,latency:16)

    static func source(_ kind:Kind,now:Date = .now)->DevSession {
        var session=DevSession()
        func entry(_ tr:String,_ en:String,_ number:Int?=nil,_ author:String?=nil,draft:Bool=false,days:Double=0)->DevEntry {
            DevEntry(title:orbitText(tr,en),url:URL(string:"https://example.org/"),stableID:number.map(Int64.init),number:number,
                     author:author,draft:draft,publicationDate:number==nil ? now.addingTimeInterval(-days*86_400):nil)
        }
        var result=DevService.Result()
        switch kind {
        case .github,.pulls:
            session.start("studio/atlas")
            if kind == .github {
                result.repo = .init(stargazers_count:128,forks_count:16,default_branch:"main")
                result.entries=[entry("Harita kontrastı","Improve map contrast",37,"mira"),
                                entry("Dar pencerede başlık","Title in narrow windows",35,"deniz"),
                                entry("Renk adları","Color names",31,"ada")]
            } else {
                result.entries=[entry("Hafta görünümü","Week view",48,"ada"),
                                entry("Saat dilimi","Time zone",46,"deniz",draft:true),
                                entry("Harita kontrastı","Improve map contrast",45,"mira")]
            }
        case .uptime:
            session.start("https://example.org/")
            for step in 0..<24 where step != 7 && step != 8 {
                guard let token=session.id else{break}
                result.statusCode=step==15 ? 503:200
                result.latency=[118,124,131,109,142,120][step%6]
                session.finish(token,kind:kind,response:result,error:nil,date:now.addingTimeInterval(Double(step-23)*300),period:5)
            }
            return session
        default:
            session.start("https://example.org/feed")
            result.feedTitle=orbitText("Kampüs Bülteni","Campus Bulletin")
            result.entries=[entry("Kış sergisi kapılarını açtı","Winter exhibit opens today",days:0),
                            entry("Yeni dönem takvimi","New term calendar",days:1),
                            entry("Kütüphane saatleri","Library hours",days:3),
                            entry("Spor salonu kayıtları açıldı","Gym sign-up opens",days:5)]
        }
        if let token=session.id {
            session.finish(token,kind:kind,response:result,error:nil,date:now,period:5)
        }
        return session
    }

    /// A drawn lake at dusk. No photo is bundled, read or downloaded.
    static let photo:CGImage?={
        let width=960,height=720
        guard let c=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
                              space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        func color(_ hex:Int,_ alpha:CGFloat=1)->CGColor {
            CGColor(srgbRed:CGFloat(hex>>16&255)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
        }
        func fade(_ colors:[Int],_ from:CGFloat,_ to:CGFloat) {
            c.saveGState()
            c.clip(to:CGRect(x:0,y:min(from,to),width:CGFloat(width),height:abs(to-from)))
            if let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors.map{color($0)} as CFArray,locations:nil) {
                c.drawLinearGradient(gradient,start:CGPoint(x:0,y:from),end:CGPoint(x:0,y:to),options:[])
            }
            c.restoreGState()
        }
        func hill(_ points:[(CGFloat,CGFloat)],_ hex:Int) {
            c.move(to:CGPoint(x:0,y:300))
            for i in points.indices.dropLast() where i%2==0 {
                c.addQuadCurve(to:CGPoint(x:points[i+1].0,y:points[i+1].1),control:CGPoint(x:points[i].0,y:points[i].1))
            }
            c.addLine(to:CGPoint(x:CGFloat(width),y:300))
            c.closePath()
            c.setFillColor(color(hex))
            c.fillPath()
        }
        fade([0x2b3a6b,0x8a5a8f,0xe98a78,0xffce8c],CGFloat(height),300)
        c.setFillColor(color(0xfff0c4,0.25))
        c.fillEllipse(in:CGRect(x:540,y:285,width:190,height:190))
        c.setFillColor(color(0xfff3d6))
        c.fillEllipse(in:CGRect(x:585,y:330,width:100,height:100))
        hill([(180,520),(360,380),(520,300),(700,345),(840,400),(960,360)],0x6a4f7d)
        hill([(120,410),(300,330),(520,290),(760,320),(880,345),(960,330)],0x3d355e)
        fade([0xd98579,0x5a4a7c,0x1f2a50],300,0)
        c.setFillColor(color(0xffe2ad,0.55))
        for i in 0..<9 {
            let y=282-CGFloat(i)*26,w=CGFloat(130-i*9)
            c.fill(CGRect(x:635-w/2+CGFloat(i%3)*9,y:y,width:w,height:5))
        }
        c.setFillColor(color(0xfdf6ee))
        c.move(to:CGPoint(x:330,y:232));c.addLine(to:CGPoint(x:330,y:392));c.addLine(to:CGPoint(x:412,y:246));c.closePath();c.fillPath()
        c.setFillColor(color(0xe9d7d6))
        c.move(to:CGPoint(x:320,y:240));c.addLine(to:CGPoint(x:320,y:362));c.addLine(to:CGPoint(x:268,y:246));c.closePath();c.fillPath()
        c.setFillColor(color(0x241f3f))
        c.move(to:CGPoint(x:250,y:230));c.addLine(to:CGPoint(x:424,y:230));c.addLine(to:CGPoint(x:396,y:200));c.addLine(to:CGPoint(x:276,y:200));c.closePath();c.fillPath()
        return c.makeImage()
    }()
}

/// Stands in for a web page in the catalog, where nothing is downloaded.
struct ExamplePage:View {
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if let photo=CardSamples.photo {
                Image(decorative:photo,scale:1).resizable().scaledToFill().frame(height:150).clipped()
            }
            VStack(alignment:.leading,spacing:5) {
                Text(orbitText("Kıyı atölyesi","Coast studio")).font(.system(size:20,weight:.bold,design:.serif))
                Text(orbitText("Suluboya ile kıyı çizimleri. Aralık 2026.","Coastal sketches in watercolor. December 2026."))
                    .font(.system(size:13)).foregroundStyle(Color.rgb(0x55606e))
            }.padding(.horizontal,14)
            Spacer(minLength:0)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .foregroundStyle(Color.rgb(0x1c2230)).background(Color.rgb(0xfbfaf7))
        .environment(\.colorScheme,.light)
    }
}
