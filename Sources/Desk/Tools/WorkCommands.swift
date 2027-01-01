import SwiftUI

/// Runs a known executable directly. No shell, user startup files or interpolation.
struct WorkOutput: Sendable {
    let ok: Bool
    let text: String
    let truncated: Bool
    static func run(_ tool: String, _ args:[String], seconds: TimeInterval = 12) async -> Self {
        await Task.detached(priority:.utility) {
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
            DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+seconds) {
                if process.isRunning { process.terminate() }
            }
            let limit = 262_144
            var data = Data()
            var truncated = false
            while true {
                let chunk = pipe.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                let free = limit - data.count
                if free < chunk.count { truncated = true }
                if free > 0 { data.append(chunk.prefix(free)) }
            }
            process.waitUntilExit()
            let result = String(decoding:data,as:UTF8.self).trimmingCharacters(in:.newlines)
            return Self(ok:process.terminationStatus == 0,text:result,truncated:truncated)
        }.value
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
    @ObservedObject var tile:Tile
    @State private var status:WorkStatus?
    @State private var commits:[String]
    @State private var failed=false
    @State private var busy=false
    @State private var visible=false
    @State private var revision=UUID()
    init(tile:Tile) {
        self.tile=tile
        _status=State(initialValue:tile.showsExample ? CardSamples.git:nil)
        _commits=State(initialValue:tile.showsExample ? CardSamples.commits:[])
    }
    private struct Selection:Equatable {let path:String;let visible:Bool;let version:UUID}
    private var path:String {tile.options["source"] ?? ""}
    private var key:Selection {Selection(path:path,visible:visible && !tile.isPreview,version:revision)}
    private var name:String {path.isEmpty ? orbitText("Yerel Git durumu","Local Git status"):URL(fileURLWithPath:path).lastPathComponent}
    private func choose() {
        guard let dir=workChoose([],folders:true).first else{return}
        tile.options["source"]=dir.path
        revision=UUID()
        status=nil
        commits=[]
        failed=false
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
                    Text(name).workType(18,WorkInk.white,.bold).truncationMode(.middle)
                    Spacer(minLength:2)
                    if !path.isEmpty {
                        WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true) {revision=UUID()}.disabled(busy)
                    }
                    WorkButton(path.isEmpty ? orbitText("Klasör seç","Choose folder"):orbitText("Yeniden seç","Choose again"),
                               symbol:"folder",iconOnly:!path.isEmpty && !failed,action:choose)
                }
                Spacer()
                if busy {ProgressView().controlSize(.small)}
                else if failed {Text(orbitText("Depo okunamadı.","Couldn’t read repository.")).workType(17,WorkInk.ember)}
                else {
                    WorkInputDrawing(kind:.git).frame(maxWidth:.infinity,alignment:.center)
                    Text(orbitText("Güvendiğin yerel bir Git klasörü seç.","Choose a trusted local Git folder."))
                        .workType(16,WorkInk.white).frame(maxWidth:.infinity,alignment:.center)
                }
                Spacer()
            }
        }
        .background{if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .task(id:key) {
            let target=key
            busy=false
            guard target.visible,!target.path.isEmpty else{return}
            while !Task.isCancelled {
                busy=true
                let args=["--no-pager","--no-optional-locks","-c","core.fsmonitor=false","-c","core.untrackedCache=false",
                          "-c","core.hooksPath=/dev/null","-c","protocol.allow=never","-C",target.path]
                let snapshot=await WorkOutput.run("/usr/bin/git",args+["status","--ignore-submodules=all","--porcelain=v2","--branch"])
                guard !Task.isCancelled,target==key else{return}
                let parsed=WorkStatus(snapshot.text,truncated:snapshot.truncated)
                guard snapshot.ok,!parsed.branch.isEmpty else {
                    failed=true
                    busy=false
                    status=nil
                    commits=[]
                    return
                }
                var lines=[String]()
                if !parsed.initial {
                    let result=await WorkOutput.run("/usr/bin/git",args+["log","--no-show-signature","-4","--format=%h %s"])
                    guard !Task.isCancelled,target==key else{return}
                    if result.ok {lines=result.text.split(whereSeparator:\.isNewline).prefix(4).map(String.init)}
                }
                status=parsed
                commits=lines
                failed=false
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
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                Image(systemName:"arrow.triangle.branch").font(.system(size:17,weight:.semibold)).foregroundStyle(WorkInk.mint).accessibilityHidden(true)
                Text(status.branch).workType(24,WorkInk.white,.bold,minimum:0.8).truncationMode(.middle).help(status.branch)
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
            Group {
                if status.clean {
                    HStack(spacing:10) {
                        Image(systemName:"checkmark.circle.fill").font(.system(size:22)).foregroundStyle(WorkInk.mint)
                        Text(orbitText("Temiz, bekleyen değişiklik yok","Clean, nothing to commit")).workType(15,WorkInk.white,.semibold)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                } else {
                    HStack(spacing:0) {
                        stat("Staged",status.staged,WorkInk.mint)
                        stat("Unstaged",status.unstaged,WorkInk.gold)
                        stat("Untracked",status.untracked,WorkInk.ice)
                    }
                }
            }.frame(height:52).padding(.top,status.trouble == nil ? 12:6)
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
            Spacer(minLength:0)
        }
    }
    private func stat(_ label:String,_ value:Int,_ color:Color)->some View {
        VStack(alignment:.leading,spacing:1) {
            Text(status.partial ? "—":String(value)).clockType(30,value>0 && !status.partial ? color:WorkInk.gray,.semibold,minimum:0.6)
                .workReading(status.partial ? nil:value).frame(height:34)
            Text(label).workType(12,WorkInk.gray)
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
