import SwiftUI

extension Tile {
    /// Nothing until somebody sets a rule. A card without rules stores nothing about them.
    var shelfRules: ShelfRules? {
        get { ShelfRules(stored: options[ShelfRules.key]) }
        set { options[ShelfRules.key] = newValue?.stored }
    }
}

extension FileList {
    /// Rules that are taken away can come back, like a file that is taken off the shelf.
    func setRules(_ rules: ShelfRules?) {
        let old = tile.shelfRules
        guard !tile.isPreview, rules != old else { return }
        tile.shelfRules = rules
        guard rules == nil, let old else { return }
        notice = .undo(orbitText("Teslim kuralları kaldırıldı", "Submission rules removed")) { [weak self] in
            // Rules that somebody has set since then stay.
            guard let self, self.tile.shelfRules == nil else { return }
            self.tile.shelfRules = old
        }
    }
}

/// The popover with the three rules of a submission.
struct ShelfRulesPanel: View {
    private enum Field { case formats, count, limit }
    /// The fields, and beside the last one the longest size.
    private static let room: CGFloat = 156
    let current: ShelfRules?
    /// Nothing takes the rules away.
    let save: (ShelfRules?) -> Void
    let close: () -> Void
    @State private var draft: ShelfRuleDraft
    @FocusState private var focused: Field?

    init(current: ShelfRules?, draft: ShelfRuleDraft? = nil, save: @escaping (ShelfRules?) -> Void, close: @escaping () -> Void) {
        self.current = current
        self.save = save
        self.close = close
        _draft = State(initialValue: draft ?? ShelfRuleDraft(current))
    }
    private var ready: Bool { draft.rules.map { !$0.isEmpty || current != nil } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(orbitText("Teslim kontrolü", "Submission check")).font(.system(size: 15, weight: .semibold))
            VStack(spacing: 8) {
                row(orbitText("Biçim", "Format")) { field("pdf, docx", $draft.formats, .formats, Self.room, orbitText("Biçim", "Format")) }
                row(orbitText("Dosya sayısı", "Number of files")) { field("3", $draft.count, .count, 60, orbitText("Dosya sayısı", "Number of files")) }
                row(orbitText("Dosya başına en fazla", "Largest size per file")) {
                    field("10", $draft.limit, .limit, 60, orbitText("Dosya başına en fazla, megabayt", "Largest size per file, megabytes"))
                    // 10,125 and 10.125 look alike, so the field says what it has understood.
                    if let size = draft.understood {
                        Text(verbatim: size).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                            .accessibilityLabel(orbitText("Anlaşılan boyut", "Understood size") + " " + size.dropFirst(2))
                    } else {
                        Text(verbatim: "MB").accessibilityHidden(true)
                    }
                }
            }
            Text(draft.rules == nil ? orbitText("Biçime pdf gibi bir uzantı, diğer alanlara sıfırdan büyük bir sayı yaz.", "Enter an ending like pdf for the format and a number above zero in the other fields.")
                                    : orbitText("Boş bıraktığın kurala bakılmaz. Dosyalar bu Mac’te kalır ve değiştirilmez.", "A rule you leave empty is not checked. Your files stay on this Mac and are never changed."))
                .font(.system(size: 12)).foregroundStyle(draft.rules == nil ? AnyShapeStyle(WorkInk.ember) : AnyShapeStyle(.secondary))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if current != nil { Button(orbitText("Kuralları kaldır", "Remove rules"), role: .destructive) { save(nil) } }
                Spacer()
                Button(orbitText("Vazgeç", "Cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(orbitText("Kaydet", "Save"), action: commit).keyboardShortcut(.defaultAction).disabled(!ready)
            }
        }
        .font(.system(size: 13)).clockPanel(width: 336).onAppear { focused = .formats }
    }
    private func commit() {
        guard ready, let rules = draft.rules else { return }
        save(rules.isEmpty ? nil : rules)
    }
    private func row<Fields: View>(_ name: String, @ViewBuilder _ fields: () -> Fields) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: name).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            HStack(spacing: 6) { fields() }.frame(width: Self.room, alignment: .leading)
        }
    }
    private func field(_ example: String, _ text: Binding<String>, _ place: Field, _ width: CGFloat, _ label: String) -> some View {
        TextField(example, text: text).textFieldStyle(.roundedBorder).disableAutocorrection(true).frame(width: width)
            .focused($focused, equals: place).accessibilityLabel(label)
    }
}
