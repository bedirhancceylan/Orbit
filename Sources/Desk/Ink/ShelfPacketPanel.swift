import SwiftUI
import UniformTypeIdentifiers

struct ShelfPacketPanel:View {
    let urls:[URL]
    let finish:(String?)->Void
    @State private var review=ShelfPacket.Review([])
    @State private var reading=true
    @State private var exporting=false
    @State private var failed=false
    @State private var saved:URL?
    @State private var pending:Task<Void,Never>?
    @State private var dialog:NSSavePanel?

    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            if reading {
                ProgressView(orbitText("Sayfalar hazırlanıyor…","Preparing pages…"))
                    .lateSign().frame(maxWidth:.infinity,minHeight:90)
                cancel
            } else if let saved {
                Label(orbitText("PDF kaydedildi.","PDF saved."),systemImage:"checkmark.circle.fill")
                    .font(.headline).foregroundStyle(InkColor.mint)
                Text(saved.lastPathComponent).lineLimit(1).truncationMode(.middle)
                HStack {
                    Button(orbitText("Kapat","Close")){finish(nil)}.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(orbitText("Finder'da göster","Show in Finder")) {
                        NSWorkspace.shared.activateFileViewerSelecting([saved])
                        finish(nil)
                    }.buttonStyle(.borderedProminent)
                }
            } else {
                ViewThatFits(in:.vertical) {
                    ShelfPacketOrder(review:$review).fixedSize(horizontal:false,vertical:true)
                    ScrollView {ShelfPacketOrder(review:$review)}
                }.frame(maxHeight:max(96,min(530,(NSScreen.main?.visibleFrame.height ?? 700)-156)))
                if failed {
                    Label(orbitText("Kaydedilemedi","Couldn’t save"),systemImage:"exclamationmark.circle")
                        .foregroundStyle(InkColor.red)
                }
                ShelfPacketControls(review:$review,exporting:exporting,cancel:{finish(nil)},export:export)
            }
        }.disabled(exporting).frame(width:364).padding(18)
        .background(InkColor.black).environment(\.colorScheme,.dark)
        .onDisappear {cancelExport()}
        .task(id:urls) {
            cancelExport()
            failed=false
            reading=true
            saved=nil
            review=ShelfPacket.Review([])
            let job=Task.detached(priority:.userInitiated){ShelfPacket.scan(urls)}
            let entries=await withTaskCancellationHandler(operation:{await job.value},onCancel:{job.cancel()})
            guard !Task.isCancelled else{return}
            review=ShelfPacket.Review(entries)
            reading=false
        }
    }

    private var cancel:some View {
        Button(orbitText("Vazgeç","Cancel")){finish(nil)}.keyboardShortcut(.cancelAction)
    }

    private func cancelExport() {
        pending?.cancel()
        dialog?.cancel(nil)
        dialog=nil
    }

    private func export() {
        guard review.ready,!exporting else{return}
        let entries=review.included
        exporting=true
        failed=false
        pending=Task { @MainActor in
            defer {exporting=false;pending=nil}
            do {
                let job=Task.detached(priority:.userInitiated){try ShelfPacket.assemble(entries)}
                let data=try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
                try Task.checkCancellation()
                let panel=NSSavePanel()
                panel.allowedContentTypes=[.pdf]
                panel.nameFieldStringValue=orbitText("Orbit Paketi.pdf","Orbit Packet.pdf")
                panel.message=orbitText("Yeni bir dosya adı seç. Mevcut dosyalar korunur.",
                                        "Choose a new file name. Existing files are preserved.")
                dialog=panel
                let question=DeskQuestion(panel)
                let response=await panel.begin()
                question.end()
                dialog=nil
                guard response == .OK,let destination=panel.url,!Task.isCancelled else{return}
                let writer=Task.detached(priority:.userInitiated) {
                    try ShelfPacket.writeNew(data,to:destination,sources:urls)
                }
                try await withTaskCancellationHandler(operation:{try await writer.value},onCancel:{writer.cancel()})
                if !Task.isCancelled {saved=destination}
            } catch {
                if !Task.isCancelled {failed=true}
            }
        }
    }
}

struct ShelfPacketControls:View {
    @Binding var review:ShelfPacket.Review
    let exporting:Bool
    let cancel:()->Void
    let export:()->Void
    var body:some View {
        HStack(spacing:10) {
            Button(orbitText("Vazgeç","Cancel"),action:cancel).keyboardShortcut(.cancelAction)
            Spacer(minLength:0)
            if !review.included.isEmpty && !review.ready {
                Button(orbitText("Seçilenlerle sürdür","Continue with selection")) {
                    review.acceptExclusions()
                }.buttonStyle(.borderedProminent)
            } else {
                Button(action:export) {
                    HStack(spacing:7) {
                        if exporting {ProgressView().controlSize(.small)}
                        else {Image(systemName:"square.and.arrow.down")}
                        Text(orbitText("Yeni PDF kaydet…","Save new PDF…"))
                    }
                }.buttonStyle(.borderedProminent).disabled(!review.ready)
            }
        }.controlSize(.large)
    }
}

