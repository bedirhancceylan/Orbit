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

    init(_ text: String) {
        for line in text.split(separator:"\n") {
            if line.starts(with:"# branch.head ") { branch = String(line.dropFirst(14)) }
            else if line.starts(with:"# branch.upstream ") { upstream = String(line.dropFirst(18)) }
            else if line.starts(with:"# branch.oid ") { oid = String(line.dropFirst(13).prefix(8)) }
            else if line.starts(with:"# branch.ab ") {
                let pair = line.dropFirst(12).split(separator:" ")
                if pair.count == 2 {
                    ahead = Int(pair[0].dropFirst()) ?? 0
                    behind = Int(pair[1].dropFirst()) ?? 0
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

struct WorkGit: View {
    @ObservedObject var tile: Tile
    @State private var status: WorkStatus?
    @State private var commits = [String]()
    @State private var message = ""
    @State private var busy = false
    var path: String { tile.options["source"] ?? "" }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                WorkHeading(path.isEmpty ? "Git projesi" : URL(fileURLWithPath:path).lastPathComponent,"point.3.connected.trianglepath.dotted")
                Spacer()
                if !path.isEmpty {
                    Button("Yenile",systemImage:"arrow.clockwise") { Task { await refresh() } }
                        .labelStyle(.iconOnly).disabled(busy)
                }
                Button("Klasör seç") {
                    if let dir = workChoose([],folders:true).first {
                        tile.options["source"] = dir.path
                        status = nil
                        message = ""
                    }
                }.disabled(busy)
            }
            if let status {
                Text(status.branch).font(.system(.title2,design:.monospaced,weight:.semibold))
                    .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.65)
                if !status.upstream.isEmpty {
                    HStack {
                        Text(status.upstream).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text("↑\(status.ahead)  ↓\(status.behind)").monospacedDigit()
                    }.font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    stat("Staged",status.staged)
                    stat("İzlenen*",status.unstaged)
                    stat("Yeni",status.untracked)
                    stat("Çakışma",status.conflicts)
                }
                Text("Son commit’ler").font(.caption).foregroundStyle(.secondary)
                ForEach(commits,id:\.self) { line in
                    Text(line).font(.system(.caption,design:.monospaced)).lineLimit(1).help(line)
                }
                Spacer(minLength:0)
                Text("* Stage edilmemiş değişiklikler").font(.caption2)
            } else if message.isEmpty {
                WorkGuide("folder.badge.gearshape", busy ? "Git durumu okunuyor…" : "Güvendiğin bir yerel Git çalışma klasörü seç. Dakikada bir yenilenir, fetch çalıştırılmaz.")
            }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary).font(.caption) }
        }
        .task(id:path) {
            guard !tile.isPreview, !path.isEmpty else { return }
            while !Task.isCancelled {
                await refresh()
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
            }
        }
    }

    func stat(_ title:String,_ number:Int) -> some View {
        VStack {
            Text("\(number)").font(.title2).monospacedDigit()
            Text(title).font(.caption).lineLimit(1)
        }.frame(maxWidth:.infinity).padding(.vertical,6).workCard()
    }

    func refresh() async {
        guard !busy, !path.isEmpty else { return }
        busy = true
        defer { busy = false }
        let args = ["--no-pager","--no-optional-locks","-c","core.fsmonitor=false","-c","core.untrackedCache=false",
                    "-c","core.hooksPath=/dev/null","-c","protocol.allow=never","-C",path]
        let snapshot = await WorkOutput.run("/usr/bin/git",args + ["status","--ignore-submodules=all","--porcelain=v2","--branch"])
        guard snapshot.ok else { status = nil; message = "Depo okunamadı. Klasörü ve Git kurulumunu kontrol et."; return }
        let parsed = WorkStatus(snapshot.text)
        guard !parsed.branch.isEmpty else { status = nil; message = "Branch bilgisi okunamadı."; return }
        status = parsed
        message = snapshot.truncated ? "Büyük depoda yalnızca ilk 256 KB sayıldı." : ""
        let log = await WorkOutput.run("/usr/bin/git",args + ["log","--no-show-signature","-4","--format=%h %s"])
        commits = log.ok ? log.text.split(whereSeparator:\.isNewline).prefix(4).map(String.init) : []
    }
}

