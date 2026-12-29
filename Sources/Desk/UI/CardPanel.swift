import SwiftUI

// A single independent key panel. It can edit fields without opening, moving
// or restoring the catalog. Keep no hosting tree once the panel is closed.
final class CardPanel:NSPanel {
    weak var owner:Desktop?
    let cardID:UUID?
    override var canBecomeKey:Bool {true}
    override func cancelOperation(_ sender:Any?) {close()}
    init(desk:Desktop,cardID:UUID?,size:CGSize,anchor:CGRect,area:CGRect) {
        self.cardID=cardID
        super.init(contentRect:Self.position(size,anchor:anchor,in:area),
                   styleMask:[.titled,.closable,.fullSizeContentView,.nonactivatingPanel],backing:.buffered,defer:false)
        owner=desk
        delegate=desk
        isReleasedWhenClosed=false
        hidesOnDeactivate=false
        isMovableByWindowBackground=true
        titleVisibility = .hidden
        titlebarAppearsTransparent=true
        standardWindowButton(.closeButton)?.isHidden=true
        isFloatingPanel=true
        level = .floating
        animationBehavior = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .none:.utilityWindow
    }
    static func position(_ requested:CGSize,anchor:CGRect,in area:CGRect)->CGRect {
        let bounds=area.insetBy(dx:10,dy:10)
        let size=CGSize(width:min(requested.width,bounds.width),height:min(requested.height,bounds.height))
        let x:CGFloat,y:CGFloat
        if anchor.maxX+12+size.width<=bounds.maxX {
            x=anchor.maxX+12;y=anchor.maxY-size.height
        } else if anchor.minX-12-size.width>=bounds.minX {
            x=anchor.minX-12-size.width;y=anchor.maxY-size.height
        } else {
            x=anchor.midX-size.width/2
            y=anchor.maxY+size.height+12<=bounds.maxY ? anchor.maxY+12:anchor.minY-size.height-12
        }
        return CGRect(x:max(bounds.minX,min(x,bounds.maxX-size.width)).rounded(),
                      y:max(bounds.minY,min(y,bounds.maxY-size.height)).rounded(),width:size.width,height:size.height)
    }
}

extension Desktop {
    func openCatalogEntry(_ tile:Tile) {
        if tile.isPreview {editing=tile}
        else {openStoredCard(tile)}
    }

    // A stored card never falls through to the catalogue draft route.
    func openStoredCard(_ tile:Tile,duration:Bool=false) {
        guard !quitting,!tile.isPreview,item(tile.id)===tile,!isDesktopIdle else{return}
        guard current.exposed.contains(tile.id),!preferences.hidden,let panel=panels[tile.id],
              panel.canFit,panel.isVisible else {
            if window?.isVisible==true {hiddenCardID=tile.id}
            else if status != nil {
                let alert=NSAlert()
                alert.messageText=orbitText("Kart bu profilde görünmüyor","Card is hidden in this profile")
                alert.addButton(withTitle:orbitText("Vazgeç","Cancel"))
                alert.addButton(withTitle:orbitText("Göster","Show"))
                if alert.runModal() == .alertSecondButtonReturn {revealStoredCard(tile.id)}
            }
            return
        }
        panel.orderFront(nil)
        showCardPanel(tile)
        if duration {durationRequest=UUID()}
    }

    func revealStoredCard(_ id:UUID) {
        hiddenCardID=nil
        guard let tile=item(id),writable,!isDesktopIdle,!quitting else{return}
        if !current.contains(id) {pin(tile);return}
        if preferences.hidden {toggleVisibility()}
        if !current.exposed.contains(id) {reveal(id)}
        guard let panel=panels[id],panel.canFit else {noRoom();return}
        panel.present()
        panel.orderFront(nil)
        showCardPanel(tile)
    }
    func closeCardPanel(for id:UUID?=nil) {
        guard let panel=cardPanel,id==nil || panel.cardID==id else{return}
        cardPanel=nil
        panel.delegate=nil
        panel.orderOut(nil)
        panel.contentView=nil
        panel.close()
    }
    func showCardPanel(_ tile:Tile) {
        guard !quitting,!tile.isPreview,let source=panels[tile.id],let screen=source.screen ?? preferredDisplay else{return}
        if cardPanel?.cardID==tile.id {cardPanel?.makeKeyAndOrderFront(nil);return}
        closeCardPanel()
        let height:CGFloat
        switch tile.panel {
        case .timer,.three,.calendar,.limits,.shuttle:height=594
        case .weather,.radar,.air,.music,.audio:height=480
        case nil where tile.kind.isTimer:height=548
        default:height=394
        }
        let panel=CardPanel(desk:self,cardID:tile.id,size:CGSize(width:396,height:height),anchor:source.frame,area:screen.visibleFrame)
        panel.title=tile.modeTitle
        let host=NSHostingView(rootView:Inspector(desk:self,tile:tile,local:true).ignoresSafeArea())
        host.sizingOptions=[]
        panel.contentView=host
        cardPanel=panel
        panel.makeKeyAndOrderFront(nil)
    }
    func showPeersPanel() {
        guard !quitting,let screen=cardPanel?.screen ?? preferredDisplay else{return}
        if let cardPanel,cardPanel.cardID==nil {cardPanel.makeKeyAndOrderFront(nil);return}
        let source=cardPanel?.frame ?? visibleItems.first(where:{$0.panel == .friends}).flatMap{panels[$0.id]?.frame}
        closeCardPanel()
        let host=NSHostingView(rootView:CommunitySheet(desk:self,model:MainActor.assumeIsolated{social},standalone:true).ignoresSafeArea())
        let panel=CardPanel(desk:self,cardID:nil,size:host.fittingSize,anchor:source ?? .zero,area:screen.visibleFrame)
        panel.title=orbitText("Yakınlar ve hesap","Close friends and account")
        panel.contentView=host
        if source==nil {panel.center()}
        cardPanel=panel
        panel.makeKeyAndOrderFront(nil)
    }
}
