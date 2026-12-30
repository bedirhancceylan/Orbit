import SwiftUI

struct StudyResumeMarker:View {
    let show:() -> Void
    var body:some View {
        Button(action:show) {
            Image(systemName:"doc.text").frame(width:23,height:28).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(StudyResumeEditor.title).help(StudyResumeEditor.title)
    }
}

extension View {
    @MainActor func studyResumePopover(tile:Tile,id:UUID,selection:Binding<UUID?>,focus:Binding<UUID?>) -> some View {
        popover(isPresented:Binding(get:{ selection.wrappedValue==id },set:{ visible in
            if !visible && selection.wrappedValue==id { selection.wrappedValue=nil }
        })) {
            StudyResumeEditor(tile:tile,id:id) { row in
                guard tile.studySession.focusCandidate(row.id)==row else{return}
                focus.wrappedValue=row.id
            }.id(id)
        }
    }
}

struct StudyResumeEditor:View {
    @ObservedObject private var tile:Tile
    @ObservedObject private var session:StudySession
    @Environment(\.dismiss) private var dismiss
    private let id:UUID
    private let focus:(StudyAction) -> Void
    @State private var generation:UUID
    @State private var selectedID:UUID
    @State private var draft:String

    init(tile:Tile,id:UUID,focus:@escaping (StudyAction)->Void) {
        self.tile=tile
        self.session=tile.studySession
        self.id=id
        self.focus=focus
        _generation=State(initialValue:tile.studySession.resumeGeneration)
        _selectedID=State(initialValue:id)
        _draft=State(initialValue:tile.studySession.resumeNote(for:id) ?? "")
    }

    static var title:String { orbitText("Nerede kaldım?","Resume note") }
    private var current:StudyAction? {
        guard selectedID==id,session.resumeGeneration==generation else {return nil}
        return session.resumeRow(id)
    }

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            if let row=current {
                let saved=session.resumeNote(for:id)
                let tooLong=draft.count>StudySession.resumeLimit
                Text(Self.title).font(.headline)
                ResumeInput(text:$draft).frame(height:76)
                    .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(Color.secondary.opacity(0.35)))
                if tooLong {
                    Text("\(draft.count) / \(StudySession.resumeLimit)").font(.caption).foregroundStyle(.red)
                }
                if saved==nil {
                    Text(orbitText("Kilitlenince veya Orbit kapanınca silinir.","Cleared on lock or when Orbit quits."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                if saved != nil {
                    HStack {
                        Button(orbitText("Sil","Delete"),role:.destructive) { keep("") }
                        Spacer()
                        if row.finished==nil {
                            Button(orbitText("Odaklan","Focus")) {
                                guard let latest=current,latest.finished==nil else {return}
                                close()
                                focus(latest)
                            }.disabled(draft != saved)
                        }
                    }
                }
                HStack {
                    Button(orbitText("Vazgeç","Cancel"),action:close).keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(orbitText("Bu oturumda tut","Keep for this session")) { keep(draft) }
                        .disabled(tooLong || draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }.padding(16).frame(width:328)
            .onAppear { if current==nil { close() } }
            .onChange(of:current?.id) { _,value in if value==nil { close() } }
            .onDisappear { draft="" }
    }

    private func keep(_ text:String) {
        guard current != nil,session.keepResumeNote(text,for:id,generation:generation) else {return}
        close()
    }
    private func close() {
        draft=""
        dismiss()
    }
}

// A dedicated, non-shared plain text view keeps suggestions, undo, Services
// and pasteboard export out of this short-lived note.
private final class ResumeTextView:NSTextView {
    var changed:(String)->Void = { _ in }
    override func didChangeText() {
        super.didChangeText()
        changed(string)
    }
    override func menu(for event:NSEvent) -> NSMenu? { nil }
    override func copy(_ sender:Any?) {}
    override func cut(_ sender:Any?) {}
    override func paste(_ sender:Any?) {}
    override func insertTab(_ sender:Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender:Any?) { window?.selectPreviousKeyView(sender) }
    override func validRequestor(forSendType sendType:NSPasteboard.PasteboardType?,
                                 returnType:NSPasteboard.PasteboardType?) -> Any? { nil }
    override func writeSelection(to pboard:NSPasteboard,type:NSPasteboard.PasteboardType) -> Bool { false }
    override func writeSelection(to pboard:NSPasteboard,types:[NSPasteboard.PasteboardType]) -> Bool { false }
    override func readSelection(from pboard:NSPasteboard,type:NSPasteboard.PasteboardType) -> Bool { false }
    override func readSelection(from pboard:NSPasteboard) -> Bool { false }
}

private struct ResumeInput:NSViewRepresentable {
    @Binding var text:String
    func makeNSView(context:Context) -> NSScrollView {
        let container=NSScrollView()
        container.drawsBackground=false
        container.hasVerticalScroller=true
        container.autohidesScrollers=true
        let input=ResumeTextView(frame:container.bounds)
        input.isRichText=false
        input.drawsBackground=false
        input.textContainerInset=NSSize(width:4,height:6)
        input.font = .systemFont(ofSize:NSFont.systemFontSize)
        input.isHorizontallyResizable=false
        input.isVerticallyResizable=true
        input.autoresizingMask=[.width]
        input.textContainer?.widthTracksTextView=true
        input.allowsUndo=false
        input.usesFindBar=false
        input.isIncrementalSearchingEnabled=false
        input.isAutomaticTextCompletionEnabled=false
        input.isAutomaticTextReplacementEnabled=false
        input.isAutomaticSpellingCorrectionEnabled=false
        input.isContinuousSpellCheckingEnabled=false
        input.isGrammarCheckingEnabled=false
        input.isAutomaticLinkDetectionEnabled=false
        input.isAutomaticDataDetectionEnabled=false
        input.inlinePredictionType = .no
        input.writingToolsBehavior = .none
        input.unregisterDraggedTypes()
        container.documentView=input
        return container
    }
    func updateNSView(_ view:NSScrollView,context:Context) {
        guard let input=view.documentView as? ResumeTextView else {return}
        input.setAccessibilityLabel(StudyResumeEditor.title)
        input.changed={ text=$0 }
        if input.string != text { input.string=text }
    }
    static func dismantleNSView(_ view:NSScrollView,coordinator:()) {
        guard let input=view.documentView as? ResumeTextView else {return}
        input.changed={_ in}
        input.string=""
    }
}
