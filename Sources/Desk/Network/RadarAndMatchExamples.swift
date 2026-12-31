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
