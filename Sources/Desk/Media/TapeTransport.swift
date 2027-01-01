import Foundation

/// Coordinates are in the deck's 324 × 148 drawing space. The flange turns
/// with its hub. Only the pack outside the hub contributes to elapsed time.
struct TapeGeometry {
    static let hub = 13.5
    static let rim = 37.0
    static let wheel = 5.0
    static let rail = 91.0
    static let start = 18.0
    static let end = 306.0

    struct Reel {
        let center: CGPoint
        let guide: CGPoint
        let radius: Double
        let normal: CGPoint

        var contact: CGPoint { point(center, radius) }
        var bend: CGPoint { point(guide, TapeGeometry.wheel) }
        private func point(_ origin: CGPoint,_ distance: Double) -> CGPoint {
            CGPoint(x: origin.x+distance*normal.x, y: origin.y+distance*normal.y)
        }
        var angle: Double { atan2(normal.y,normal.x) }
        var area: Double { .pi * (radius*radius - TapeGeometry.hub*TapeGeometry.hub) }

        init(left: Bool, share: Double) {
            center = CGPoint(x:left ? 49:275, y:42)
            guide = CGPoint(x:left ? TapeGeometry.start:TapeGeometry.end, y:TapeGeometry.rail-TapeGeometry.wheel)
            let h = TapeGeometry.hub, full = TapeGeometry.rim
            radius = sqrt(h*h + share*(full*full-h*h))
            // Common external tangent. Dotting its normal with the vector
            // between centres gives the difference between their radii.
            let dx = guide.x-center.x, dy = guide.y-center.y
            let length = hypot(dx,dy)
            let q = (radius-TapeGeometry.wheel)/length
            let side = (left ? 1.0 : -1.0)*sqrt(1-q*q)
            normal = CGPoint(x:(dx*q-dy*side)/length,y:(dy*q+dx*side)/length)
        }
    }
    let left, right: Reel
    init(_ fraction: Double) {
        let p = fraction.isFinite ? min(1,max(0,fraction)):0.5
        left = Reel(left:true,share:1-p)
        right = Reel(left:false,share:p)
    }
}

struct TapeFrame: Equatable {
    var seconds: Double?
    var duration: Double?
    var leftAngle = 0.0
    var rightAngle = 0.0
    var travel = 0.0
    var holding = false

    var position: Double? {
        guard let seconds, let duration, duration > 0 else { return nil }
        return min(1,max(0,seconds/duration))
    }
    var geometry: TapeGeometry { TapeGeometry(position ?? 0.5) }

    static func sample(_ track: PersonalMusicTrack, turn: Double = 0) -> TapeFrame {
        guard let duration=track.duration, let seconds=track.elapsed else {return TapeFrame()}
        var result=TapeFrame(seconds:min(duration,seconds),duration:duration)
        // Four and five thirds of a turn per catalog clock cycle match the
        // 76/209 sample, wrapping cleanly at turn eight. No synthetic seek.
        result.leftAngle = -turn * Double.pi/3
        result.rightAngle = -turn * Double.pi/3 * 1.25
        result.travel = turn * 106/8
        return result
    }
}

struct TapeTransport {
    enum Input {
        case press(Double), drag(Double), release(Double), skip(Double), cancel
    }
    struct Seek: Equatable {
        let identity: PlaybackIdentity
        let fraction: Double
    }
    private struct Glide {
        let start: Date
        let origin: Double
        let span: Double
        let drift: Bool
    }
    /// Reels have weight. The motor needs a moment to bring them up to speed,
    /// and they run out softly after a pause while the tape keeps its place.
    private struct Coast {
        let start: Date
        let speed: Double
    }
    static let spinUp=0.35, spinDown=0.45, tapeSpeed=27.0
    /// A long jump winds visibly through the tape. A short step stays direct.
    static func winding(_ seconds: Double) -> Double {
        min(0.95,0.18+max(0,abs(seconds)-10)*0.006)
    }
    private(set) var frame=TapeFrame()
    /// How fast the reels turn, from standing still to fast winding.
    private(set) var rush=0.0
    private var coast: Coast?
    private var launch: Date?
    private(set) var track: PersonalMusicTrack?
    private(set) var awaiting: Double?
    private(set) var visible=false
    private(set) var reduced=false
    private var held: Double?
    private var glide: Glide?
    private var last: Date?
    private var inputTrack: PlaybackIdentity?
    private var dragging=false

