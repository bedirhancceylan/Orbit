import Foundation
import Darwin

extension SystemReadings.Network {
    static func isCarrier(_ name: String) -> Bool {
        name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }

    /// Query physical Wi-Fi, Ethernet and mobile interfaces only. Exclude
    /// software tunnels and loopback so a VPN does not count a packet twice.
    /// An active local link is not a test of connectivity to any website.
    static func read(includeAddress: Bool) -> Self {
        var result = Self(when: Date.timeIntervalSinceReferenceDate, interfaces: [:],
                          uptime: ProcessInfo.processInfo.systemUptime)
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else {
            result.failed = true
            return result
        }
        defer { freeifaddrs(head) }
        var active = Set<String>()
        var fallback = [String: Counts]()
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let current = cursor {
            let item = current.pointee
            cursor = item.ifa_next
            let flags = UInt32(IFF_UP | IFF_RUNNING)
            guard item.ifa_flags & flags == flags, let p = item.ifa_addr else { continue }
            let name = String(cString: item.ifa_name)
            guard isCarrier(name) else { continue }
            switch Int32(p.pointee.sa_family) {
            case AF_INET:
                // Only the existing standalone network tool displays the local IPv4. Ignore a self-assigned v4
                // address when there is no other configured network.
                guard Int(p.pointee.sa_len) >= MemoryLayout<sockaddr_in>.size else { continue }
                let address = UnsafeRawPointer(p).loadUnaligned(as: sockaddr_in.self)
                let value = UInt32(bigEndian: address.sin_addr.s_addr)
                guard value != 0, value >> 16 != 0xa9fe else { continue }
                active.insert(name)
                if includeAddress, result.ip == nil {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(p, socklen_t(p.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        result.ip = String(cString: host)
                    }
                }
            case AF_INET6:
                guard Int(p.pointee.sa_len) >= MemoryLayout<sockaddr_in6>.size else { continue }
                let address = UnsafeRawPointer(p).loadUnaligned(as: sockaddr_in6.self)
                let usable = withUnsafeBytes(of: address.sin6_addr) { bytes in
                    !(bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80) && bytes.contains(where: { $0 != 0 })
                }
                if usable { active.insert(name) }
            case AF_LINK:
                guard let raw = item.ifa_data else { continue }
                let data = raw.assumingMemoryBound(to: if_data.self).pointee
                fallback[name] = Counts(received: data.ifi_ibytes, sent: data.ifi_obytes,
                                        index: if_nametoindex(item.ifa_name))
            default: break
            }
        }
        guard !active.isEmpty else { return result }
        for name in active {
            guard let narrow = fallback[name], narrow.index != 0 else {
                result.failed = true
                return result
            }
            result.interfaces[name] = readCounters(index: narrow.index) ?? narrow
        }
        return result
    }

    /// Use the public, per-interface 64-bit MIB. On some releases
    /// NET_RT_IFLIST2 reports only the low 32 bits in 64-bit fields.
    /// If this read fails the caller uses getifaddrs and re-baselines
    /// on every change of counter width.
    private static func readCounters(index: UInt32) -> Counts? {
        guard let id = Int32(exactly: index) else { return nil }
        var keys: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, id, IFDATA_GENERAL]
        var row = ifmibdata()
        var size = MemoryLayout<ifmibdata>.size
        guard sysctl(&keys, 6, &row, &size, nil, 0) == 0, size == MemoryLayout<ifmibdata>.size else { return nil }
        return Counts(inbound: row.ifmd_data.ifi_ibytes, outbound: row.ifmd_data.ifi_obytes, index: index)
    }
}