struct ShelfPacketOrder:View {
    @Binding var review:ShelfPacket.Review
    private var summary:String {
        let count=review.included.count,pages=review.pages
        let sources=count==1 ? "1 source":"\(count) sources"
        let total=pages==1 ? "1 page":"\(pages) pages"
        return orbitText("\(count) kaynak · \(pages) sayfa",sources+" · "+total)
    }

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(orbitText("Paketi kontrol et","Review PDF"))
                    .font(.system(size:21,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength:0)
                Text(summary).font(.callout.monospacedDigit()).foregroundStyle(InkColor.blue)
            }
            if !review.included.isEmpty {
                list(review.included,maximum:4,included:true)
                if let entry=review.focused,let range=review.range(for:entry.id) {
                    detail(entry,range:range)
                }
            }
            let excluded=review.excluded
            if !excluded.isEmpty {
                Label(orbitText("\(excluded.count) öğe dışarıda",excluded.count==1 ? "1 item excluded":"\(excluded.count) items excluded"),
                      systemImage:"exclamationmark.circle")
                    .foregroundStyle(.orange).font(.callout.bold())
                list(excluded,maximum:2,included:false)
            }
            Text(orbitText("Paket yalnız görünen sayfaları içerir.","The packet includes visible pages only."))
                .font(.callout).foregroundStyle(InkColor.gray).fixedSize(horizontal:false,vertical:true)
        }
    }

    @ViewBuilder private func list(_ rows:[ShelfPacket.Entry],maximum:Int,included:Bool)->some View {
        let items=VStack(spacing:4) {
            ForEach(rows) {entry in row(entry,included:included)}
        }
        if rows.count>maximum {
            ScrollView {items}.frame(height:CGFloat(maximum*42))
        } else {items}
    }

    private func row(_ entry:ShelfPacket.Entry,included:Bool)->some View {
        let name=entry.url.isFileURL ? entry.url.lastPathComponent:entry.url.host ?? ""
        let active=entry.id==review.focusID
        return HStack(spacing:6) {
            let label=HStack(spacing:7) {
                    Image(systemName:entry.isPDF ? "doc.text":"photo").accessibilityHidden(true)
                    Text(name).lineLimit(1).truncationMode(.middle).help(name)
                    Spacer(minLength:2)
                    if let range=review.range(for:entry.id) {
                        Text(numbers(range)).monospacedDigit().foregroundStyle(InkColor.blue)
                            .fixedSize().accessibilityLabel(rangeLabel(range))
                    } else if let issue=entry.issue {
                        Text(issue.localizedDescription).font(.caption).foregroundStyle(InkColor.gray)
                            .lineLimit(2).layoutPriority(1)
                    } else {
                        Text(review.mayInclude(entry) ? orbitText("Dışarıda kalan öğe","Excluded item"):
                                ShelfMedia.Issue.tooMany.localizedDescription)
                            .font(.caption).foregroundStyle(InkColor.gray).lineLimit(2).layoutPriority(1)
                    }
                }.frame(maxWidth:.infinity).contentShape(Rectangle())
            if included {
                Button {review.focus(entry.id)} label:{label}
                    .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
            } else {label}
            if entry.issue==nil {
                Toggle(name,isOn:Binding(get:{included},set:{_ in review.toggle(entry.id)}))
                    .labelsHidden().toggleStyle(.checkbox).disabled(!included && !review.mayInclude(entry))
                    .accessibilityLabel(name)
            }
        }.padding(.horizontal,10).frame(height:38)
            .background(.white.opacity(active ? 0.13:0.05),in:RoundedRectangle(cornerRadius:9))
    }

    private func numbers(_ range:ClosedRange<Int>)->String {
        range.lowerBound==range.upperBound ? "\(range.lowerBound)":"\(range.lowerBound)–\(range.upperBound)"
    }
    private func rangeLabel(_ range:ClosedRange<Int>)->String {
        let n=numbers(range)
        return orbitText("Sayfa "+n,(range.lowerBound==range.upperBound ? "Page ":"Pages ")+n)
    }

    private func detail(_ entry:ShelfPacket.Entry,range:ClosedRange<Int>)->some View {
        HStack(spacing:11) {
            if let first=entry.thumbnail {preview(first,page:range.lowerBound)}
            if let last=entry.lastThumbnail {preview(last,page:range.upperBound)}
            VStack(alignment:.leading,spacing:6) {
                Text(entry.url.lastPathComponent).font(.callout.bold()).lineLimit(1).truncationMode(.middle)
                Text(rangeLabel(range)).monospacedDigit().font(.callout)
                HStack(spacing:6) {
                    move(-1,"arrow.up",orbitText("Yukarı","Move up"))
                    move(1,"arrow.down",orbitText("Aşağı","Move down"))
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.frame(height:92)
    }

    private func preview(_ image:CGImage,page:Int)->some View {
        Image(image,scale:2,label:Text(orbitText("Sayfa \(page)","Page \(page)"))).resizable().scaledToFit().frame(width:58,height:82)
    }
    private func move(_ direction:Int,_ icon:String,_ label:String)->some View {
        Button {review.move(by:direction)} label:{Label(label,systemImage:icon)}
            .keyboardShortcut(direction<0 ? .upArrow:.downArrow,modifiers:.command)
            .controlSize(.small).disabled(!review.canMove(by:direction))
    }
}
