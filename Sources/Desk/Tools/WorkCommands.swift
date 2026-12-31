import SwiftUI

/// Runs a known executable directly. No shell, user startup files or interpolation.
private struct WorkOutput: Sendable {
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
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(path.isEmpty ? orbitText("Yerel Git durumu","Local Git status"):URL(fileURLWithPath:path).lastPathComponent)
                    .workType(18,WorkInk.white,.bold).truncationMode(.middle)
                Spacer(minLength:2)
                if !path.isEmpty {
                    WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true){revision=UUID()}.disabled(busy)
                }
                WorkButton(path.isEmpty ? orbitText("Klasör seç","Choose folder"):orbitText("Yeniden seç","Choose again"),
                           symbol:"folder",iconOnly:!path.isEmpty && !failed) {
                    guard let dir=workChoose([],folders:true).first else{return}
                    tile.options["source"]=dir.path
                    revision=UUID()
                    status=nil
                    commits=[]
                    failed=false
                }
            }
            if let status {WorkGitSummary(status:status,commits:commits)}
            else {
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

struct WorkGitSummary:View {
    let status:WorkStatus
    let commits:[String]
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Image(systemName:"arrow.triangle.branch").foregroundStyle(WorkInk.mint)
                Text(status.branch).workType(22,WorkInk.white,.bold).truncationMode(.middle)
                Spacer(minLength:3)
                if status.partial {Text(orbitText("Kısmi sonuç","Partial result")).workType(13,WorkInk.ember)}
            }
            if !status.upstream.isEmpty {
                HStack {
                    Text(orbitText("Yerel referans","Local reference")+" · "+status.upstream)
                        .workType(13,WorkInk.gray).truncationMode(.middle)
                    Spacer()
                    if status.hasDelta {Text("↑\(status.ahead)  ↓\(status.behind)").workType(14)}
                }
            }
            HStack(spacing:7) {
                stat(orbitText("Çakışma","Conflict"),status.conflicts,WorkInk.pink)
                stat("Staged",status.staged,WorkInk.mint)
                stat("Unstaged",status.unstaged,WorkInk.gold)
                stat("Untracked",status.untracked,WorkInk.ice)
            }
            if status.initial {
                Text(orbitText("Commit yok","No commits")).workType(15,WorkInk.gray)
            } else if !commits.isEmpty {
                Text(orbitText("Son commit’ler","Recent commits")).workType(13,WorkInk.gray)
                ForEach(Array(commits.enumerated()),id:\.offset){_,line in
                    Text(line).font(.system(size:13,design:.monospaced)).lineLimit(1)
                        .foregroundStyle(WorkInk.white).help(line)
                }
            }
            Spacer(minLength:1)
        }
    }
    private func stat(_ label:String,_ value:Int,_ color:Color)->some View {
        VStack(spacing:5) {
            Text(status.partial ? "—":String(value)).workType(24,color,.semibold)
                .monospacedDigit().workReading(status.partial ? nil:value)
            Text(label).workType(12,WorkInk.white)
        }
        .padding(.vertical,8).frame(maxWidth:.infinity)
        .background(color.opacity(0.12),in:RoundedRectangle(cornerRadius:12))
    }
}

struct WorkTrash:View {
    @State private var count:Int?
    @State private var failed=false
    @State private var request:UUID?
    init(example:Bool=false) {_count=State(initialValue:example ? 12:nil)}
    static func number(ok:Bool,text:String)->Int? {
        guard ok,let value=Int(text.trimmingCharacters(in:.whitespacesAndNewlines)),value>=0 else{return nil}
        return value
    }
    var body:some View {
        HStack(spacing:16) {
            Image(systemName:(count ?? 0)>0 ? "trash.fill":"trash")
                .font(.system(size:43,weight:.light)).foregroundStyle(WorkInk.ice)
                .workReading(count,numeric:false)
                .frame(width:78,height:90).background(WorkInk.plate,in:RoundedRectangle(cornerRadius:23))
            VStack(alignment:.leading,spacing:8) {
                Text(orbitText("Çöp Sepeti","Trash")).workType(16,WorkInk.gray)
                if let count {
                    Text(String(count)+orbitText(" öğe",count==1 ? " item":" items")).workType(31,WorkInk.white,.bold).monospacedDigit()
                } else if request != nil {
                    ProgressView().controlSize(.small)
                } else {
                    Text(failed ? orbitText("Finder’a erişilemiyor.","Finder is unavailable."):
                         orbitText("Saymak için Finder izni gerekir.","Counting requires Finder access."))
                        .font(.system(size:13,weight:.medium)).foregroundStyle(failed ? WorkInk.ember:WorkInk.white)
                        .fixedSize(horizontal:false,vertical:true)
                }
                HStack(spacing:6) {
                    WorkButton(orbitText("Say","Count"),WorkInk.ice){request=UUID()}
                        .disabled(request != nil)
                    WorkButton(orbitText("Finder’da aç","Open in Finder"),symbol:"arrow.up.right"){
                        let url=URL(fileURLWithPath:NSHomeDirectory()).appendingPathComponent(".Trash")
                        if !NSWorkspace.shared.open(url) {failed=true;count=nil}
                    }
                }
            }
        }
        .task(id:request) {
            guard let token=request else{return}
            count=nil
            failed=false
            let response=await WorkOutput.run("/usr/bin/osascript",["-e","tell application \"Finder\" to count items of trash"],seconds:45)
            guard !Task.isCancelled,token==request else{return}
            count=Self.number(ok:response.ok && !response.truncated,text:response.text)
            failed=count==nil
            request=nil
        }
        .onDisappear{request=nil}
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
