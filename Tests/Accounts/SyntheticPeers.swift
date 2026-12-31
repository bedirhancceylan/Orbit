import Foundation
@testable import Desk

/// Tests and offscreen QA share only local, ephemeral fixtures. Never
/// construct a live relay or point the vault at the application's directory.
@MainActor final class SyntheticPeers:OrbitPeerRelay {
    private var observers:[UUID:([String], Receiver)]=[:]
    private var second:Int64=1_800_000_000
    private(set) var posted=0
    private(set) var packets:[Packet]=[]
    var publishError:Error?
    var listenError:Error?
    var delayed=false
    var held:CheckedContinuation<Void,Never>?
    var now=Date(timeIntervalSince1970:1_800_000_000)
    /// How far each device's clock is ahead: local, first, second.
    var ahead:[TimeInterval]=[0,0,0]

    func publish(_ packet:Packet) async throws {
        if let publishError {throw publishError}
        if delayed {await withCheckedContinuation {held=$0}}
        posted+=1
        packets.append(packet)
        deliver(packet)
    }

    /// Also hands an old packet over again, with a new service time.
    func deliver(_ packet:Packet) {
        second+=1
        for (topics,receive) in observers.values where topics.contains(packet.topic) {
            receive(.message(packet,time:second))
        }
    }

    func listen(topics:[String],receive:@escaping Receiver) async throws {
        if let listenError {throw listenError}
        let id=UUID()
        observers[id]=(topics,receive)
        defer {observers[id]=nil}
        second+=1
        receive(.open(time:second))
        while !Task.isCancelled {
            try await Task.sleep(for:.milliseconds(10))
            if let listenError {throw listenError}
        }
    }

    struct Group {
        let local,first,second:OrbitPeerCircle
        let vault:OrbitPeerVault
    }

    func pair(in root:URL,long:Bool=false) async throws -> Group {
        let vault=OrbitPeerVault(folder:root.appendingPathComponent("local"))
        let a=OrbitPeerVault(folder:root.appendingPathComponent("first"))
        let b=OrbitPeerVault(folder:root.appendingPathComponent("second"))
        let labels=long ? ["Ada Defne Uzun Örnek Soyadı","Güneş Aylin Test Hesabı"]:["Ada","Deniz"]
        func record(_ index:Int,issuer:Bool)->OrbitPeerRecord {
            .init(id:UUID(),alias:issuer ? labels[index]:"Örnek",key:Data(repeating:UInt8(index+1),count:32),issuer:issuer)
        }
        try vault.save(.init(people:[record(0,issuer:true),record(1,issuer:true)]))
        try a.save(.init(people:[record(0,issuer:false)]))
        try b.save(.init(people:[record(1,issuer:false)]))
        func make(_ vault:OrbitPeerVault,_ index:Int)->OrbitPeerCircle {
            let item=OrbitPeerCircle(relay:self,vault:vault,now:{self.now+self.ahead[index]})
            item.start()
            return item
        }
        let group=Group(local:make(vault,0),first:make(a,1),second:make(b,2),vault:vault)
        try await wait {group.local.connected && group.first.connected && group.second.connected}
        return group
    }

    func wait(_ condition:()->Bool) async throws {
        for _ in 0..<500 {
            if condition() {return}
            try await Task.sleep(for:.milliseconds(10))
        }
        throw CocoaError(.featureUnsupported)
    }
}
