import SwiftUI

/// The list and enlarged card share the same local examples. These wall
/// times have no provider or device timezone, and are never passed to a feed.
enum RadarExamples {
    /// The land and the rain are drawn, so they stand for no real city and no real moment.
    static var panelCity:String {orbitText("Örnek şehir","Example city")}
    static var newest:String {orbitText("Son kare","Latest")}
    static let historyFrames=(0..<6).map {Date(timeIntervalSince1970:Double(10*3600+($0-5)*600))}
    static let selected=3
    static func clock(_ date:Date,format:OrbitFormat = .current)->String {
        format.time(date,zone:.gmt,twelveHour:format.english)
    }
}

enum MatchExamples {
    /// The morning after the first two matches. No clock of this Mac is asked.
    static let now=Date(timeIntervalSince1970:1_798_106_400)
    static let matches:[LeagueMatch]=[
        .init(home:"Atlas",away:"Bora",time:Date(timeIntervalSince1970:1_798_056_000),
              score:"2 – 1",postponed:false,finished:true,matchday:15),
        .init(home:"Mira",away:"Deniz",time:Date(timeIntervalSince1970:1_798_047_000),
              score:"1 – 1",postponed:false,finished:true,matchday:15),
        .init(home:"Nova",away:"Arda",time:Date(timeIntervalSince1970:1_798_227_000),
              score:nil,postponed:false,finished:false,matchday:15)
    ]
    static func clock(_ format:OrbitFormat = .current)->MatchClock {
        .init(format:format,zone:.gmt,twelveHour:format.english)
    }
}
