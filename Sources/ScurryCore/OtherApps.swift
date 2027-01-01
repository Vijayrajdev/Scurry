import Foundation

/// Apps that Scurry should treat with care.
public enum OtherApps {
    /// These show another computer, which smooths scrolling itself or needs the wheel as it is.
    static let remote: Set<String> = [
        "com.microsoft.rdc.macos", "com.vmware.fusion", "com.vmware.horizon", "org.virtualbox.app.VirtualBoxVM", "com.utmapp.UTM",
        "com.teamviewer.TeamViewer", "com.philandro.anydesk", "com.carriez.rustdesk", "com.realvnc.vncviewer", "com.citrix.receiver.icaviewer.mac",
        "com.apple.ScreenSharing", "com.moonlight-stream.Moonlight", "com.nvidia.gfnpc.mall",
    ]
    /// `category` is the app's own LSApplicationCategoryType.
    public static func scrollsByItself(_ id: String, category: String?) -> Bool {
        remote.contains(id) || id.hasPrefix("com.parallels.") || (category?.hasPrefix("public.app-category.") == true && category?.hasSuffix("games") == true)
    }

    private static let mouseApps: [(id: String, name: String)] = [
        ("com.caldis.Mos", "Mos"), ("com.lujjjh.LinearMouse", "LinearMouse"), ("com.nuebling.mac-mouse-fix", "Mac Mouse Fix"),
        ("com.naotanhaocan.BetterMouse", "BetterMouse"), ("jp.plentycom.", "SteerMouse"), ("com.logi.", "Logi Options+"),
        ("com.pilotmoon.scroll-reverser", "Scroll Reverser"), ("com.theron.UnnaturalScrollWheels", "UnnaturalScrollWheels"),
    ]
    /// Other apps that change what a mouse does, by name.
    public static func mouseApps(running: [(id: String?, name: String?)]) -> [String] {
        mouseApps.filter { app in running.contains { $0.id?.lowercased().hasPrefix(app.id.lowercased()) == true || $0.name == app.name } }.map(\.name)
    }
}