enum WorkLocalCommand: String, CaseIterable {
    case date = "date", uptime = "uptime", system = "sw_vers", arch = "uname -m", disk = "df -h /"
    case vm = "vm_stat", cpu = "sysctl hw.ncpu", power = "pmset -g batt", calendar = "cal"

    var executable: String {
        switch self {
        case .date: return "/bin/date"
        case .uptime: return "/usr/bin/uptime"
        case .system: return "/usr/bin/sw_vers"
        case .arch: return "/usr/bin/uname"
        case .disk: return "/bin/df"
        case .vm: return "/usr/bin/vm_stat"
        case .cpu: return "/usr/sbin/sysctl"
        case .power: return "/usr/bin/pmset"
        case .calendar: return "/usr/bin/cal"
        }
    }
}

struct WorkPrompt: View {
    @ObservedObject var tile: Tile
    @State private var input = "uptime"
    @State private var output = ""
    @State private var interval = 0
    @State private var busy = false

    var body: some View {
        VStack(alignment:.leading) {
            HStack {
                WorkHeading("Yerel komut","terminal")
                Spacer()
                Picker("Tekrar",selection:$interval) {
                    Text("Elle").tag(0)
                    ForEach([5,15,60],id:\.self) { Text("\($0) sn").tag($0) }
                }.fixedSize().labelsHidden()
            }
            HStack {
                Menu {
                    ForEach(WorkLocalCommand.allCases,id:\.self) { command in
                        Button(command.rawValue) { input = command.rawValue }
                    }
                } label: { Image(systemName:"chevron.down") }.fixedSize().menuStyle(.borderlessButton)
                TextField("Komut",text:$input).font(.system(.body,design:.monospaced)).onSubmit { Task { await run() } }
                    .widgetInput()
                Button("Çalıştır",systemImage:"play.fill") { Task { await run() } }.labelStyle(.iconOnly).disabled(busy)
            }
            ScrollView([.vertical,.horizontal]) {
                Text(output.isEmpty ? "Menüden bir komut seç." : output)
                    .font(.system(.caption,design:.monospaced)).textSelection(.enabled).widgetInput()
                    .frame(minWidth:294,alignment:.topLeading)
            }.widgetInput(scrollOnly:true).frame(maxWidth:.infinity,maxHeight:.infinity).padding(8).workCard()
            Text("Yalnızca menüdeki salt okunur komutlar çalışır.").font(.caption).foregroundStyle(.secondary)
        }.task(id:interval) {
            guard !tile.isPreview, interval > 0 else { return }
            while !Task.isCancelled {
                await run()
                do { try await Task.sleep(for:.seconds(interval)) } catch { return }
            }
        }
    }

    func run() async {
        guard !busy, !tile.isPreview else { return }
        guard let command = WorkLocalCommand(rawValue:input.trimmingCharacters(in:.whitespacesAndNewlines)) else {
            output = "Listeden bir komut gir."; return
        }
        busy = true
        defer { busy = false }
        let result = await WorkOutput.run(command.executable, command.rawValue.split(separator:" ").dropFirst().map(String.init))
        output = result.text.isEmpty ? "Çıktı yok." : result.text
    }
}

struct WorkTrash: View {
    @State private var count: Int?
    @State private var error = ""
    @State private var enabled = false
    @State private var busy = false
    var body: some View {
        HStack(spacing:14) {
            Image(systemName:(count ?? 0) > 0 ? "trash.fill" : "trash")
                .font(.system(size:38,weight:.light)).foregroundStyle(.tint)
                .frame(width:76,height:76).workCard()
            VStack(alignment:.leading,spacing:8) {
                WorkHeading("Çöp Sepeti","archivebox")
                if let count { Text("\(count) öğe").font(.title2).monospacedDigit() }
                else { Text(error.isEmpty ? "Öğe sayısı için Finder izni gerekir." : error).font(.caption) }
                HStack {
                    Button(enabled ? "Durdur" : "Say") {
                        if enabled { count = nil }
                        enabled.toggle()
                    }.disabled(busy)
                    Button("Finder’da aç") {
                        NSWorkspace.shared.open(URL(fileURLWithPath:NSHomeDirectory()).appendingPathComponent(".Trash"))
                    }
                }
            }
        }.task(id:enabled) {
            guard enabled else { return }
            while !Task.isCancelled {
                busy = true
                let response = await WorkOutput.run("/usr/bin/osascript",["-e","tell application \"Finder\" to count items of trash"],seconds:45)
                busy = false
                guard response.ok, let number = Int(response.text) else {
                    error = "Finder erişimi reddedildi veya yanıt vermedi."
                    enabled = false
                    count = nil
                    return
                }
                count = number
                do { try await Task.sleep(for:.seconds(30)) } catch { return }
            }
        }
    }
}

