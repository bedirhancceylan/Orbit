import AppKit
import Carbon

/// Query Finder off the main thread, once per desktop snapshot. Only geometry
/// and icon layout properties cross the process boundary, never item objects.
enum FinderIcons {
    enum Issue: Error, Equatable { case permission, denied, unavailable }
    typealias Descriptor = NSAppleEventDescriptor
    enum Field: String {
        case bounds = "pbnd", position = "dpos", iconSize = "lvis", labelPosition = "lpos"
    }

    struct Snapshot {
        let boxes:[CGRect]
        let incomplete:Bool
        // Bounds and default icon metrics can help a placement preview, but
        // they cannot prove where a Finder item actually landed.
        let estimated:Bool
        init(boxes:[CGRect], incomplete:Bool, estimated:Bool=false) {
            // Finder can enumerate the same desktop in a different order.
            // Sort on the reader queue, preserving coincident items in stacks.
            self.boxes = boxes.sorted { a,b in
                if a.minX != b.minX {return a.minX < b.minX}
                if a.minY != b.minY {return a.minY < b.minY}
                if a.width != b.width {return a.width < b.width}
                return a.height < b.height
            }
            self.incomplete=incomplete
            self.estimated=estimated
        }
    }
    static func read(primaryTop: CGFloat, requestPermission: Bool) -> Result<Snapshot,Issue> {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
            .first(where: { !$0.isTerminated && $0.bundleURL?.path == "/System/Library/CoreServices/Finder.app" })
        else { return .failure(.unavailable) }
        let target = Descriptor(processIdentifier: finder.processIdentifier)
        let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(kAECoreSuite),
                                                          AEEventID(kAEGetData), requestPermission)
        guard status == noErr else { return .failure(issue(Int(status))) }
        do {
            let result = try geometry(primaryTop: primaryTop) { field in
                guard !finder.isTerminated else { throw Issue.unavailable }
                let request = try event(for: field, target: target)
                let noPrompt = Descriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
                let reply: Descriptor
                do {
                    reply = try request.sendEvent(options: [.waitForReply, .neverInteract, .dontRecord, noPrompt],
                                                  timeout: 0.65)
                } catch let error as NSError {
                    return try value(errorCode: error.code, data: nil)
                }
                let status = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0
                return try value(errorCode: Int(status), data: reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)))
            }
            return .success(result)
        } catch let error as Issue {
            return .failure(error)
        } catch {
            return .failure(.unavailable)
        }
    }

    private static func issue(_ code: Int) -> Issue {
        switch code {
        case -1744: return .permission
        case -1743: return .denied
        default: return .unavailable
        }
    }

    static func value(errorCode: Int, data: Descriptor?) throws -> Descriptor? {
        // A property can be unsupported, e.g. item bounds on a grouped desktop.
        // Do not retry after a timeout or an Automation denial.
        switch errorCode {
        case 0: return data
        case -1700, -1708, -1719, -1728, -10000: return nil
        default: throw issue(errorCode)
        }
    }

    private static func code(_ key: String) -> OSType {
        key.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    // Finder.sdef: get bounds (or desktop position) of every item of desktop.
    // Finder's item is 'cobj', distinct from Carbon's generic 'citm'.
    static func event(for field: Field, target: Descriptor) throws -> Descriptor {
        func specifier(_ kind: OSType, _ form: OSType, _ data: Descriptor, in parent: Descriptor) throws -> Descriptor {
            let item = Descriptor.record()
            item.setDescriptor(Descriptor(typeCode: kind), forKeyword: AEKeyword(keyAEDesiredClass))
            item.setDescriptor(Descriptor(enumCode: form), forKeyword: AEKeyword(keyAEKeyForm))
            item.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
            item.setDescriptor(parent, forKeyword: AEKeyword(keyAEContainer))
            guard let spec = item.coerce(toDescriptorType: DescType(typeObjectSpecifier)) else { throw Issue.unavailable }
            return spec
        }
        func property(_ key: String, of parent: Descriptor) throws -> Descriptor {
            try specifier(OSType(cProperty), OSType(formPropertyID), Descriptor(typeCode: code(key)), in: parent)
        }
        let desktop = try property("desk", of: .null())
        let container: Descriptor
        switch field {
        case .bounds, .position:
            var all = OSType(kAEAll)
            guard let ordinal = Descriptor(descriptorType: DescType(typeAbsoluteOrdinal), bytes: &all,
                                           length: MemoryLayout<OSType>.size) else { throw Issue.unavailable }
            container = try specifier(OSType(cObject), OSType(formAbsolutePosition), ordinal, in: desktop)
        case .labelPosition, .iconSize:
            container = try property("icop", of: property("cwnd", of: desktop))
        }
        let event = Descriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEGetData),
                               targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                               transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(try property(field.rawValue, of: container), forKeyword: AEKeyword(keyDirectObject))
        return event
    }

    static func snapshot(primaryTop: CGFloat, fetch: (Field) throws -> Descriptor?) throws -> [CGRect] {
        try geometry(primaryTop: primaryTop, fetch: fetch).boxes
    }

    static func geometry(primaryTop: CGFloat, fetch: (Field) throws -> Descriptor?) throws -> Snapshot {
        guard primaryTop.isFinite else { throw Issue.unavailable }
        // Desktop position is the icon centre on the desktop. "bounds" can
        // instead describe Finder's folder view and stay behind after a drop.
        let points = rows(try fetch(.position), arity: 2)
        let fallback = points == nil || points?.isEmpty == true || points?.contains(where:{$0 == nil}) == true
        let bounds = fallback ? rows(try fetch(.bounds), arity: 4)?.map { row -> CGRect? in
            guard let p = row, (1...768).contains(p[2]-p[0]), (1...512).contains(p[3]-p[1]) else { return nil }
            return CGRect(x: p[0], y: primaryTop-p[3], width: p[2]-p[0], height: p[3]-p[1])
        } : nil
        if points?.isEmpty == true && (bounds == nil || bounds?.isEmpty == true) {
            return Snapshot(boxes:[],incomplete:false,estimated:bounds == nil)
        }
        // A missing property is recoverable for previews. An Automation
        // denial at any point invalidates the entire read.
        func metric(_ field:Field) throws -> Descriptor? {
            do {return try fetch(field)}
            catch Issue.unavailable {return nil}
        }
        let rawSize = try metric(.iconSize)?.int32Value ?? 0
        let size = (16...512).contains(rawSize) ? CGFloat(rawSize) : 64
        let label = try metric(.labelPosition)?.enumCodeValue
        let right = label == code("lrgt")
        let estimated = fallback || !(16...512).contains(rawSize) || (!right && label != code("lbot"))
        func withLabel(_ box:CGRect)->CGRect {
            if right {
                return CGRect(x:box.minX, y:box.midY-max(36,box.height)/2,
                              width:box.width+144, height:max(36,box.height))
            }
            let width=max(132,box.width)
            return CGRect(x:box.midX-width/2,y:box.minY-42,width:width,height:box.height+42)
        }
        var boxes=[CGRect]()
        var incomplete=false
        let paired=points?.count == bounds?.count
        for (index,entry) in (points ?? []).enumerated() {
            if let p=entry {
                boxes.append(withLabel(CGRect(x:p[0]-size/2,y:primaryTop-p[1]-size/2,width:size,height:size)))
            } else if paired,let bounds,let box=bounds[index] {
                boxes.append(withLabel(box))
            } else {incomplete=true}
        }
        if !paired,let bounds {
            if points?.isEmpty == false {incomplete=true}
            for box in bounds {
                if let box {boxes.append(withLabel(box))} else {incomplete=true}
            }
        }
        guard !boxes.isEmpty else {throw Issue.unavailable}
        return Snapshot(boxes:boxes,incomplete:incomplete,estimated:estimated)
    }

    private static func rows(_ value: Descriptor?, arity: Int) -> [[CGFloat]?]? {
        guard let value else { return nil }
        if let single = coordinates(value, arity: arity) { return [single] }
        guard value.descriptorType == typeAEList else { return nil }
        return (0..<value.numberOfItems).map { i in
            value.atIndex(i+1).flatMap { coordinates($0, arity: arity) }
        }
    }

    private static func coordinates(_ value: Descriptor, arity: Int) -> [CGFloat]? {
        if value.descriptorType == typeAEList {
            guard value.numberOfItems == arity else { return nil }
            var result = [CGFloat]()
            for i in 1...arity {
                guard let n = value.atIndex(i) else { return nil }
                switch n.descriptorType {
                case typeSInt16, typeSInt32, typeUInt32, typeSInt64, typeIEEE32BitFloatingPoint, typeIEEE64BitFloatingPoint:
                    let v = CGFloat(n.doubleValue)
                    guard v.isFinite, abs(v) < 1_000_000 else { return nil }
                    result.append(v)
                default: return nil
                }
            }
            return result
        }
        // Native QuickDraw records use vertical, horizontal order with signed
        // coordinates. AE lists above are horizontal, vertical. No Retina scaling.
        let data = value.data
        let short = value.descriptorType == (arity == 4 ? typeQDRectangle : typeQDPoint)
        let long = value.descriptorType == (arity == 4 ? typeLongRectangle : typeLongPoint)
        guard (short || long), data.count == arity*(short ? 2 : 4) else { return nil }
        return data.withUnsafeBytes { bytes in
            (0..<arity).map { i in
                let slot = i ^ 1
                return short ? CGFloat(bytes.loadUnaligned(fromByteOffset: slot*2, as: Int16.self))
                             : CGFloat(bytes.loadUnaligned(fromByteOffset: slot*4, as: Int32.self))
            }
        }
    }
}
