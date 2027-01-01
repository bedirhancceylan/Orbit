import Foundation
import Darwin

/// All reads and writes go through one serial writer. A process lock and exact
/// snapshot comparison guard even unbundled launches from Xcode.
final class LayoutFile {
    enum Problem:Error,LocalizedError {
        case newer, unreadable, corrupt, readOnly, conflict, invalid, full, temporary
        var errorDescription:String? {
            switch self {
            case .newer:return orbitText("Bu kayıt daha yeni bir Orbit sürümü gerektiriyor.","This layout requires a newer version of Orbit.")
            case .unreadable:return orbitText("Kayıt okunamıyor. Erişimi kontrol et.","Cannot read the file. Check access.")
            case .corrupt:return orbitText("Kayıt biçimi bozuk. Özgün dosya korunuyor.","The file is damaged. The original is preserved.")
            case .readOnly:return orbitText("Orbit, Application Support/KiyiDesktop klasörüne yazamıyor. Yazma iznini geri ver, sonra yeniden dene.",
                                              "Orbit cannot write to Application Support/KiyiDesktop. Restore write permission, then try again.")
            case .conflict:return orbitText("Düzen dosyasını başka bir program veya ikinci bir Orbit değiştirdi. Sen seçim yapana kadar hiçbir şey kaydedilmez.",
                                              "Another program or a second Orbit changed the layout file. Nothing is saved until you choose.")
            case .invalid:return orbitText("Kayıt bütünlük denetimini geçemedi.","The layout failed validation.")
            case .full:return orbitText("Diskte yeterli boş alan yok.","Not enough disk space.")
            case .temporary:return orbitText("Geçici bir sorun nedeniyle kayıt tamamlanamadı.","A temporary issue prevented saving.")
            }
        }
    }
    enum Step { case staging, takeover }
    struct Archive: Codable {
        var version=2
        var items:[Record]
        var preferences:Preferences?
        var board:OrbitBoard?
        var focus:FocusArchive?
        var counterDay:[StudySpan]?
        var quarantine:[Data]?
        /// The build that saved the file. Older builds ignore it and drop it.
        var build:Int?
    }
    let url:URL
    /// Fields that a newer build added are unknown here and leave the file at
    /// the next save. Its build number is the only sign that they were there.
    var build=Bundle.main.bundleIdentifier=="local.kiyi.desktop"
        ? (Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String).flatMap(Int.init):nil
    private let queue=DispatchQueue(label:"Orbit.layout.writer",qos:.utility)
    private var previous:Data?
    // Safe to reuse only while file bytes match the last verified read. The
    // lock and byte comparisons before both staging and takeover still apply.
    private var preserveLegacy=false
    private var preserveRetired=false
    private(set) var savedByNewerBuild=false
    /// What the last load left out. The original is copied before a save.
    private(set) var leftOut=Set<LayoutPart>()
    private var loaded=false
    private var damaged=false
    // An explicit successful load is the only way to establish a new base.
    // A queued flush must not write past a lock conflict on an older edit.
    private var conflicted=false
    var inject:((Step)throws->Void)?
    init(url:URL){self.url=url}
    var backup:URL {url.appendingPathExtension("last-good")}
    var legacy:URL {url.appendingPathExtension("pre-orbit")}
    var beforeRetirement:URL {url.appendingPathExtension("pre-4-1")}
    /// The desk that the person did not choose after a conflict.
    var contested:URL {url.appendingPathExtension("conflict")}
    /// A layout that could not be read in full.
    var unread:URL {url.appendingPathExtension("unread")}
    /// The last layout of a newer build before this one saved over it.
    var newer:URL {url.appendingPathExtension("newer")}
    var staged:URL {url.appendingPathExtension("pending")}

    /// Reads a layout that must be whole. Only `load` and the backup may leave
    /// unreadable parts out.
    static func decode(_ data:Data) throws -> Archive {
        let read=try readArchive(data)
        guard read.parts.isEmpty else {throw Problem.invalid}
        return read.archive
    }

