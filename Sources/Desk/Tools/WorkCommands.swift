import SwiftUI

/// Runs a known executable directly. No shell, user startup files or interpolation.
struct WorkOutput: Sendable {
    let ok: Bool
    let text: String
    let truncated: Bool
    /// It gave no answer within its time and was ended.
    var late = false

    static func run(_ tool: String, _ args:[String], seconds: TimeInterval = 12) async -> Self {
        await Task.detached(priority:.utility) { read(tool,args,seconds:seconds) }.value
    }
    /// Comes back only when the process is gone, which can take longer than its time: one that waits for a
    /// dead share inside the kernel hears nothing. With a `grace` it cannot ignore the end otherwise.
    static func read(_ tool: String, _ args:[String], seconds: TimeInterval = 12, grace: TimeInterval? = nil) -> Self {
        let process = Process()
        process.executableURL = URL(fileURLWithPath:tool)
        process.arguments = args
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.environment = ["PATH":"/usr/bin:/bin:/usr/sbin:/sbin","LC_ALL":"C","GIT_TERMINAL_PROMPT":"0",
                               "GIT_OPTIONAL_LOCKS":"0","GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_GLOBAL":"/dev/null",
                               "GIT_CONFIG_NOSYSTEM":"1"]
        do { try process.run() } catch {
            return Self(ok:false,text:error.localizedDescription,truncated:false)
        }
        let ended = Flag(), clock = DispatchQueue.global(qos:.utility)
        clock.asyncAfter(deadline:.now()+seconds) {
            guard process.isRunning else { return }
            ended.raise()
            process.terminate()
            guard let grace else { return }
            clock.asyncAfter(deadline:.now()+grace) {
                if process.isRunning { kill(process.processIdentifier,SIGKILL) }
            }
        }
        let limit = 262_144
        var data = Data()
        var truncated = false
        // A child of the tool can outlive it and keep the pipe open. So the reading ends with the tool.
        var ready = pollfd(fd:pipe.fileHandleForReading.fileDescriptor,events:Int16(POLLIN),revents:0)
        while true {
            let running = process.isRunning, found = poll(&ready,1,1000)
            guard found > 0 else {
                if found == 0 ? running : errno == EINTR { continue }
                break
            }
            let chunk = pipe.fileHandleForReading.availableData
            if chunk.isEmpty { break }
            let free = limit - data.count
            if free < chunk.count { truncated = true }
            if free > 0 { data.append(chunk.prefix(free)) }
        }
        process.waitUntilExit()
        let result = String(decoding:data,as:UTF8.self).trimmingCharacters(in:.newlines), ok = process.terminationStatus == 0
        return Self(ok:ok,text:result,truncated:truncated,late:!ok && ended.raised)
    }
    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var up = false
        var raised: Bool { lock.withLock { up } }
        func raise() { lock.withLock { up = true } }
    }
}

/// The two questions of the Git card. Nothing in them writes.
enum WorkGitCommand: String {
    case status, log
    /// A healthy repository answers far sooner. After its time a command is ended, and a moment later it has no choice.
    static let seconds: TimeInterval = 12, grace: TimeInterval = 3

    private var arguments: [String] {
        switch self {
        case .status: return ["status","--ignore-submodules=all","--porcelain=v2","--branch"]
        case .log: return ["log","--no-show-signature","-4","--format=%h %s"]
        }
    }
    private static func arguments(_ look: String) -> [String] {
        let parts = look.split(separator:" ",maxSplits:1).map(String.init)
        return ["--no-pager","--no-optional-locks","-c","core.fsmonitor=false","-c","core.untrackedCache=false",
                "-c","core.hooksPath=/dev/null","-c","protocol.allow=never","-C",folder(look)] + (Self(rawValue:parts[0])?.arguments ?? [])
    }
    /// One word for the question, then the folder.
    func look(in folder: String) -> String { rawValue + " " + folder }
    static func folder(_ look: String) -> String { String(look.drop { $0 != " " }.dropFirst()) }

    /// What macOS calls git only leads to the one of the Xcode tools. Without them every call opens a window that offers
    /// to install them. This question opens none.
    static func installed(_ finder: String = "/usr/bin/xcode-select") -> Bool {
        let place = WorkOutput.read(finder,["-p"],seconds:5,grace:1)
        return place.ok && FileManager.default.isExecutableFile(atPath:place.text+"/usr/bin/git")
    }

    /// One process for each repository at a time, for all Git cards together. Whoever comes while it runs takes its
    /// answer, and as long as one cannot be ended there is no second one.
    @MainActor static func reader(_ tool: String = "/usr/bin/git", seconds: TimeInterval = seconds, grace: TimeInterval = grace,
                                  installed: @escaping @Sendable () -> Bool = { true }) -> DiskReader<WorkOutput> {
        // Another second for the one that is ended last. What is there after that hangs in the kernel.
        DiskReader(patience:seconds+grace+1,gate:folder) { look in
            guard installed() else { return WorkOutput(ok:false,text:WorkGitTrouble.noTools,truncated:false) }
            return WorkOutput.read(tool,arguments(look),seconds:seconds,grace:grace)
        }
    }
}

