import Foundation

struct DevFailure:Equatable {
    let cause:OrbitNetworkError
    var retry:Date?

    static func read(_ error:Error,for request:OrbitNetwork.Request,network:OrbitNetwork) async ->Self {
        let reason=OrbitNetworkError.describe(error)
        let retry=reason == .limited ? await network.retryDate(for:request):nil
        return Self(cause:reason,retry:retry)
    }
    var label:String {
        if let retry {
            let format=OrbitFormat.current
            let day=format.date(retry,template:"d MMM")
            return orbitText("Yenileme sınırı · ","Retry after ")+day+" · "+format.time(retry,seconds:true)
        }
        return cause.errorDescription ?? orbitText("Yüklenemedi.","Couldn’t load.")
    }
}

/// Successful, explicitly loaded first pages only. A partial refresh leaves
/// the baseline intact, with no stale markers on the currently shown rows.
struct DevFirstPage {
    private(set) var previous:Set<Int64>?
    private(set) var added=Set<Int64>()
    private(set) var compared=false

    mutating func observe(_ page:DevService.Result) {
        added=[]
        compared=false
        guard page.metadataError==nil,page.listError==nil else{return}
        let ids=Set(page.entries.compactMap(\.stableID))
        guard ids.count==page.entries.count,ids.allSatisfy({$0>0}) else{return}
        if let previous {
            compared=true
            added=ids.subtracting(previous)
        }
        previous=ids
    }
}

/// HEAD status codes are real responses, including 4xx and 5xx. A timeout is
/// a failed check, while a missing interval does not represent a check at all.
struct DevSiteHistory {
    struct Sample:Equatable {
        let date:Date
        let code:Int?
        let latency:Int?
        let failure:OrbitNetworkError?
        var success:Bool {code.map{(200...299).contains($0)} ?? false}
        var title:String {
            if let code {return "HTTP \(code)"}
            if failure == .timeout {return orbitText("Zaman aşımı","Timed out")}
            if failure == .offline {return orbitText("Çevrimdışı","Offline")}
            return orbitText("Yanıt yok","No response")
        }
        var detail:String? {
            if code==405 {return orbitText("Bu kontrol desteklenmiyor","Check unsupported")}
            guard let code else{return failure == .timeout || failure == .offline ? nil:failure?.errorDescription}
            if (300...399).contains(code) {return orbitText("Yönlendirme","Redirect")}
            return latency.map{"\($0) ms"}
        }
    }
    private(set) var samples=[Sample?](repeating:nil,count:24)
    private(set) var lastResponse:Sample?
    /// The last good answer. Its time stays after it has left the chart.
    private(set) var lastSuccess:Date?
    var latest:Sample? {samples.last ?? nil}
    mutating func record(_ sample:Sample,period:Int) {
        var missing=0
        if let old=latest {
            let turns=sample.date.timeIntervalSince(old.date)/Double(max(1,period)*60)
            if turns.isFinite {missing=max(0,Int(min(24,max(0,turns)).rounded())-1)}
        }
        samples.removeFirst(missing+1)
        samples.append(contentsOf:repeatElement(nil,count:missing))
        samples.append(sample)
        if sample.code != nil {lastResponse=sample}
        if sample.success {lastSuccess=sample.date}
    }
}

/// An opaque token scopes every request, including refreshing the same source.
struct DevSession {
    private(set) var id:UUID?
    private(set) var source=""
    private(set) var history=DevSiteHistory()
    private(set) var comparison=DevFirstPage()
    private(set) var result:DevService.Result?
    private(set) var failure:DevFailure?
    private(set) var updated:Date?
    private(set) var busy=false
    mutating func start(_ source:String) {
        self=Self()
        self.source=source
        refresh()
    }
    mutating func refresh() {
        guard !busy,!source.isEmpty else{return}
        id=UUID()
        busy=true
        failure=nil
    }
    mutating func stop() {self=Self()}
    mutating func begin(_ token:UUID) {
        guard id==token else{return}
        busy=true
    }
    mutating func finish(_ token:UUID,kind:Kind,response:DevService.Result?,error:DevFailure?,
                         date:Date,period:Int) {
        guard id==token else{return}
        busy=false
        if kind == .uptime {
            history.record(.init(date:date,code:response?.statusCode,latency:response?.latency,
                                 failure:error?.cause),period:period)
        } else {
            failure=error
            // What is known stays when a refresh fails, with the time of its reading.
            guard var response else{return}
            if let old=result {
                if response.metadataError != nil {response.repo=response.repo ?? old.repo}
                if response.listError != nil,response.entries.isEmpty {response.entries=old.entries}
            }
            if kind == .github || kind == .pulls {comparison.observe(response)}
            result=response
            if response.listError==nil {updated=date}
        }
    }
}
