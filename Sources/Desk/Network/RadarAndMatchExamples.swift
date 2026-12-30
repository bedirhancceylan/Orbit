import SwiftUI

/// The list and enlarged card share the same local examples. These wall
/// times have no provider or device timezone, and are never passed to a feed.
enum RadarExamples {
    static var panelCity:String {orbitText("İstanbul","Istanbul")}
    static var historyCity:String {orbitText("München","Munich")}
    static let historyFrames=(0..<6).map {Date(timeIntervalSince1970:Double(10*3600+($0-5)*600))}
    static let selected=3
    static func clock(_ date:Date,format:OrbitFormat = .current)->String {
        format.time(date,zone:.gmt,twelveHour:format.english)
    }
}

enum MatchExamples {
    static var day:String {orbitText("25 Ara","Dec 25")}
    static let matches:[LeagueMatch]=[
        .init(home:"Atlas",away:"Bora",time:nil,score:"2 – 1",postponed:false,finished:true),
        .init(home:"Nova",away:"Arda",time:Date(timeIntervalSince1970:1_798_227_000),
              score:nil,postponed:false,finished:false)
    ]
    static func result(_ match:LeagueMatch,format:OrbitFormat = .current)->String {
        if let time=match.time,!match.finished,!match.postponed,match.score==nil {
            return format.time(time,zone:.gmt,twelveHour:format.english)
        }
        return match.result(format)
    }
}

/// Preview-only rows. The live score list retains its own clock, league,
/// selection, and attribution.
struct MatchExampleRows:View {
    let matches:[LeagueMatch]
    var body:some View {
        VStack(spacing:12) {
            ForEach(matches.indices,id:\.self) { i in
                let match=matches[i]
                HStack(spacing:7) {
                    team(match.home,color:i==0 ? 0x83ccff:0xb7a2ff)
                    VStack(spacing:4) {
                        Text(MatchExamples.result(match))
                            .font(.system(size:match.finished ? 24:18,weight:.semibold,design:.rounded))
                            .monospacedDigit()
                        if match.finished {
                            Text(orbitText("Bitti","Final")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }.frame(width:96,height:66)
                        .background(.primary.opacity(0.07),in:RoundedRectangle(cornerRadius:14))
                    team(match.away,color:i==0 ? 0xffc86a:0x91f5d2)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    .background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:18))
            }
        }.lineLimit(1).minimumScaleFactor(0.8)
    }
    private func team(_ name:String,color:Int)->some View {
        VStack(spacing:10) {
            Circle().fill(Color.rgb(color)).frame(width:15,height:15)
            Text(name).font(.system(size:16,weight:.semibold))
        }.frame(maxWidth:.infinity)
    }
}