    private static func isLivingDesk(_ row:Record) -> Bool {
        row.panel == .desk && row.kind == .mac && row.options["orbitMode"] == "living"
    }

    /// Decode surviving rows, timers and focus history from the original bytes
    /// even if an older enum case prevents decoding the archive as a whole.
    private struct Recovery:Decodable {
        let version:Int
        let items:[Kept<Record>]
        let focus:KeptFocus?
        let counterDay:[Kept<StudySpan>]?
        let preferences:Kept<Preferences>?
        let quarantine:[Data]?
        let build:Kept<Int>?
    }
    private struct BoardOnly:Decodable { let board:OrbitBoard? }

    /// Only these exact historical identifiers are eligible for retirement.
    /// Validate the full record against the existing schema with the obsolete
    /// identifiers omitted. Never use the validation stand-in as a widget.
    private static func retiredID(_ object:Any, decoder:JSONDecoder) -> UUID? {
        guard var fields = object as? [String:Any], let kind = fields["kind"] as? String else {return nil}
        let oldCourse = kind == "folder" && fields["panel"] as? Int == 24
        let oldTokens = kind == "ai" && (fields["panel"] == nil || fields["panel"] is NSNull)
        guard oldCourse || oldTokens else {return nil}
        fields.removeValue(forKey:"panel")
        fields["kind"] = Kind.folder.rawValue
        guard let bytes = try? JSONSerialization.data(withJSONObject:fields),
              let row = try? decoder.decode(Record.self,from:bytes),
              OrbitLocation(row).valid, row.timer.validForStorage else {return nil}
        return row.id
    }

    private static func readArchive(_ data:Data) throws -> (archive:Archive, retired:Bool, parts:Set<LayoutPart>) {
        guard data.count<64*1024*1024 else {throw Problem.corrupt}
        let decoder=JSONDecoder()
        var archive:Archive
        var removed=Set<UUID>()
        var removedFavorite=false
        var parts=Set<LayoutPart>()
        var seen=Set<UUID>()
        func valid(_ row:Record) -> Bool {
            OrbitLocation(row).valid && row.timer.validForStorage &&
                (row.panel.map{$0.kind==row.kind} ?? true) && seen.insert(row.id).inserted
        }
        // Intact layouts, including layouts with only a retired desk mode,
        // need just one decode. Unknown identifiers enter the recovery path.
        if let intact=try? decoder.decode(Archive.self,from:data),
           intact.items.count < 20000, intact.items.allSatisfy(valid) {
            archive=intact
            for row in intact.items where isLivingDesk(row) {removed.insert(row.id)}
            if !removed.isEmpty {archive.items.removeAll {removed.contains($0.id)}}
        } else {
            guard let tree=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
                  let version=tree["version"] as? Int else {throw Problem.corrupt}
            if version>2 {throw Problem.newer}
            guard version>=1,let list=tree["items"] as? [Any],list.count<20000,
                  let recovery=try? decoder.decode(Recovery.self,from:data),
                  recovery.version==version,recovery.items.count==list.count else {throw Problem.corrupt}
            archive=Archive(version:version,items:[],preferences:recovery.preferences?.value,
                            focus:recovery.focus?.archive,counterDay:recovery.counterDay?.compactMap(\.value),build:recovery.build?.value)
            if recovery.focus?.complete==false || recovery.counterDay?.count != archive.counterDay?.count {parts.insert(.study)}
            if recovery.preferences != nil,archive.preferences==nil {
                archive.preferences=LayoutTree.preferences(tree["preferences"])
                parts.insert(archive.preferences==nil ? .setting:.style)
            }
            var rejected=recovery.quarantine ?? []
            seen.removeAll(keepingCapacity:true)
            for (item,raw) in zip(recovery.items,list) {
                if let row=item.value,valid(row) {
                    if isLivingDesk(row) {removed.insert(row.id)}
                    else {archive.items.append(row)}
                } else if item.value == nil,let id=retiredID(raw,decoder:decoder),seen.insert(id).inserted {
                    removed.insert(id)
                } else if item.value == nil,let row=LayoutTree.row(raw),!isLivingDesk(row),valid(row) {
                    archive.items.append(row)
                    parts.insert(.style)
                } else {
                    rejected.append(try JSONSerialization.data(withJSONObject:raw,options:[.fragmentsAllowed,.sortedKeys]))
                }
            }
            if let current=try? decoder.decode(BoardOnly.self,from:data) {
                archive.board=current.board
            } else {
                guard var fields=tree["board"] as? [String:Any] else {throw Problem.corrupt}
                if let ids=fields["favorites"] as? [Any],ids.contains(where:{$0 as? Int == 24}) {
                    fields["favorites"]=ids.filter{$0 as? Int != 24}
                    removedFavorite=true
                }
                let rows=Dictionary(archive.items.map {($0.id,$0)},uniquingKeysWith:{first,_ in first})
                guard let cleaned=LayoutTree.board(fields,rows:rows,&parts) else {throw Problem.corrupt}
                archive.board=cleaned
            }
            archive.quarantine=rejected.isEmpty ? nil : rejected
        }
        if archive.version>2 {throw Problem.newer}
        guard archive.version>=1,archive.version==1 || (archive.board != nil && archive.focus != nil) else {throw Problem.corrupt}
        if let p=archive.preferences, !(0.65...2).contains(p.scale){archive.preferences?.scale=1;parts.insert(.setting)}
        parts.formUnion(archive.focus?.repair() ?? [])
        if archive.focus?.validForStorage==false {throw Problem.invalid}
        let calendar=archive.focus?.calendar ?? .current
        if let spans=archive.counterDay,!PresenceDay.valid(spans,calendar:calendar) {
            archive.counterDay=PresenceDay.repaired(spans,calendar:calendar)
            parts.insert(.study)
        }
        if archive.board == nil {archive.board=OrbitBoard(archive.items)}
        archive.board?.normalize(archive.items)
        // Normalization already repairs every profile, undo, stacks and pins.
        // Discard only intentional removals from the orphan recovery list.
        if !removed.isEmpty {archive.board?.orphans.removeAll {removed.contains($0.id)}}
        if archive.focus == nil {archive.focus=FocusArchive()}
        return (archive,removedFavorite || !removed.isEmpty,parts)
    }

