import SwiftUI
import AppKit

// Keep the desktop foreground and contrast tokens identical across the two
// existing widget families. LegacyFace provides the sole outer background.
typealias WorkInk=ClockInk

extension View {
    func workType(_ size:CGFloat,_ color:Color=WorkInk.white,_ weight:Font.Weight = .medium,
                  minimum:CGFloat=0.74)->some View {
        font(.system(size:size,weight:weight)).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(minimum)
    }
    func workHideSensitive(_ action:@escaping ()->Void)->some View {
        onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)){_ in action()}
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in action()}
            .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))){_ in action()}
    }
}

struct WorkButton:View {
    let title:String
    let color:Color?
    let symbol:String?
    let iconOnly:Bool
    let action:()->Void
    init(_ title:String,_ color:Color?=nil,symbol:String?=nil,iconOnly:Bool=false,
         action:@escaping ()->Void) {
        self.title=title
        self.color=color
        self.symbol=symbol
        self.iconOnly=iconOnly
        self.action=action
    }
    var body:some View {
        Button(action:action) {
            HStack(spacing:5) {
                if let symbol {Image(systemName:symbol)}
                if !iconOnly {Text(title)}
            }.workType(13,color==nil ? WorkInk.white:WorkInk.black,.semibold)
                .padding(.horizontal,iconOnly ? 0:11).frame(minWidth:30,minHeight:30)
                .background(color ?? WorkInk.plate,in:Capsule()).contentShape(Capsule())
        }.buttonStyle(ClockPressure()).accessibilityLabel(title).help(title)
    }
}
