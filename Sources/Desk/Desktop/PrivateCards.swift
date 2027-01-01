import AppKit
import SwiftUI

// The first choice while presenting. Personal is what somebody wrote, saved, chose
// or signed in to. The lists name every card, so a new one has to be decided too.
extension Kind {
    var isPersonal:Bool {
        switch self {
        case .calendar,.reminders,.news,.appTime,.note,.photos,.shortcut,.home,.web,.git,.reading,
             .clipboard,.dropZone,.folder,.password,.dropTools,.revenue,.terminal,.compare,
             .aiLimits,.github,.servers,.pulls,.uptime,.mirror:return true
        case .timer,.stopwatch,.pomodoro,.countdown,.flip,.word,.world,.year,.day,.clock,.simpleClock,
             .weather,.air,.radar,.music,.audio,.hourglass,.landscape,.mac,.concert,
             .system,.activity,.battery,.energy,.temperature,.devices,.cameraMic,.network,.disks,.ports,.timeMachine,.speedTest,
             .quote,.apps,.breaks,.breathe,.water,.pollen,.trash,.calculator,.convert,.currencies,.stocks,.crypto,.toolbox,
             .map,.moon,.sun,.football,.stars:return false
        }
    }
}
extension PanelID {
    var isPersonal:Bool {
        switch self {
        case .files,.calendar,.clipboard,.three,.friends,.limits:return true
        case .air,.countdown,.clock,.timer,.day,.system,.currency,.cpu,.audio,.stock,.music,.weather,.batteries,.network,
             .desk,.radar,.storage,.activity,.devices,.caffeine,.shuttle:return false
        }
    }
}
extension InkDesign {
    var isPersonal:Bool {
        switch self {
        case .tasks,.upcoming,.today,.limits,.shelf,.lens,.overlap:return true
        // Counters go on in sight, together with their topic.
        case .study,.gap,.timer,.battery,.rain,.music,.cpu,.shuttle,.network:return false
        }
    }
}
extension SystemWidget {
    /// For a widget without a card on the desktop.
    var isPersonal:Bool {
        switch self {
        case .study,.tasks,.limits:return true
        case .nova,.countdown,.day:return false
        }
    }
}

extension Tile {
    static let coverKey="presentCover"
    var isPersonal:Bool {inkDesign?.isPersonal ?? panel?.isPersonal ?? kind.isPersonal}
    /// Only a choice that differs from the first one is stored.
    var coversWhilePresenting:Bool {
        get {options[Self.coverKey].map{$0=="1"} ?? isPersonal}
        set {
            let next=newValue==isPersonal ? nil:newValue ? "1":"0"
            if options[Self.coverKey] != next {options[Self.coverKey]=next}
        }
    }
    /// The sort of the card without a name that somebody gave it.
    var coverName:String {
        if let inkDesign {return inkDesign.name}
        if let (key,name)=availableMode,mode==key {return name}
        return panel?.name ?? kind.localizedToolName
    }
    /// For menus and lists that can be seen beside a covered card.
    var shownTitle:String {covered ? coverName:modeTitle}
}

extension Desktop {
    static var coverLimit:String {
        orbitText("Yalnızca Orbit kartlarını örter, ekranın tamamını korumaz.","Covers Orbit’s cards only and does not protect the whole screen.")
    }
    var isCovering:Bool {preferences.coverPrivate==true}
    func mustCover(_ tile:Tile)->Bool {isCovering && tile.coversWhilePresenting}