    var needsFrames: Bool {
        guard visible, !reduced, frame.position != nil else {return false}
        if glide != nil || coast != nil {return true}
        return held == nil && awaiting == nil && advancing
    }
    /// Something begins or ends, so every frame of the display counts.
    var hurries: Bool {
        if let glide {return !glide.drift}
        return coast != nil || launch.map {(last ?? $0).timeIntervalSince($0)<Self.spinUp} ?? false
    }
    var needsSeconds: Bool {
        visible && reduced && frame.position != nil && held == nil && awaiting == nil && advancing
    }
    private var advancing: Bool {
        guard let track, track.playing, let seconds=frame.seconds,
              let duration=frame.duration, let elapsed=track.elapsed else {return false}
        // Same bounded interpolation as PersonalMusicTrack.fraction(at:).
        return track.sampled <= (last ?? track.sampled) && seconds < min(duration,elapsed+8)
    }
    private func projected(_ date: Date) -> Double? {
        guard let track, let duration=track.duration, let value=track.fraction(at:date) else {return nil}
        return value*duration
    }

    /// The only state transition fed by the player. Neither a poll nor a
    /// visibility change may send a seek. Never carry motion into a new song.
    mutating func observe(_ next: PersonalMusicTrack, pending: Bool, rejected: Bool, verifiedSeek: Double? = nil,
                          visible: Bool, reduced: Bool, at date: Date) {
        let previous=track
        let changed=previous?.identity != next.identity
        let wake = !self.visible && visible
        let reduceChanged = self.reduced != reduced
        self.visible=visible
        self.reduced=reduced
        track=next
        guard let current=projected(date),let duration=next.duration else {
            reset(seconds:nil,duration:nil,at:date)
            return
        }
        if changed || !visible || wake || frame.position == nil {
            reset(seconds:current,duration:duration,at:date)
            return
        }
        if reduceChanged { glide=nil;coast=nil;launch=nil }
        if let previous, previous.playing != next.playing, !reduced {
            coast=next.playing ? nil:Coast(start:date,speed:Self.tapeSpeed*motor(last ?? date))
            launch=next.playing ? date:nil
        }
        if held != nil { step(at:date);return }
        if let goal=awaiting {
            // A first reply may still show the old position. The session's
            // verification also accounts for playback since the request.
            let confirmed=verifiedSeek.map {abs($0-goal)<0.001} ?? false
            guard rejected || (!pending && (confirmed || abs(current-goal)<=2.5)) else {step(at:date);return}
            awaiting=nil
            if rejected {
                glide=nil
                paint(current,at:date,animate:false)
                return
            }
            if glide != nil {step(at:date);return}
        }
        guard let value=frame.seconds else {return}
        let delta=current-value
        if let glide, !glide.drift, !reduced, let previous, let share=previous.fraction(at:date),
           abs(current-share*duration)<=0.6 {
            // The reels are still winding to this very position.
            step(at:date)
            return
        }
        if reduced || reduceChanged || (value > duration-2 && current < 2 && duration>5) {
            glide=nil
            paint(current,at:date,animate:false)
        } else if abs(delta)>0.001 && next != previous {
            let drift = abs(delta)<=0.6 && next.playing && previous?.playing==true
            if !next.playing && abs(delta)<=0.6 {
                // The last player sample may round down when pausing.
                glide=nil
                paint(current,at:date,animate:false)
            } else {
                glide=Glide(start:date,origin:value,span:drift ? max(0.4,abs(delta)*2):Self.winding(delta),drift:drift)
            }
        } else {step(at:date)}
    }

    private mutating func reset(seconds: Double?, duration: Double?, at date: Date) {
        held=nil; inputTrack=nil; dragging=false; awaiting=nil; glide=nil
        coast=nil; launch=nil; rush=0
        frame=TapeFrame(seconds:seconds,duration:duration)
        last=date
    }

