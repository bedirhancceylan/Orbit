import AppKit

// Manual read-only integration test. Never record device names, IP addresses,
// user paths, process names, audio levels or the user's clipboard.
extension TimerSmoke {
    static func localReadings() throws {
        var system=MeterSource(), traffic=MeterSource(), local=MeterSource()
        _=system.poll(.system)
        _=traffic.poll(.network)
        Thread.sleep(forTimeInterval:0.55)
        let second=system.poll(.system)
        try require(second.cpu.map{(0...1).contains($0)} == true,"Mach CPU · ardışık iki ölçüm")
        try require(second.system.first{$0.name=="RAM"}?.number != nil,"Mach RAM · geçerli okuma")
        print(second.system.first{$0.name=="GPU"}?.number == nil ? "GPU · veri yok" : "GPU · donanım ölçümü alındı")
        let network=traffic.poll(.network)
        try require(!network.down.isEmpty && !network.up.isEmpty,"Ağ · arayüz sayaçlarında geçerli farklar")
        let battery=local.poll(.batteries)
        print(battery.internalBattery?.level != nil ? "IOKit · pil seviyesi alındı":"IOKit · dahili pil bildirilmedi")
        let storage=local.poll(.storage)
        try require(storage.disks.contains{$0.url?.path == "/"},"Storage · başlangıç diski")
        let devices=local.poll(.devices).devices
        try require(devices.contains{$0.icon == .display},"Devices · ekran algılandı")
        try require(devices.contains{$0.icon == .disk},"Devices · takılı birim algılandı")
        try require(PersonalOutput.current() != nil,"Core Audio · varsayılan çıkış okundu")
    }
}
