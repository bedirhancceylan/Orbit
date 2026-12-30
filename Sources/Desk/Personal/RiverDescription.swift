import Foundation

extension RiverLight {
    /// Semantic content is read on focus. Canvas elements and frame updates
    /// never become accessibility children or post live announcements.
    func description(english: Bool) -> String {
        let text: (String, String)
        switch visitor {
        case .crocodile: text = ("Timsah suyun yüzeyinde.", "A crocodile rests at the surface.")
        case .lynx: text = ("Kıyıda bir vaşak var.", "A lynx stands on the bank.")
        case .wolf: text = ("Kurt gökyüzüne bakıyor.", "A wolf looks up at the sky.")
        case .owl: text = ("Baykuş dalda bekliyor.", "An owl perches on a branch.")
        case .fox: text = ("Tilki kıyıda oturuyor.", "A fox sits by the river.")
        case .hare: text = ("Yaban tavşanı kıyıda.", "A hare rests on the bank.")
        case .crane: text = ("Turna sığ suda duruyor.", "A crane stands in the shallows.")
        case .gazelle: text = ("Ceylan nehirden su içiyor.", "A gazelle drinks from the river.")
        case .zebra: text = ("Zebra nehirden su içiyor.", "A zebra drinks from the river.")
        case .stag: text = ("Geyik nehirden su içiyor.", "A deer drinks from the river.")
        case .giraffe: text = ("Zürafa kıyıda.", "A giraffe stands on the bank.")
        case .lions: text = ("Aslanlar yavrularıyla kıyıda.", "Lions stand by the river with their cub.")
        case .hippo: text = ("Su aygırı başını sudan çıkarmış.", "A hippo peeks out of the river.")
        case .elephant: text = ("Fil hortumunu suya uzatıyor.", "An elephant reaches for the water with its trunk.")
        case .rhino: text = ("Gergedan kıyıda.", "A rhino stands by the river.")
        case .wildebeest: text = ("Gnu nehirden su içiyor.", "A wildebeest drinks from the river.")
        case .flamingo: text = ("Flamingo tek ayak üzerinde.", "A flamingo balances on one leg.")
        case .cheetah: text = ("Çita kıyıda bekliyor.", "A cheetah waits on the bank.")
        case .elk: text = ("Sığın nehirden su içiyor.", "A moose drinks from the river.")
        case .leopard: text = ("Nehir kıyısında leopar var.", "A leopard stands on the bank.")
        case .eagleOwl: text = ("Puhu dalda bekliyor.", "An eagle owl perches on a branch.")
        case .panther: text = ("Kara panter kıyıda.", "A black panther crouches by the river.")
        case .caiman: text = ("Kayman su yüzeyinde.", "A caiman rests at the surface.")
        case .jackal: text = ("Çakal kıyıda.", "A jackal stands by the river.")
        case .caracal: text = ("Karakulak kıyıda.", "A caracal stands on the bank.")
        case .jaguar: text = ("Jaguar nehir kıyısında.", "A jaguar stands on the bank.")
        }
        let period: (String, String)
        if night { period = ("Gece", "Night") }
        else if !afterNoon { period = ("Sabah", "Morning") }
        else if elevation > 20 { period = ("Gündüz", "Daytime") }
        else { period = ("Akşam", "Evening") }
        return english ? period.1 + ". " + text.1 : period.0 + ". " + text.0
    }
}