    private func contents() throws -> Data? {
        do {
            let values=try url.resourceValues(forKeys:[.isSymbolicLinkKey,.fileSizeKey,.isRegularFileKey])
            guard values.isSymbolicLink != true, values.isRegularFile==true, (values.fileSize ?? 0)<64*1024*1024 else {throw Problem.unreadable}
            return try Data(contentsOf:url)
        } catch let e as CocoaError where e.code == .fileReadNoSuchFile || e.code == .fileNoSuchFile {return nil}
        catch {throw Problem.unreadable}
    }
    // The admission window is shown before restoration. Decode only the
    // display preference without taking ownership of a writer generation.
    func initialLanguage()->OrbitLanguageChoice {
        struct Header:Decodable {
            struct Board:Decodable {let english:Bool?;let systemLanguage:Bool?}
            let board:Board?
        }
        return queue.sync {
            let present:Data?
            do {present=try contents()} catch {present=Data()}
            guard let present else{return .system}
            // A damaged file cannot tell, and its message has to be understood.
            // The last good copy still knows, else the Mac decides.
            func header(_ bytes:Data?)->Header? {bytes.flatMap{try? JSONDecoder().decode(Header.self,from:$0)}}
            guard let header=header(present) ?? header(try? Data(contentsOf:backup)) else{return .system}
            if header.board?.systemLanguage==true {return .system}
            return header.board?.english==true ? .english:.turkish
        }
    }
    func load() throws -> Archive? {
        try queue.sync {
            damaged=true
            let bytes=try contents()
            let loadedFile=try bytes.map(Self.readArchive)
            let record=loadedFile?.archive
            preserveLegacy=record?.version==1
            preserveRetired=loadedFile?.retired ?? false
            leftOut=loadedFile?.parts ?? []
            savedByNewerBuild=build.map {own in (record?.build).map {$0>own} ?? false} ?? false
            previous=bytes; loaded=true; conflicted=false; damaged=record?.quarantine != nil
            return record
        }
    }
    func read() throws -> [Record] {
        let a=try load()
        if a?.quarantine != nil {throw Problem.invalid}
        return a?.items ?? []
    }
    struct Backup {
        let archive:Archive
        let bytes:Data
        let date:Date?
    }
    func inspectBackup() throws -> Archive {try findBackup().archive}
    func findBackup() throws -> Backup {
        try queue.sync {
            for candidate in [backup]+Self.copies(of:beforeRetirement).reversed()+Self.copies(of:legacy).reversed() {
                if let data=try? Data(contentsOf:candidate),let a=try? Self.readArchive(data).archive,a.quarantine==nil {
                    let values=try? candidate.resourceValues(forKeys:[.contentModificationDateKey])
                    return Backup(archive:a,bytes:data,date:values?.contentModificationDate)
                }
            }
            throw Problem.unreadable
        }
    }
    /// The person chose the backup they have looked at. The present file is
    /// kept as a copy first, and `load` has to follow.
    func adopt(_ backup:Backup) throws {
        try queue.sync {
            try exclusively {
                if let present=try contents(),present != backup.bytes {try preserve(present,as:unread)}
                try inject?(.staging)
                try backup.bytes.write(to:staged,options:.atomic)
                defer { if FileManager.default.fileExists(atPath:staged.path) {try? FileManager.default.removeItem(at:staged)} }
                guard try Data(contentsOf:staged)==backup.bytes else {throw Problem.temporary}
                try inject?(.takeover)
                try takeOver()
            }
        }
    }
    private func takeOver() throws {
        guard Darwin.rename(staged.path,url.path) != 0 else {return}
        switch errno {
        case ENOSPC, EDQUOT:throw Problem.full
        case EACCES, EPERM, EROFS:throw Problem.readOnly
        default:throw Problem.temporary
        }
    }
    func save(_ records:[Record],preferences:Preferences?=nil)throws {
        try commit(Archive(items:records,preferences:preferences,board:OrbitBoard(records),focus:FocusArchive()))
    }
    func commit(_ archive:Archive)throws {try queue.sync {try write(archive)}}
    func enqueue(_ archive:Archive,completion:@escaping (Problem?)->Void) {
        queue.async {
            let issue:Problem?
            do {try self.write(archive);issue=nil}
            catch {issue=error as? Problem ?? .readOnly}
            DispatchQueue.main.async {completion(issue)}
        }
    }
    /// The person kept the desk on screen. The changed file stays as a copy.
    func overrule(_ archive:Archive)throws {try queue.sync {try write(archive,overruling:true)}}
    /// The person takes the changed file. The desk on screen stays as a copy.
    /// Nothing is copied while the file cannot be opened.
    func keepBeside(_ archive:Archive)throws {
        try queue.sync {
            try exclusively {
                guard let changed=try contents() else {throw Problem.unreadable}
                _=try Self.readArchive(changed)
                let bytes=try encoded(archive)
                _=try Self.decode(bytes)
                try preserve(bytes,as:contested)
            }
        }
    }

