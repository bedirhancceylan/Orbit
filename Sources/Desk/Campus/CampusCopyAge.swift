import SwiftUI

extension CampusCopy {
    /// Says when the file was read. It never says that a date is wrong.
    func text(at now:Date,failed:Bool=false) -> String {
        // Always in the past. The year is needed only when the day could repeat.
        let recent=now.timeIntervalSince(read)<300*86400
        let day=OrbitFormat.current.date(read,template:recent ? "d MMM":"d MMM y")
        return (failed ? orbitText("Yenilenemedi","Refresh failed"):orbitText("Eski veri","Old data"))+" · "+day
    }
    var detail:String {
        orbitText("Takvim dosyası, son okuma ","Calendar file, last read ")+WorkWhen.exact(read)
    }
}

/// Tells on the card how old the calendar file is. A press chooses it again.
struct CampusCopyButton:View {
    enum Look {case pill,line}
    let tile:Tile
    @ObservedObject var session:CampusSession
    let copy:CampusCopy
    let now:Date
    var look=Look.pill
    /// The free space beside a source warning, the narrowest of the three places.
    static let width:CGFloat=172

    /// A place that each face leaves empty, so nothing moves when the words come.
    /// The distance is measured from the lower edge of the card.
    static func place(_ state:InkState,assignment:Bool) -> (alignment:Alignment,bottom:CGFloat) {
        guard case .upcoming(let event)=state else {return (.bottom,6)}
        guard assignment,event.assignment != nil else {return (.bottom,37)}
        return event.partial || event.denied ? (.bottomTrailing,9):(.bottomLeading,50)
    }

    private var failed:Bool {session.failedCopy==copy.source}
    private var title:String {
        session.importBusy ? orbitText("Takvim okunuyor…","Reading calendar…"):copy.text(at:now,failed:failed)
    }
    private var help:String {[failed ? session.note:nil,copy.detail].compactMap{$0}.joined(separator:"\n")}
    var body:some View {
        Button {session.importFile(tile,replacing:copy.source)} label:{
            switch look {
            case .pill:
                Snug(limit:Self.width) {
                    words(12).padding(.horizontal,10).frame(height:22)
                        .foregroundStyle(InkColor.hex(0xffb861)).background(InkColor.hex(0x28292e),in:Capsule())
                }.frame(height:28).contentShape(Rectangle())
            case .line:
                Snug(limit:150) {words(10)}.foregroundStyle(Metrics.amber)
                    .frame(height:24,alignment:.bottom).contentShape(Rectangle())
            }
        }.buttonStyle(.plain).disabled(session.importBusy).help(help)
            .accessibilityLabel(title+". "+help)
            .accessibilityHint(orbitText("Takvim dosyasını yeniden seç","Choose the calendar file again"))
    }
    private func words(_ size:CGFloat) -> some View {
        HStack(spacing:4) {
            Text(title).font(.system(size:size,weight:.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75)
            Image(systemName:"arrow.clockwise").font(.system(size:size-2,weight:.bold)).accessibilityHidden(true)
        }
    }
}

/// The same news in the plans of Nova. The file can belong to another card.
struct CampusCopyRow:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    let now:Date
    let warning:Color
    let ink:Color
    var body:some View {
        if let copy=tile.campusAgenda.doubtful([],at:now,failed:session.failedCopy) {
            let failed=session.failedCopy==copy.source
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:8) {
                    Text(copy.text(at:now,failed:failed)).font(.system(size:13,weight:.medium)).foregroundStyle(warning)
                        .lineLimit(1).minimumScaleFactor(0.85).help(copy.detail).accessibilityLabel(copy.text(at:now,failed:failed)+". "+copy.detail)
                    Spacer(minLength:0)
                    Button(orbitText("Dosyayı yenile","Refresh file")) {session.importFile(tile,replacing:copy.source)}
                        .foregroundStyle(ink).frame(minHeight:32).disabled(session.importBusy)
                }
                if failed,let note=session.note {
                    Text(note).font(.caption).foregroundStyle(warning).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
    }
}