struct WorkMusic: View {
    var stage = false
    enum Player: String, CaseIterable {
        case apple = "Music", spotify = "Spotify"
        var id: String { self == .apple ? "com.apple.Music" : "com.spotify.client" }
    }
    enum Command: String { case info = "", back = "previous track", play = "playpause", next = "next track" }

    @State private var player = Player.apple
    @State private var enabled = false
    @State private var track = ""
    @State private var artist = ""
    @State private var playing = false
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        VStack(spacing: stage ? 5 : 14) {
            HStack {
                WorkHeading("Müzik","music.note")
                Spacer()
                Picker("Oynatıcı",selection:$player) {
                    ForEach(Player.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.fixedSize().labelsHidden().disabled(enabled)
            }
            if enabled {
                Spacer(minLength:0)
                if !stage { Image(systemName:playing ? "waveform" : "music.note.list")
                    .font(.system(size:46,weight:.light)).foregroundStyle(.tint) }
                Text(track.isEmpty ? "Parça yok" : track)
                    .font(.title3).fontWeight(.medium).lineLimit(stage ? 1 : 2).multilineTextAlignment(.center)
                Text(artist).lineLimit(1).foregroundStyle(.secondary)
                HStack(spacing:30) {
                    control(.back,"backward.fill","Önceki")
                    control(.play,playing ? "pause.fill" : "play.fill","Oynat veya duraklat")
                    control(.next,"forward.fill","Sonraki")
                }.font(.title2).disabled(busy)
                Spacer(minLength:0)
                Button("Bağlantıyı kes") { enabled = false; track = ""; artist = ""; playing = false }.disabled(busy)
            } else {
                if stage { Text(error.isEmpty ? "Otomasyon izniyle açık oynatıcıyı denetle." : error).font(.callout).frame(maxHeight:.infinity) } else { WorkGuide("headphones",error.isEmpty ? "Açık olan oynatıcıya bağlanır. macOS, parçayı okumak ve oynatmayı yönetmek için otomasyon izni isteyebilir." : error) }
                Button("Bağlan") { error = ""; enabled = true }.buttonStyle(.borderedProminent)
            }
        }.task(id:enabled) {
            guard enabled else { return }
            while !Task.isCancelled && enabled {
                await send(.info)
                do { try await Task.sleep(for:.seconds(4)) } catch { return }
            }
        }
    }
    func control(_ command: Command,_ symbol:String,_ description:String) -> some View {
        Button(description,systemImage:symbol) { Task { await send(command) } }.labelStyle(.iconOnly)
    }
    func send(_ command: Command) async {
        guard enabled, !busy else { return }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier:player.id).isEmpty else {
            error = "Önce \(player.rawValue) uygulamasını aç ve bir parça seç."; enabled = false; return
        }
        busy = true
        defer { busy = false }
        // All script fragments are compile-time enum cases. No metadata is interpolated.
        let script = """
        tell application id "\(player.id)"
            \(command.rawValue)
            set p to player state as string
            try
                return p & linefeed & (name of current track) & linefeed & (artist of current track)
            on error
                return p
            end try
        end tell
        """
        let response = await WorkOutput.run("/usr/bin/osascript",["-e",script],seconds:45)
        guard response.ok else { error = "Oynatıcı yanıt vermedi. Otomasyon iznini ve açık parçayı kontrol et."; enabled = false; return }
        let data = response.text.components(separatedBy:"\n")
        playing = data.first == "playing"
        track = data.count > 1 ? data[1] : ""
        artist = data.count > 2 ? data[2] : ""
    }
}
