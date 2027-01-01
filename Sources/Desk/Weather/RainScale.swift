import Foundation

/// The same amount has the same height on every day, so a drizzle never looks
/// like a storm. The limits are those of the World Meteorological Organization
/// for one hour: light below 2.5 mm, moderate below 10 mm, heavy from there,
/// violent from 50 mm. Each part has three blocks of equal amounts, which keeps
/// small rain visible. The parts are not equally wide, so their names stand
/// beside the columns.
enum RainScale {
    enum Strength:Int,CaseIterable {
        case light,moderate,heavy
        var name:String {
            switch self {
            case .light:return orbitText("Hafif","Light")
            case .moderate:return orbitText("Orta","Moderate")
            case .heavy:return orbitText("Kuvvetli","Heavy")
            }
        }
    }
    static let limits=[0,2.5,10,50.0], perPart=3
    static var most:Int {perPart*Strength.allCases.count}

    static func blocks(_ mm:Double?)->Int {
        guard let mm,mm>0 else {return 0}
        guard let part=Strength.allCases.first(where:{mm<limits[$0.rawValue+1]})?.rawValue else {return most}
        let share=(mm-limits[part])/(limits[part+1]-limits[part])
        return part*perPart+min(perPart,Int(share*Double(perPart))+1)
    }
    static func strength(_ mm:Double?)->Strength? {
        let count=blocks(mm)
        return count>0 ? Strength(rawValue:(count-1)/perPart):nil
    }

    // Points of the wide card. The names stand right of the columns.
    static let left=20.0, width=224.0, names=250.0
    private static let ground=112.0, pitch=5.0, gap=1.5
    /// The line that the columns stand on.
    static let base=ground+gap/2
    static func step(_ hours:Int)->Double {width/Double(max(1,hours))}
    static func center(_ index:Int,of hours:Int)->Double {left+step(hours)*(Double(index)+0.5)}
    static func block(_ index:Int,column:Int,of hours:Int)->CGRect {
        let wide=min(16,step(hours)-4.7)
        return CGRect(x:center(column,of:hours)-wide/2,y:ground-pitch*Double(index+1)+gap,width:wide,height:pitch-gap)
    }
    /// The whole place of an hour, as high as the chart with its name below.
    static func place(_ column:Int,of hours:Int)->CGRect {
        CGRect(x:center(column,of:hours)-step(hours)/2+1,y:64,width:step(hours)-2,height:66)
    }
    /// The middle of a part, and the line above it.
    static func middle(_ part:Strength)->Double {ground-pitch*Double(perPart)*(Double(part.rawValue)+0.5)+gap/2}
    static func border(_ part:Strength)->Double {ground-pitch*Double(perPart*(part.rawValue+1))+gap/2}
}
