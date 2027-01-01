import Foundation

/// The calmest of the coming hours. The forecast is hourly, so the card names
/// a whole hour and never a minute.
enum RainCalm {
    /// The first amount is that of the hour which has begun. While it is dry, the
    /// first rain says more, because it tells how long that lasts. Part of this
    /// hour is gone, so only a later one is named, and only if it is not wetter.
    /// The earliest of equal hours wins. A missing hour might be the calmest one,
    /// and among hours that are all alike there is none.
    static func hour(_ amounts:[Double?])->Int? {
        let known=amounts.compactMap {$0}.filter {$0.isFinite && $0>=0}
        guard known.count==amounts.count,let now=known.first,now>0,
              let least=known.dropFirst().min(),least<=now,known.contains(where:{$0>least}) else {return nil}
        return known.dropFirst().firstIndex(of:least)
    }

    /// After a clock change the names of the following hours are not certain.
    static func steady(_ zone:TimeZone,from start:Date,hours:Int)->Bool {
        zone.secondsFromGMT(for:start)==zone.secondsFromGMT(for:start+Double(hours)*3600)
    }

    /// In an older list the named hour may have passed.
    static func fresh(_ received:Date?,at now:Date)->Bool {
        received.map {(0..<3600).contains(now.timeIntervalSince($0))} ?? false
    }

    /// The label is a wall time of the chosen place. No zone of this Mac is asked.
    static func line(_ hour:String,_ mm:Double?)->(text:String,spoken:String)? {
        let parts=hour.split(separator:":",omittingEmptySubsequences:false).map {Int($0) ?? -1}
        guard parts.count==2,(0...23).contains(parts[0]),(0...59).contains(parts[1]) else {return nil}
        let start=Date(timeIntervalSince1970:Double(parts[0]*3600+parts[1]*60)),end=start+3600
        let format=OrbitFormat.current,amount=RainWindow.amount(mm)
        let span=format.range(start,end,zone:.gmt),from=format.time(start,zone:.gmt),to=format.time(end,zone:.gmt)
        return (orbitText("\(span) en sakin, \(amount)","\(span) is calmest, \(amount)"),
                orbitText("En sakin saat \(from) ile \(to) arası, \(amount)","The calmest hour is \(from) to \(to), \(amount)"))
    }
}