    private func encoded(_ snapshot:Archive)throws -> Data {
        var a=snapshot
        a.version=2
        a.build=build
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        return try encoder.encode(a)
    }
    private static func numbered(_ first:URL,_ number:Int)->URL {
        number==1 ? first:URL(fileURLWithPath:first.path+"-\(number)")
    }
    private static func isFree(_ place:URL)throws -> Bool {
        var info=stat()
        if lstat(place.path,&info)==0 {return false}
        guard errno==ENOENT else {throw Problem.temporary}
        return true
    }
    /// Oldest first.
    private static func copies(of first:URL)->[URL] {
        var found=[URL]()
        while (try? isFree(numbered(first,found.count+1)))==false {found.append(numbered(first,found.count+1))}
        return found
    }
    /// A copy that is already there may be the only one of another desk, so
    /// different bytes go under the next free name.
    private func preserve(_ original:Data,as first:URL)throws {
        var number=1
        while try !Self.isFree(Self.numbered(first,number)) {
            if (try? Data(contentsOf:Self.numbered(first,number)))==original {return}
            number+=1
        }
        let place=Self.numbered(first,number)
        try original.write(to:place,options:.atomic)
        guard try Data(contentsOf:place)==original else {throw Problem.temporary}
    }

    private func write(_ snapshot:Archive,overruling:Bool=false)throws {
        guard !conflicted || overruling else {throw Problem.conflict}
        guard !damaged, !snapshot.items.contains(where:Self.isLivingDesk) else {throw Problem.invalid}
        try exclusively {
            let current=try contents()
            guard overruling || (loaded && current==previous) || (!loaded && current==nil) else {throw Problem.conflict}
            let a=snapshot,bytes=try encoded(snapshot)
            guard bytes != current else {previous=current;loaded=true;conflicted=false;return}
            if let original=current {
                if original != previous {try preserve(original,as:contested)}
                else {
                    if preserveLegacy {try preserve(original,as:legacy)}
                    if preserveRetired {try preserve(original,as:beforeRetirement)}
                    if !leftOut.isEmpty {try preserve(original,as:unread)}
                    else if savedByNewerBuild {try preserve(original,as:newer)}
                }
            }
            try inject?(.staging)
            try bytes.write(to:staged,options:.atomic)
            defer { if FileManager.default.fileExists(atPath:staged.path) {try? FileManager.default.removeItem(at:staged)} }
            let checked=try Self.decode(Data(contentsOf:staged))
            guard checked.items==a.items, checked.board==a.board,
                  checked.focus==a.focus, checked.counterDay==a.counterDay, checked.preferences==a.preferences,
                  checked.quarantine==nil else{throw Problem.invalid}
            try inject?(.takeover)
            guard try contents()==current else {throw Problem.conflict}
            // Do not replace a last-good backup with an invalid draft, or
            // touch it when an external edit arrived during staging. A file that
            // was not read in full is no good copy, so the older one stays.
            if let previous,leftOut.isEmpty {
                try previous.write(to:backup,options:.atomic)
                guard try contents()==current else {throw Problem.conflict}
            }
            try takeOver()
            previous=bytes;loaded=true;conflicted=false
            preserveLegacy=false;preserveRetired=false;leftOut=[];savedByNewerBuild=false
        }
    }

