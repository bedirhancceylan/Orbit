import SwiftUI
@testable import Desk

@main @MainActor enum PeerReview {
    static func main() async throws {
        let dir=try AccountReview.prepare()
        let matrix=CommandLine.arguments.contains("--matrix")
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:dir).appendingPathComponent("PeerReview/layout.json")))
        for long in [false,true] {
            let relay=SyntheticPeers()
            let root=URL(fileURLWithPath:dir).appendingPathComponent(UUID().uuidString)
            let group=try await relay.pair(in:root,long:long)
            let model=Community(focus:desk.focus,defaults:UserDefaults(suiteName:"OrbitFixture."+UUID().uuidString)!,
                                serviceURL:nil,circle:group.local,fetchOptions:{_ in preconditionFailure("Local fixtures only")})
            let me=group.local,other=group.second
            let first=me.people[0].id
            me.share(true,with:first)
            other.share(true,with:other.people[0].id)
            other.observe(.rest)
            me.observe(.study)
            try await relay.wait {group.first.people[0].status == .study && me.people[1].status == .rest}
            for state in ["enabled","failed","stopped"] {
                if state=="failed" {
                    relay.publishError=OrbitPeerRelayError.disconnected
                    me.observe(.rest)
                    try await relay.wait {me.issue == .disconnected}
                } else if state=="stopped" {
                    relay.publishError=nil
                    #if ACCOUNT_REVIEW_BASELINE
                    me.share(false,with:first)
                    #else
                    me.stopSharing()
                    #endif
                }
                for english in [false,true] {
                    OrbitLanguage.english=english
                    for dark in [false,true] {
                        for scale in [1,2] {
                            if !matrix && (dark != english || scale != (long ? 2:1)) {continue}
                            let suffix=state+(english ? "-en":"-tr")+(dark ? "-dark":"-light")+"-\(scale)x"+(long ? "-long":"")
                            let pane=OrbitPeerPane(circle:me,account:{}){}
                            let height=NSHostingView(rootView:pane).fittingSize.height
                            try AccountReview.capture(pane,"peers-"+suffix,CGSize(width:374,height:height),dark:dark,scale:scale)
                            #if !ACCOUNT_REVIEW_BASELINE
                            if state != "failed" {
                                let size=CGSize(width:386,height:252)
                                let view=WidgetSurface(size:size,style:dark ? .dusk:.liquid,bright:!dark,shadow:false) {
                                    CircleDashboard(model:model,circle:me,focus:desk.focus,desk:desk)
                                }
                                try AccountReview.capture(view.background(Color.rgb(0x34455B)),"status-"+suffix,size,dark:dark,scale:scale)
                            }
                            #endif
                        }
                    }
                }
            }
            precondition(!model.authenticated && !model.sharing && !me.people.contains(where:\.sharing))
            await group.first.finish()
            await group.second.finish()
            await me.finish()
        }
        precondition(!desk.hasStarted && desk.items.isEmpty)
        print("PASS",AccountReview.count,"synthetic peer windows")
    }
}
