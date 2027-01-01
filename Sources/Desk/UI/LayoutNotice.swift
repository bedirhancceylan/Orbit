import SwiftUI

/// A save failure never borrows the dismiss action of a transient notice.
/// In particular, retrying a write must not reload the file being edited.
struct LayoutNotice:View {
    @ObservedObject var desk:Desktop
    @Environment(\.colorScheme) private var scheme
    @State private var reviewing=false
    @State private var verified:LayoutFile.Backup?
    @State private var checked=false
    @State private var choosing=false
    @State private var replacing=false
    @State private var refused:LayoutFile.Problem?
    private var style:ShellStyle {ShellStyle(scheme)}
    private var readOnly:String {orbitText("Salt okunur","Read-only")}
    private var needsBackup:Bool {
        if desk.isReadOnly {return true}
        guard let issue=desk.saveIssue else{return false}
        return !issue.canRetry && issue != .conflict
    }
    private var heading:String {
        if desk.isReadOnly {return orbitText("Düzen açılamadı","Layout unavailable")+" · "+readOnly}
        return orbitText("Değişiklikler kaydedilemedi","Changes not saved")
    }
    private var reason:String {
        if let refused,desk.isReadOnly || desk.saveIssue == .conflict {
            return orbitText("Seçim uygulanamadı, hiçbir şey değişmedi. ","Your choice could not be applied and nothing changed. ")+refused.localizedDescription
        }
        if let issue=desk.saveIssue {return issue.localizedDescription}
        let problem=desk.failure ?? ""
        guard desk.isReadOnly,checked else {return problem}
        return problem+" "+(verified==nil ? orbitText("Doğrulanmış yedek yok.","No verified backup.")
                                          : orbitText("Son yedekle devam edebilirsin.","You can continue with the last backup."))
    }
    var body:some View {
        let color=desk.isReadOnly ? style.warning:style.danger
        ViewThatFits(in:.horizontal) {
            HStack(spacing:12) {description(color).fixedSize();actions.fixedSize()}
            VStack(alignment:.leading,spacing:8) {description(color);actions}
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .padding(.horizontal,16).padding(.vertical,12)
        .background(color.opacity(0.09),in:RoundedRectangle(cornerRadius:12,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:12,style:.continuous).strokeBorder(color.opacity(0.25)))
        .task(id:needsBackup) {
            verified=nil
            checked=false
            guard needsBackup else {return}
            let file=desk.file
            let value=await Task.detached(priority:.utility) {try? file.findBackup()}.value
            guard !Task.isCancelled else{return}
            verified=value
            checked=true
        }
        .confirmationDialog(orbitText("Hangi düzenle devam edilsin?","Which desk do you want to keep?"),isPresented:$choosing) {
            Button(orbitText("Ekrandaki düzen","The desk on screen")) {refused=nil;desk.keepScreen()}
            Button(orbitText("Dosyadaki düzen","The desk in the file")) {refused=desk.openChangedFile()}
            Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
        } message:{
            Text(orbitText("Seçmediğin düzen silinmez. Aynı klasörde, adı layout.json.conflict ile başlayan bir kopyada kalır.",
                           "The other desk is not deleted. It stays in the same folder as a copy whose name starts with layout.json.conflict."))
        }
        .sheet(isPresented:$reviewing) {
            if let verified {review(verified)}
        }
    }

    private func description(_ color:Color)->some View {
        HStack(alignment:.top,spacing:12) {
            Image(systemName:desk.isReadOnly ? "lock.fill":"exclamationmark.triangle.fill")
                .foregroundStyle(color).font(.system(size:16))
            VStack(alignment:.leading,spacing:4) {
                Text(heading).font(ShellStyle.action).foregroundStyle(style.text)
                Text(reason).font(ShellStyle.body).foregroundStyle(style.muted)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }.accessibilityElement(children:.combine)
    }
    private var actions:some View {
        HStack(spacing:8) {
            if needsBackup && (verified != nil || desk.isReadOnly) {
                Button(desk.isReadOnly ? orbitText("Yedeği incele…","Review backup…"):orbitText("Kurtarma seçenekleri","Recovery options")) {
                    guard verified != nil else{return}
                    reviewing=true
                }.buttonStyle(ShellButton(.quiet)).disabled(verified==nil)
            }
            if desk.saveIssue == .conflict {
                Button(orbitText("Düzeni seç…","Choose a desk…")) {choosing=true}.buttonStyle(ShellButton())
            }
            if desk.isReadOnly || desk.saveIssue?.canRetry==true {
                Button(orbitText("Yeniden dene","Retry")) {
                    if desk.isReadOnly {refused=nil;desk.openAgain()} else {desk.retrySave()}
                }.buttonStyle(ShellButton()).disabled(desk.retryingSave)
            }
        }
    }
    private func sample(_ row:Record)->Tile {
        let tile=Tile(row,preview:true)
        tile.covered=desk.mustCover(tile)
        return tile
    }
    /// A failed save can have a live timer and an unsaved draft. Inspect
    /// backup titles without swapping out the active board or mounting cards.
    private func review(_ backup:LayoutFile.Backup)->some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(orbitText("Yedeği incele","Review backup")).font(ShellStyle.section)
                Spacer()
                Label(readOnly,systemImage:"lock").foregroundStyle(style.warning)
            }
            if let date=backup.date {
                Text(OrbitFormat.current.date(date,template:"dMMMMy")+" · "+OrbitFormat.current.time(date))
            }
            Text(orbitText("İnceleme sırasında dosyaya yazılmaz.","Reviewing will not write to the file."))
                .foregroundStyle(style.muted)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:10) {
                    ForEach(backup.archive.items,id:\.id) {row in
                        let tile=sample(row)
                        Label(tile.shownTitle,systemImage:row.kind.icon).font(ShellStyle.action)
                        Card(tile:tile,shadow:false)
                            .allowsHitTesting(false).accessibilityHidden(true)
                            .frame(maxWidth:.infinity)
                            .padding(.bottom,12)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack {
                Spacer()
                Button(orbitText("Kapat","Close")){reviewing=false}.keyboardShortcut(.cancelAction).buttonStyle(ShellButton())
                if desk.isReadOnly {
                    Button(orbitText("Bu yedeği kullan…","Use this backup…")) {replacing=true}.buttonStyle(ShellButton(.primary))
                }
            }
            .confirmationDialog(orbitText("Bu yedekle devam edilsin mi?","Continue with this backup?"),isPresented:$replacing) {
                Button(orbitText("Yedeği kullan","Use backup")) {reviewing=false;refused=desk.useBackup(backup)}
                Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
            } message:{
                Text(orbitText("Kartların, ayarların ve çalışma geçmişin yedekteki hâline döner. Şimdiki dosya silinmez. Aynı klasörde, adı layout.json.unread ile başlayan bir kopyada kalır.",
                               "Your cards, settings and study history return to the state in the backup. The present file is not deleted. It stays in the same folder as a copy whose name starts with layout.json.unread."))
            }
        }.padding(CardLook.inset).frame(width:420,height:360).background(style.window)
    }
}