/// Why the Git card has nothing to show.
enum WorkGitTrouble: Equatable {
    case unreadable, unreachable, missing

    /// How macOS itself begins when its developer tools are not there.
    static let noTools = "xcode-select: "

    /// A share that does not answer is out of reach, and so is a folder that git cannot enter. A huge repository
    /// on this Mac that takes too long is there.
    init(_ output: WorkOutput, folder: String) {
        if output.text.hasPrefix(Self.noTools) || output.text.hasPrefix("xcrun: ") {
            self = .missing
            return
        }
        self = output.late && Self.isShare(folder) || output.text.hasPrefix("fatal: cannot change to ") ? .unreachable : .unreadable
    }
    /// The process is still there although it was ended.
    init(stuck folder: String) { self = Self.isShare(folder) ? .unreachable : .unreadable }
    private static func isShare(_ folder: String) -> Bool { folder.hasPrefix("/Volumes/") }

    var message: String {
        switch self {
        case .unreadable: return orbitText("Depo okunamadı.","Couldn’t read repository.")
        case .unreachable: return orbitText("Klasöre ulaşılamıyor.","The folder can’t be reached.")
        case .missing: return orbitText("Xcode komut satırı araçları gerekli.","Needs the Xcode command line tools.")
        }
    }
}

struct WorkStatus {
    var branch = ""
    var upstream = ""
    var staged = 0
    var unstaged = 0
    var untracked = 0
    var conflicts = 0
    var ahead = 0
    var behind = 0
    var oid = ""

    let partial:Bool
    var initial=false
    var hasDelta=false
    init(_ text:String,truncated:Bool=false) {
        partial=truncated
        for line in text.split(separator:"\n") {
            if line.starts(with:"# branch.head ") { branch = String(line.dropFirst(14)) }
            else if line.starts(with:"# branch.upstream ") { upstream = String(line.dropFirst(18)) }
            else if line.starts(with:"# branch.oid ") {
                let value=String(line.dropFirst(13))
                initial=value=="(initial)"
                oid=initial ? "":String(value.prefix(8))
            }
            else if line.starts(with:"# branch.ab ") {
                let pair = line.dropFirst(12).split(separator:" ")
                if pair.count==2,let a=Int(pair[0].dropFirst()),let b=Int(pair[1].dropFirst()) {
                    ahead=a
                    behind=b
                    hasDelta=true
                }
            } else if line.hasPrefix("? ") { untracked += 1 }
            else if line.hasPrefix("u ") { conflicts += 1 }
            else if line.hasPrefix("1 ") || line.hasPrefix("2 ") {
                let status = line.dropFirst(2).prefix(2)
                if status.count == 2 {
                    if status.first != "." { staged += 1 }
                    if status.last != "." { unstaged += 1 }
                }
            }
        }
        if branch == "(detached)" { branch = "HEAD \(oid)" }
    }

    /// Nothing waits. A cut off list cannot say that.
    var clean:Bool {!partial && staged+unstaged+untracked+conflicts==0}
    /// How far the branch is from its remote one, as of the last fetch. Zeros are left out.
    var distance:String? {
        guard hasDelta else{return nil}
        let steps=[ahead>0 ? orbitText("\(ahead) önde","\(ahead) ahead"):nil,behind>0 ? orbitText("\(behind) geride","\(behind) behind"):nil].compactMap(\.self)
        return steps.isEmpty ? orbitText("aynı","in sync"):steps.joined(separator:", ")
    }
    /// Files that need a decision before anything else. A cut off list knows that there are some, not how many.
    var trouble:String? {
        guard conflicts>0 else{return nil}
        if partial {return orbitText("Çakışma var","There are conflicts")}
        return orbitText("\(conflicts) dosyada çakışma",conflicts==1 ? "Conflict in 1 file":"Conflicts in \(conflicts) files")
    }
}

/// One line of the log: the words first, the short name of the commit behind them.
struct WorkCommit:Equatable {
    let mark:String
    let subject:String
    init(_ line:String) {
        let parts=line.split(separator:" ",maxSplits:1)
        mark=parts.first.map(String.init) ?? ""
        subject=parts.count>1 ? String(parts[1]):""
    }
}