    /// One writer at a time, also across two running copies of Orbit.
    private func exclusively(_ work:()throws->Void)throws {
        let directory=url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let lock=Darwin.open(url.appendingPathExtension("lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
            guard lock>=0 else {throw Problem.readOnly}
            defer {Darwin.close(lock)}
            guard flock(lock,LOCK_EX|LOCK_NB)==0 else {throw Problem.conflict}
            defer {flock(lock,LOCK_UN)}
            try work()
        } catch let issue as Problem {
            if issue == .conflict {conflicted=true}
            throw issue
        }
        catch let error as CocoaError where error.code == .fileWriteOutOfSpace {throw Problem.full}
        catch let error as CocoaError where error.code == .fileWriteNoPermission || error.code == .fileWriteVolumeReadOnly {throw Problem.readOnly}
        catch {throw Problem.temporary}
    }
}

extension LayoutFile.Problem {
    // Access can come back while Orbit runs, like free space on the disk. A
    // failed read says nothing about the file, and a retry compares its bytes.
    var canRetry:Bool { [.full,.temporary,.readOnly,.unreadable].contains(self) }
    var saveMessage:String {
        self == .conflict
            ? orbitText("Düzen başka bir yerde değişti. Seçim yapmak için kataloğu aç.","The layout changed elsewhere. Open the catalog to choose.")
            : orbitText("Değişiklikler kaydedilemedi","Changes not saved")
    }
}
