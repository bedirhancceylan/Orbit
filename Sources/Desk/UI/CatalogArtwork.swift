import SwiftUI

extension CatalogEntry {
    init(_ tile:Tile) {
        if let design=tile.inkDesign {self = .ink(design)}
        else if let panel=tile.panel {self = .panel(panel)}
        else {self = .tool(tile.kind)}
    }
    enum Illustrator:Hashable {case clock,system,personal,tool,weather,study,ink}
    var illustrator:Illustrator {
        switch self {
        case .ink:return .ink
        case .panel(let panel):
            switch panel {
            case .timer,.three,.shuttle,.friends,.limits:return .study
            case .air,.weather,.radar,.caffeine:return .weather
            case .system,.cpu,.batteries,.network,.storage,.activity,.devices:return .system
            case .countdown,.clock,.files,.day,.currency,.audio,.stock,.music,.desk,.calendar,.clipboard:return .personal
            }
        case .tool(let kind):
            switch kind {
            case .clock,.simpleClock,.calendar,.flip,.word,.world,.stopwatch,.pomodoro,.countdown,.year,.day,
                 .breaks,.breathe,.water,.map,.moon,.sun,.stars:return .clock
            case .battery,.energy,.system,.temperature,.devices,.cameraMic,.network,.disks,.ports,.timeMachine,
                 .activity,.appTime,.speedTest,.audio,.servers:return .system
            case .mac,.landscape,.hourglass,.concert,.music:return .personal
            case .toolbox,.weather,.air,.radar,.pollen,.currencies,.stocks,.crypto,.football:return .weather
            case .note,.quote,.photos,.apps,.shortcut,.home,.git,.reading,.clipboard,.dropZone,.folder,.trash,
                 .calculator,.convert,.password,.dropTools,.terminal,.compare,.reminders,.github,.pulls,.uptime,
                 .web,.news,.revenue,.mirror:return .tool
            case .timer,.aiLimits:return .study
            }
        }
    }
}

struct CatalogArtwork:View {
    let entry:CatalogEntry
    static let size=CGSize(width:320,height:168)
    @ViewBuilder private var art:some View {
        switch entry.illustrator {
        case .clock:CatalogClockArt(entry:entry)
        case .weather:CatalogWeatherArt(entry:entry)
        case .study:CatalogStudyArt(entry:entry)
        case .ink:
            if case .ink(let design)=entry {CatalogInkArt(design:design)}
        case .tool:CatalogToolArt(entry:entry)
        case .system:CatalogSystemArt(entry:entry)
        case .personal:CatalogPersonalArt(entry:entry)
        }
    }
    var body:some View {
        Group {
            if entry == .ink(.today) {StudyWeekCard.sample}
            else if let music=MusicPresentation(entry) {
                MusicCardSample(presentation:music).id(entry)
            } else {art}
        }.frame(width:320,height:entry == .ink(.today) ? 320:168)
            .environment(\.inkShowcaseActive,false)
            .environment(\.colorScheme,.dark)
            .foregroundStyle(.white)
            .background(Color.rgb(0x090b10))
            // Composite opaque layers once, then antialias the common edge.
            .compositingGroup()
            .clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The same layout as the placed player, with no session or permission requests.
private struct MusicCardSample:View {
    let presentation:MusicPresentation
    @StateObject private var tile:Tile
    init(presentation:MusicPresentation) {
        self.presentation=presentation
        _tile=StateObject(wrappedValue:Tile(presentation == .record
            ? PanelID.music.record() : Record(kind:.music),preview:true))
    }
    var body:some View {
        if presentation == .ink {
            InkMotion(state:MusicPresentation.inkSample,visible:false,preview:true)
        } else {
            let size=tile.size
            Card(tile:tile,shadow:false)
                .frame(width:size.width,height:size.height)
                .scaleEffect(min(320/size.width,168/size.height))
                .frame(width:320,height:168)
        }
    }
}
