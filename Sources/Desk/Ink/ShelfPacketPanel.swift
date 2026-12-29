import SwiftUI
import UniformTypeIdentifiers

struct ShelfPacketPanel:View {
    let urls:[URL]
    let finish:(String?)->Void
    @State private var rows=[ShelfPacket.Entry]()
    @State private var selected=Set<URL>()
    @State private var reading=true
    @State private var exporting=false
    @State private var error:String?
    @State private var pending:Task<Void,Never>?
    private var chosen:[ShelfPacket.Entry] {rows.filter{selected.contains($0.id)}}

    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            if reading {
                ProgressView(orbitText("Sayfalar hazırlanıyor…","Preparing pages…"))
                    .frame(width:304,height:100)
            } else {
                ShelfPacketOrder(rows:rows,selected:$selected)
                if let error {
                    Text(error).font(.callout).foregroundStyle(InkColor.red)
                }
                HStack {
                    Button(orbitText("Vazgeç","Cancel")){finish(nil)}.buttonStyle(.plain)
                    Spacer()
                    let available = !chosen.isEmpty && chosen.reduce(0,{$0+$1.pages}) <= ShelfPacket.pageLimit
                    Button {export()} label:{
                        HStack(spacing:7) {
                            if exporting {ProgressView().controlSize(.small)}
                            else {Image(systemName:"square.and.arrow.down")}
                            Text(orbitText("Yeni PDF kaydet…","Save new PDF…"))
                        }.font(.system(size:14,weight:.semibold)).foregroundStyle(InkColor.black)
                            .padding(.horizontal,14).frame(height:34).background(InkColor.blue,in:Capsule())
                    }.buttonStyle(InkPress())
                        .disabled(!available).opacity(available ? 1:0.4)
                }
            }
        }.disabled(exporting).frame(width:310).padding(18)
        .background(InkColor.black).environment(\.colorScheme,.dark)
        .onDisappear {pending?.cancel()}
        .task(id:urls) {
            let job=Task.detached(priority:.userInitiated){ShelfPacket.scan(urls)}
            let entries=await withTaskCancellationHandler(operation:{await job.value},onCancel:{job.cancel()})
            guard !Task.isCancelled else{return}
            rows=entries
            selected=Set(entries.filter{$0.issue==nil}.map(\.id))
            reading=false
        }
    }

    private func export() {
        let entries=chosen
        guard !entries.isEmpty,!exporting else{return}
        exporting=true
        error=nil
        pending=Task { @MainActor in
            defer{exporting=false;pending=nil}
            do {
                let job=Task.detached(priority:.userInitiated){try ShelfPacket.assemble(entries)}
                let data=try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
                guard !Task.isCancelled else{return}
                let panel=NSSavePanel()
                panel.allowedContentTypes=[.pdf]
                panel.nameFieldStringValue=orbitText("Orbit Paketi.pdf","Orbit Packet.pdf")
                panel.message=orbitText("Yeni bir dosya adı seç. Mevcut dosyalar korunur.",
                                        "Choose a new file name. Existing files are preserved.")
                guard await panel.begin() == .OK,let destination=panel.url else{return}
                do {
                    try await Task.detached(priority:.userInitiated) {
                        try ShelfPacket.writeNew(data,to:destination,sources:urls)
                    }.value
                    finish(orbitText("PDF kaydedildi.","PDF saved."))
                } catch {finish(error.localizedDescription)}
            } catch {self.error=error.localizedDescription}
        }
    }
}

struct ShelfPacketOrder:View {
    let rows:[ShelfPacket.Entry]
    @Binding var selected:Set<URL>
    private var pages:Int {rows.reduce(0){$0+(selected.contains($1.id) ? $1.pages:0)}}
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(alignment:.firstTextBaseline) {
                Text(orbitText("PDF Paketi","PDF Packet")).font(.system(size:21,weight:.semibold)).tracking(-0.5)
                Spacer()
                Text(orbitText("\(pages) / 120 sayfa","\(pages) / 120 pages")).monospacedDigit().font(.system(size:13,weight:.medium))
                    .foregroundStyle(pages>ShelfPacket.pageLimit ? InkColor.red:InkColor.blue)
            }
            Capsule().fill(.white.opacity(0.11)).frame(height:4)
                .overlay(alignment:.leading){
                    GeometryReader {box in
                        Capsule().fill(pages>ShelfPacket.pageLimit ? InkColor.red:InkColor.blue)
                            .frame(width:max(0,min(1,CGFloat(pages)/120))*box.size.width)
                    }
                }.accessibilityHidden(true)
            if rows.count>5 {
                ScrollView {list}.frame(height:280)
            } else {list}
            Text(orbitText("Seçilenler iskele sırasıyla birleşir. İlk 16 uygun dosya, dosya başına 24 MB, toplam 96 MB. Görsellerde ilk kare, en çok 48 MP.",
                           "Uses dock order. First 16 eligible files, 24 MB each, 96 MB total. First image frame only, up to 48 MP."))
                .font(.system(size:12)).foregroundStyle(InkColor.gray).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var list:some View {
        VStack(spacing:4) {
            ForEach(rows) {row in
                Button {
                    if !selected.insert(row.id).inserted {selected.remove(row.id)}
                } label: {
                    rowView(row)
                }.buttonStyle(InkPress()).disabled(row.issue != nil)
                    .accessibilityAddTraits(selected.contains(row.id) ? .isSelected:[])
            }
        }
    }
    private func rowView(_ entry:ShelfPacket.Entry)->some View {
        let checked=selected.contains(entry.id)
        let first=1+rows.prefix(while:{$0.id != entry.id}).reduce(0){$0+(selected.contains($1.id) ? $1.pages:0)}
        let last=first+entry.pages-1
        return HStack(spacing:10) {
            if let thumbnail=entry.thumbnail {
                Image(decorative:thumbnail,scale:1).resizable().scaledToFit()
                    .frame(width:35,height:38).clipShape(RoundedRectangle(cornerRadius:4))
            } else {
                Image(systemName:"doc.badge.ellipsis").frame(width:35,height:38)
            }
            VStack(alignment:.leading,spacing:2) {
                Text(entry.url.lastPathComponent).font(.system(size:14,weight:.medium))
                    .lineLimit(1).truncationMode(.middle)
                Text(entry.issue?.localizedDescription ?? orbitText("\(entry.pages) sayfa",entry.pages==1 ? "1 page":"\(entry.pages) pages"))
                    .font(.system(size:12)).foregroundStyle(InkColor.gray)
            }
            Spacer(minLength:2)
            if checked {
                Text(first==last ? "\(first)":"\(first)–\(last)").monospacedDigit()
                    .font(.system(size:12,weight:.semibold)).foregroundStyle(InkColor.blue)
                    .accessibilityLabel(orbitText("Çıktı sayfası \(first) – \(last)","Output pages \(first) to \(last)"))
            }
            if entry.issue==nil {
                Image(systemName:checked ? "checkmark.circle.fill":"circle")
                    .font(.system(size:18)).foregroundStyle(checked ? InkColor.blue:InkColor.gray)
            }
        }.padding(.horizontal,10).frame(height:52)
            .background(.white.opacity(checked ? 0.08:0.035),in:RoundedRectangle(cornerRadius:11))
            .contentShape(Rectangle())
    }
}