    func toggleCovering() {setCovering(!isCovering)}
    /// The cards live on below their covers. Places, texts and timers are not touched.
    func setCovering(_ on:Bool) {
        guard !quitting,isCovering != on else{return}
        // Nothing instead of false, so a layout that is open again is the old one.
        preferences.coverPrivate=on ? true:nil
        if on {putAwayPrivateWindows()}
        // The cover is there at once. Only the way back may fade.
        let still=on || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(still ? nil:.easeOut(duration:0.2)) {items.forEach(refreshCover)}
        coversChanged()
        AccessibilityNotification.Announcement(on ? coverSummary:orbitText("Kişisel kartlar yeniden görünüyor","Private cards are visible again")).post()
    }
    func setCovers(_ tile:Tile,_ on:Bool) {
        guard writable,!quitting,!tile.isPreview,tile.coversWhilePresenting != on else{return}
        tile.coversWhilePresenting=on
        if mustCover(tile) {closeCardPanel(for:tile.id)}
        refreshCover(tile)
        coversChanged()
    }
    func refreshCover(_ tile:Tile) {
        let next=mustCover(tile)
        guard tile.covered != next else{return}
        tile.covered=next
        panels[tile.id]?.refreshCover()
        if tile.panel == .shuttle {MainActor.assumeIsolated {tile.campus.refreshAlert(tile)}}
    }
    private func coversChanged() {
        // The widgets of macOS do not wait for the disk.
        MainActor.assumeIsolated {if hasStarted {widgets?.publish(widgetFeed(at:focus.now()))}}
        save()
    }
    /// Windows that show what lies on private cards.
    private func putAwayPrivateWindows() {
        interruptPlacement()
        if let panel=cardPanel,panel.cardID.flatMap(item).map(mustCover) ?? true {closeCardPanel()}
        historyWindow?.close()
        socialVisible=false
        MainActor.assumeIsolated {Community.removeAlerts()}
    }

    /// Says for all displays together what is covered and what is still in sight.
    var coverSummary:String {
        let shown=visibleItems.filter{panels[$0.id]?.canFit == true}
        let covered=shown.filter(\.covered).count
        let displays=Set(shown.compactMap{panels[$0.id]?.screen?.displayKey}).count
        return Self.coverSummary(covered:covered,open:shown.count-covered,displays:displays)
    }
    static func coverSummary(covered:Int,open:Int,displays:Int)->String {
        let cards=orbitText("\(covered) kart örtülü, \(open) açık","\(covered) \(covered==1 ? "card":"cards") covered, \(open) in view")
        return displays<2 ? cards:cards+" · "+orbitText("\(displays) ekran","\(displays) displays")
    }

    func addCoverCommands(to menu:NSMenu) {
        let entry=menu.command(isCovering ? orbitText("Kişisel kartları geri getir","Show private cards"):orbitText("Kişisel kartları ört","Cover private cards"),
                               symbol:isCovering ? "rectangle.on.rectangle":"rectangle.on.rectangle.slash") { [weak self] in self?.toggleCovering() }
        entry.subtitle=isCovering ? coverSummary:Self.coverLimit
        guard !items.isEmpty else{return}
        let choices=menu.child(orbitText("Sunumda örtülecek kartlar","Cards to cover while presenting"))
        choices.autoenablesItems=false
        for tile in items {
            choices.command(tile.shownTitle,checked:tile.coversWhilePresenting,symbol:tile.kind.icon) { [weak self,weak tile] in
                if let tile {self?.setCovers(tile,!tile.coversWhilePresenting)}
            }.isEnabled=writable
        }
        if items.contains(where:\.isStudyMode) {
            choices.addItem(.separator())
            choices.addItem(withTitle:orbitText("Nova ve Ders Odak konu adını gösterir, sen seçmezsen açık kalır.",
                                                "Nova and Study Focus show their topic and stay in view unless you choose them."),
                            action:nil,keyEquivalent:"").isEnabled=false
        }
    }

    /// Widgets of macOS that would show what a covered card shows.
    @MainActor func coveredWidgets(session:Tile?,nova:Tile?,tasks:Tile?)->[SystemWidget] {
        guard isCovering else{return []}
        return SystemWidget.allCases.filter { kind in
            let cards:[Tile]
            switch kind {
            case .study:cards=items.filter{$0.inkDesign == .today}
            case .nova:cards=[session,nova].compactMap{$0}
            case .tasks:cards=[tasks].compactMap{$0}
            case .limits:cards=items.filter{$0.kind == .aiLimits}
            // Dates of other cards stay, see widgetFeed.
            case .countdown:
                cards=items.filter{$0.kind == .countdown}
                return !cards.isEmpty && cards.allSatisfy(\.covered)
            case .day:cards=items.filter{$0.kind == .day}
            }
            return cards.isEmpty ? kind.isPersonal:cards.contains(where:\.covered)
        }
    }
}