struct WorkGit:View {
    private static let reader=WorkGitCommand.reader(installed:{WorkGitCommand.installed()})
    @ObservedObject var tile:Tile
    @State private var status:WorkStatus?
    @State private var commits:[String]
    @State private var trouble:WorkGitTrouble?
    @State private var busy=false
    @State private var visible=false
    @State private var revision=UUID()
    init(tile:Tile,trouble:WorkGitTrouble?=nil) {
        self.tile=tile
        _trouble=State(initialValue:trouble)
        _status=State(initialValue:tile.showsExample ? CardSamples.git:nil)
        _commits=State(initialValue:tile.showsExample ? CardSamples.commits:[])
    }
    private struct Selection:Equatable {let path:String;let visible:Bool;let version:UUID}
    private var path:String {tile.options["source"] ?? ""}
    private var key:Selection {Selection(path:path,visible:visible && !tile.isPreview,version:revision)}
    private var name:String {path.isEmpty ? orbitText("Yerel Git durumu","Local Git status"):(path as NSString).lastPathComponent}
    private func choose() {
        guard let dir=workChoose([],folders:true).first else{return}
        tile.options["source"]=dir.path
        revision=UUID()
        status=nil
        commits=[]
        trouble=nil
    }
    private func lose(_ reason:WorkGitTrouble) {
        trouble=reason
        busy=false
        status=nil
        commits=[]
    }
    /// Nil when the card shows something else by now. A command whose process was held and then had nothing is asked
    /// again at once, because the disk has only just let go of it.
    private func ask(_ command:WorkGitCommand,_ target:Selection)async->WorkOutput? {
        let output=await Self.reader.readWhenBack(command.look(in:target.path),late:{
            if target==key {lose(.init(stuck:target.path))}
        },empty:{!$0.ok})
        return Task.isCancelled || target != key ? nil:output
    }
    var body:some View {
        VStack(alignment:.leading,spacing:status == nil ? 12:0) {
            if let status {
                // The card reads by itself every minute, and the folder is chosen once.
                WorkHeader(name,role:.label,middle:true) {
                    if status.partial {Text(orbitText("Kısmi sonuç","Partial result")).workType(12,WorkInk.gold,.semibold)}
                    WorkMenu(orbitText("Seçenekler","Options"),[
                        WorkCommand(orbitText("Yenile","Refresh"),"arrow.clockwise",enabled:!busy) {revision=UUID()},
                        WorkCommand(orbitText("Başka klasör seç…","Choose another folder…"),"folder",action:choose)])
                }
                WorkGitSummary(status:status,commits:commits)
            } else {
                HStack {
                    Text(name).cardText(.title,WorkInk.white).truncationMode(.middle)
                    Spacer(minLength:2)
                    if !path.isEmpty {
                        WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true) {
                            guard !busy else {return}
                            trouble=nil
                            revision=UUID()
                        }.keyboardRest(busy)
                    }
                    WorkButton(path.isEmpty ? orbitText("Klasör seç","Choose folder"):orbitText("Yeniden seç","Choose again"),
                               symbol:"folder",iconOnly:!path.isEmpty && trouble==nil,action:choose)
                }
                Spacer()
                // A look that only finds out whether it is back does not take the message away.
                if let trouble {Text(trouble.message).cardText(.title,WorkInk.ember)}
                else if busy {ProgressView().controlSize(.small)}
                else {
                    WorkInputDrawing(kind:.git).frame(maxWidth:.infinity,alignment:.center)
                    Text(orbitText("Güvendiğin yerel bir Git klasörü seç","Choose a trusted local Git folder"))
                        .cardText(.label,WorkInk.white).frame(maxWidth:.infinity,alignment:.center)
                }
                Spacer()
            }
        }
        .background{if !tile.isPreview {MeterVisibility(visible:$visible)}}
        // A share that macOS has connected again.
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didMountNotification)){note in
            let volume=(note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path
            if trouble != nil,visible,!path.isEmpty,FileReach.disk(path)==volume {revision=UUID()}
        }
        .task(id:key) {
            let target=key
            busy=false
            guard target.visible,!target.path.isEmpty else{return}
            while !Task.isCancelled {
                busy=true
                guard let snapshot=await ask(.status,target) else{return}
                let parsed=WorkStatus(snapshot.text,truncated:snapshot.truncated)
                guard snapshot.ok,!parsed.branch.isEmpty else {
                    lose(.init(snapshot,folder:target.path))
                    guard trouble == .unreachable else{return}
                    // It can be there again in a minute.
                    do {try await Task.sleep(for:.seconds(60))} catch{return}
                    continue
                }
                var lines=[String]()
                if !parsed.initial {
                    guard let result=await ask(.log,target) else{return}
                    if result.ok {lines=result.text.split(whereSeparator:\.isNewline).prefix(4).map(String.init)}
                }
                status=parsed
                commits=lines
                trouble=nil
                busy=false
                do {try await Task.sleep(for:.seconds(60))} catch{return}
            }
        }
    }
}