    @discardableResult
    mutating func input(_ event: Input, identity: PlaybackIdentity, at date: Date) -> Seek? {
        guard visible, let track, track.identity == identity, let duration=track.duration,
              track.elapsed != nil, awaiting == nil else {return nil}
        func target(_ p: Double)->Double? {track.target(fraction:p)}
        switch event {
        case let .press(p):
            guard let goal=target(p) else {return nil}
            inputTrack=identity
            held=goal
            dragging=false
            frame.holding=true
            beginGlide(at:date)
        case let .drag(p):
            guard inputTrack==identity, let goal=target(p) else {return nil}
            dragging=true
            glide=nil
            held=goal
            paint(goal,at:date)
        case let .release(p):
            guard inputTrack==identity, let goal=target(p) else {return nil}
            if dragging {paint(goal,at:date)}
            else if held != goal {held=goal;beginGlide(at:date)}
            held=nil; inputTrack=nil; dragging=false
            frame.holding=false
            awaiting=goal
            return Seek(identity:identity,fraction:goal/duration)
        case let .skip(seconds):
            // A second key press can arrive after the player has confirmed
            // the first jump but before the reels have finished turning.
            guard inputTrack==nil, let now=projected(date),
                  let goal=target((now+seconds)/duration) else {return nil}
            awaiting=goal
            beginGlide(at:date)
            return Seek(identity:identity,fraction:goal/duration)
        case .cancel:
            held=nil; inputTrack=nil; dragging=false; frame.holding=false
            beginGlide(at:date)
        }
        return nil
    }

    private mutating func beginGlide(at date: Date) {
        glide=nil
        if let start=frame.seconds,let end=held ?? awaiting ?? projected(date),
           abs(end-start)>0.002, !reduced {
            coast=nil
            glide=Glide(start:date,origin:start,span:Self.winding(end-start),drift:false)
        }
        step(at:date)
    }

    mutating func step(at date: Date) {
        guard visible,let goal=held ?? awaiting ?? projected(date) else {return}
        // There is no following frame to clear the blur after the last turn.
        defer {if !needsFrames {rush=0}}
        var target=goal
        if let glide {
            let p=min(1,max(0,date.timeIntervalSince(glide.start)/glide.span))
            if glide.drift {
                // Both clocks continue advancing while we absorb a small
                // sample error. Blending from a frozen origin would rewind.
                let projectedOrigin=glide.origin+max(0,date.timeIntervalSince(glide.start))
                let running=min(projectedOrigin,frame.duration ?? projectedOrigin)
                target=running+(goal-running)*p
            } else {
                let t=p*p*(3-2*p)
                target=glide.origin+(goal-glide.origin)*t
            }
            if p>=1 {self.glide=nil}
        }
        let elapsed=max(0,date.timeIntervalSince(last ?? date))
        paint(target,at:date)
        guard let coast else {return}
        let left=1-date.timeIntervalSince(coast.start)/Self.spinDown
        guard left>0, held == nil, glide == nil else {self.coast=nil;return}
        turn(coast.speed*left*left*elapsed,from:frame.geometry,to:frame.geometry,elapsed)
    }

    private func motor(_ date: Date) -> Double {
        guard let launch else {return 1}
        let p=min(1,max(0,date.timeIntervalSince(launch)/Self.spinUp))
        return p*p*(3-2*p)
    }

    private mutating func paint(_ position: Double, at date: Date, animate: Bool=true) {
        defer {last=date}
        let prior=frame
        frame.seconds=position
        rush=0
        guard !reduced, animate, let start=prior.seconds, position != start else {return}
        let dt=max(0,date.timeIntervalSince(last ?? date))
        let slip=glide == nil && held == nil ? motor(date):1
        turn((position-start)*Self.tapeSpeed*slip,from:prior.geometry,to:frame.geometry,dt)
    }

    private mutating func turn(_ length: Double, from old: TapeGeometry, to next: TapeGeometry, _ dt: Double) {
        // Integral of angular speed v/r for a radius whose square changes
        // linearly with tape length. Limit both rotations by the same factor
        // before three symmetric spokes could alias into reverse motion.
        let left=(old.left.radius+next.left.radius)/2
        let right=(old.right.radius+next.right.radius)/2
        let maxDistance=min(0.30,dt*17)*min(left,right)
        let distance=min(maxDistance,max(-maxDistance,length))
        frame.leftAngle -= distance/left
        frame.rightAngle -= distance/right
        frame.travel += distance
        rush=dt>0 ? min(1,abs(distance)/dt/(17*TapeGeometry.hub)):0
    }
}
