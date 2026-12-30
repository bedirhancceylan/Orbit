import SwiftUI
@testable import Desk

@main @MainActor enum LimitReview {
    static func main() throws {
        _=try AccountReview.prepare()
        let matrix=CommandLine.arguments.contains("--matrix")
        let now=Date()
        let primary:[String:Any]=["usedPercent":0.0,"windowDurationMins":300]
        let secondary:[String:Any]=["windowDurationMins":10080]
        let missing=try LimitReading.parse(["rateLimits":["primary":primary,"secondary":secondary]],now:now)
        let samples:[(String,LimitReading?)]=[
            ("exhausted",.init(windows:[.init(minutes:300,remaining:75.5,reset:now+900),
                                        .init(minutes:10080,remaining:0,reset:now+86400)],date:now)),
            ("expired",.init(windows:[.init(minutes:300,remaining:70,reset:now-1),
                                      .init(minutes:10080,remaining:25,reset:now+3600)],date:now)),
            ("unknown",missing),
            ("website",nil),("signed-out",nil),("keychain-error",nil)
        ]
        for (state,reading) in samples {
            let suite="Orbit.Limits.Preview."+UUID().uuidString
            let defaults=UserDefaults(suiteName:suite)!
            defer {defaults.removePersistentDomain(forName:suite)}
            let session=LimitSession(defaults:defaults) {action,_ in
                precondition(action == .connect)
                if state=="keychain-error" {return .init(failure:.missingKeychain)}
                return .init(authenticated:true,reading:reading)
            }
            if reading != nil || state=="keychain-error" {
                session.perform(.connect)
                let deadline=Date()+4
                while session.busy && Date()<deadline {RunLoop.main.run(until:.now+0.01)}
                precondition(!session.busy && session.reading==reading)
            }
            let tile=Tile(PanelID.limits.record(style:.dusk))
            if state=="website" {tile.limitProvider = .claude}
            for english in [false,true] {
                OrbitLanguage.english=english
                for dark in [false,true] {
                    for scale in [1,2] {
                        if !matrix && (dark != english || scale != (dark ? 2:1)) {continue}
                        let suffix=state+(english ? "-en":"-tr")+(dark ? "-dark":"-light")+"-\(scale)x"
                        let face=WidgetSurface(size:tile.size,style:dark ? .dusk:.liquid,bright:!dark,shadow:false) {
                            LimitsFace(tile:tile,session:session)
                        }
                        try AccountReview.capture(face.background(Color.rgb(0x34455B)),"limits-"+suffix,tile.size,dark:dark,scale:scale)
                        if let reading {
                            let ink=InkSurface(state:reading.ink(at:now))
                            try AccountReview.capture(ink,"ink-limits-"+suffix,CGSize(width:320,height:168),dark:dark,scale:scale)
                        }
                    }
                }
            }
            precondition(!session.busy && session.reading==reading)
        }
        print("PASS",AccountReview.count,"synthetic limit windows")
    }
}