/// The branch leads, then what waits in it, then what came before. A count that is zero steps
/// back, and a conflict has a row of its own only when there is one.
struct WorkGitSummary:View {
    let status:WorkStatus
    let commits:[String]
    /// The first look at a folder arrives as a wave. Later looks only change what differs.
    var body:some View {
        Arriving(ready:true) {run in
            VStack(alignment:.leading,spacing:0) {
                branch.arrives(run,0,of:3)
                counts(run).arrives(run,1,of:3)
                history.arrives(run,2,of:3)
                Spacer(minLength:0)
            }
        }
    }
    private var branch:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                Image(systemName:"arrow.triangle.branch").font(.system(size:17,weight:.semibold)).foregroundStyle(WorkInk.gray).accessibilityHidden(true)
                Text(status.branch).cardText(.figure,WorkInk.white,minimum:0.7).truncationMode(.middle).help(status.branch)
            }.frame(height:34).padding(.top,4)
            HStack(spacing:12) {
                Text(status.upstream.isEmpty ? orbitText("Uzak dal yok","No upstream branch"):status.upstream)
                    .workType(13,WorkInk.gray,minimum:0.9).truncationMode(.middle)
                Spacer(minLength:0)
                if let distance=status.distance {Text(distance).workType(13,WorkInk.white,.semibold).fixedSize().workReading(distance)}
            }.monospacedDigit().frame(height:18)
                .help(status.upstream+"\n"+orbitText("Son fetch’teki duruma göre. Kart uzak depoya bağlanmaz.","As of the last fetch. The card does not contact the remote."))
            if let trouble=status.trouble {
                HStack(spacing:7) {
                    Image(systemName:"exclamationmark.triangle.fill").font(.system(size:13))
                    Text(trouble)
                }.workType(15,WorkInk.ember,.semibold).frame(height:22).padding(.top,10)
            }
        }
    }
    /// A folder that has become clean says so with a check that draws itself.
    private func counts(_ run:Double)->some View {
        Group {
            if status.clean {
                HStack(spacing:10) {
                    WorkCheck(side:22)
                    Text(orbitText("Temiz, bekleyen değişiklik yok","Clean, nothing to commit")).cardText(.title,WorkInk.white)
                }.frame(maxWidth:.infinity,alignment:.leading)
            } else {
                HStack(spacing:0) {
                    stat("Staged",status.staged,run)
                    stat("Unstaged",status.unstaged,run)
                    stat("Untracked",status.untracked,run)
                }
            }
        }.frame(height:52).padding(.top,status.trouble == nil ? 12:6)
    }
    private var history:some View {
        VStack(alignment:.leading,spacing:0) {
            if status.initial {
                Text(orbitText("Commit yok","No commits")).workType(13,WorkInk.gray).padding(.top,18)
            } else if !commits.isEmpty {
                Text(orbitText("Son commit’ler","Recent commits")).workType(12,WorkInk.gray).frame(height:16).padding(.top,status.trouble == nil ? 18:12)
                ForEach(Array(commits.prefix(status.trouble == nil ? 4:3).enumerated()),id:\.offset) {_,line in
                    let commit=WorkCommit(line)
                    HStack(alignment:.firstTextBaseline,spacing:12) {
                        Text(verbatim:commit.subject).workType(13,WorkInk.white,minimum:0.95)
                        Spacer(minLength:0)
                        Text(verbatim:commit.mark).font(.system(size:11,design:.monospaced)).foregroundStyle(WorkInk.gray).fixedSize()
                    }.frame(height:23).help(line).accessibilityElement(children:.combine)
                }
            }
        }
    }
    /// None of the three is good or bad. One that is zero steps back.
    private func stat(_ label:String,_ value:Int,_ run:Double)->some View {
        VStack(alignment:.leading,spacing:1) {
            Group {
                if status.partial {Text("—").cardText(.figure,WorkInk.gray)}
                else {CardNumber(run:run,value:Double(value),role:.figure,color:value>0 ? WorkInk.white:WorkInk.gray) {String(Int($0.rounded()))}}
            }.frame(height:34)
            Text(label).cardText(.note,WorkInk.gray)
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
}

struct WorkMusic: View {
    enum Player: String, CaseIterable {
        case apple = "Music", spotify = "Spotify"
        var id: String { self == .apple ? "com.apple.Music" : "com.spotify.client" }
    }
    enum Command: String { case info = "", back = "previous track", play = "playpause", next = "next track" }

    @StateObject private var local: Tile
    // The existing zero-argument entry point remains valid in 4.4.0.
    // The integrated WorkTile supplies its own Tile to retain the player.
    init(tile: Tile? = nil) {
        _local = StateObject(wrappedValue:tile ?? Tile(Record(kind:.music)))
    }
    var body: some View {
        PersonalPlayer(tile:local)
    }
}
