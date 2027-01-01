import AppKit

extension Tile {
    /// This list deliberately names only portable visual preferences. New
    /// options, session IDs, provider state and bookmarks are private by default.
    func duplicateRecord()->Record {
        var copy=Record(kind:kind,compact:compact,locked:false,floating:floating,finish:finish,
                        accent:accent,scale:scale,panel:panel,followsStyle:followsStyle,followsScale:followsScale)
        if let ink=inkDesign {
            copy.options[InkDesign.key]="1"
            switch ink {
            case .gap:copy.options["orbitGap"]="1"
            case .lens:copy.options["orbitLens"]="1"
            case .overlap:copy.options["orbitMode"]="overlap"
            default:break
            }
        }
        if !mode.isEmpty {copy.options["orbitMode"]=mode}
        copy.options[Self.coverKey]=options[Self.coverKey]
        if isStudyMode {
            copy.options["studyWork"]=String(studyWork)
            copy.options["studyRest"]=String(studyRest)
            copy.timer.configure(seconds:studyWork)
        } else if kind.isTimer {
            copy.timer.configure(seconds:timer.duration)
        }
        if panel == .clock || kind == .clock || kind == .simpleClock || kind == .flip {
            if let value=options["12h"],["0","1"].contains(value) {copy.options["12h"]=value}
        }
        if let panel,Desktop.forecasts.contains(panel) {copy.options["forecastDeclined"]="1"}
        return copy
    }
    var hasOpenGap:Bool {inkDesign == .gap && (timer.running || timer.paused || timer.ringing)}
}

extension Desktop {
    func detach(_ tile:Tile) {requestRemoval(tile,everywhere:false)}
    func remove(_ tile:Tile) {requestRemoval(tile,everywhere:true)}

    private func requestRemoval(_ tile:Tile,everywhere:Bool) {
        guard writable,!quitting,!tile.isPreview,item(tile.id)===tile else{return}
        let active=tile.hasOpenGap
        let token=tile.timer.runID
        let profile=board.active
        if everywhere || active {
            let alert=NSAlert()
            alert.alertStyle = .warning
            alert.messageText=everywhere
                ? orbitText("“\(tile.modeTitle)” her yerden silinsin mi?","Delete “\(tile.modeTitle)” from all profiles?")
                : orbitText("“\(tile.modeTitle)” bu profilden kaldırılsın mı?","Remove “\(tile.modeTitle)” from this profile?")
            var detail=[String]()
            if active {
                detail.append(orbitText("Tur biter. Çalıştığın süre kaydedilir.","Your session ends. Your study time is saved."))
            }
            if everywhere {
                let names=board.profiles.filter{$0.contains(tile.id)}.map(\.title)
                if !names.isEmpty {detail.append(names.joined(separator:", "))}
                detail.append(orbitText("Kartın yerel içeriği silinir. Dosyalar ve çalışma geçmişi korunur.",
                                        "Local card data is deleted. Files and study history are kept."))
            }
            alert.informativeText=detail.joined(separator:"\n")
            let cancel=alert.addButton(withTitle:orbitText("Vazgeç","Cancel"))
            cancel.keyEquivalent="\r"
            let accept=alert.addButton(withTitle:active ? orbitText("Bitir ve kaldır","End and remove"):
                                        orbitText("Her yerden sil","Delete from all profiles"))
            accept.keyEquivalent=""
            accept.hasDestructiveAction=true
            guard alert.runInFront() == .alertSecondButtonReturn,
                  board.active==profile,token==tile.timer.runID,active==tile.hasOpenGap else{return}
        }
        let place=panels[tile.id].flatMap{$0.isVisible ? $0.frame:nil}
        let removed=commitRemoval(tile,everywhere:everywhere,ending:active ? token:nil)
        // While the desk is arranged, its own bar takes back everything at once.
        if removed, !everywhere, !arranging, let place {
            MainActor.assumeIsolated { ReturnLine.offer(at: place, on: self) }
        }
    }

    /// Persist the proposed board, records and study spans in one file change.
    /// Until this succeeds the running clock, alerts, windows and notes remain
    /// attached to the original card. An old save completion cannot undo it.
    @discardableResult func commitRemoval(_ tile:Tile,everywhere:Bool,ending id:UUID?)->Bool {
        guard writable,hasStarted,!quitting,!tile.isPreview,!retryingSave,saveIssue==nil,
              item(tile.id)===tile,everywhere || current.contains(tile.id),
              !tile.hasOpenGap || (id != nil && id==tile.timer.runID),
              id==nil || tile.hasOpenGap else{return false}
        var next=snapshot()
        guard var saved=next.board,let index=next.items.firstIndex(where:{$0.id==tile.id}) else{return false}
        if everywhere {
            next.items.remove(at:index)
            for i in saved.profiles.indices {saved.profiles[i].remove(tile.id)}
            saved.pinned.remove(tile.id)
            saved.undo=nil
        } else {
            if !arranging {saved.undo=saved.current;saved.current.remove(tile.id)}
            if tile.hasOpenGap {
                next.items[index].timer.silence()
                next.items[index].options["inkTaskID"]=nil
                next.items[index].options["inkTaskCardID"]=nil
            }
        }
        if everywhere || tile.hasOpenGap,let row=focus.gapEntry(tile),!row.completed {
            // The same underlying timer can belong to multiple profiles.
            // Closing it records only the elapsed interval, once per run ID.
            if row.seconds>0 {next.focus?.complete(row)}
            else {next.focus?.sessions[row.id]=nil}
        }
        saved.normalize(next.items)
        next.board=saved
        guard commitLayout(next) else{return false}

        if everywhere || tile.hasOpenGap {
            focus.remove(tile)
            if let history=next.focus,history != focus.archive {focus.archive=history}
            tile.stopSound()
            if !everywhere {
                tile.timer=next.items[index].timer
                tile.options=next.items[index].options
            }
        }
        if everywhere {
            if tile.panel == .calendar || tile.panel == .shuttle {tile.campus.remove(tile)}
            if tile.panel == .three {MainActor.assumeIsolated {tile.studySession.shutdown()}}
            changes.removeValue(forKey:tile.id)
            panels.removeValue(forKey:tile.id)?.leave()
            tile.desktop=nil
            for i in board.profiles.indices {board.profiles[i].remove(tile.id)}
            board.pinned.remove(tile.id);board.undo=nil;editStart?.remove(tile.id)
            itemsByID[tile.id]=nil;timed[tile.id]=nil;items.removeAll{$0.id==tile.id}
        } else {
            if !arranging {board.undo=saved.undo}
            board.current.remove(tile.id)
            panels.removeValue(forKey:tile.id)?.leave()
        }
        closeCardPanel(for:tile.id)
        if editing?.id==tile.id {editing=nil}
        reconcile()
        tick()
        return true
    }
}
