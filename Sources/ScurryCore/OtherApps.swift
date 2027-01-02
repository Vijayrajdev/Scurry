import Foundation

/// Apps that Scurry should treat with care.
public enum OtherApps {
    /// These show another computer, which smooths scrolling itself or needs the wheel as it is.
    static let remote: Set<String> = [
        "com.microsoft.rdc.macos", "com.vmware.fusion", "com.vmware.horizon", "org.virtualbox.app.VirtualBoxVM", "com.utmapp.UTM",
        "com.teamviewer.TeamViewer", "com.philandro.anydesk", "com.carriez.rustdesk", "com.realvnc.vncviewer", "com.citrix.receiver.icaviewer.mac",
        "com.apple.ScreenSharing", "com.moonlight-stream.Moonlight", "com.nvidia.gfnpc.mall",
    ]
    public static func showsAnotherComputer(_ id: String) -> Bool { remote.contains(id) || id.hasPrefix("com.parallels.") }
    /// Home and End already mean something here.
    static let terminals: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper"]
    /// `category` is the app's own LSApplicationCategoryType.
    public static func scrollsByItself(_ id: String, category: String?) -> Bool {
        showsAnotherComputer(id) || (category?.hasPrefix("public.app-category.") == true && category?.hasSuffix("games") == true)
    }

    private static let mouseApps: [(id: String, name: String)] = [
        ("com.caldis.Mos", "Mos"), ("com.lujjjh.LinearMouse", "LinearMouse"), ("com.nuebling.mac-mouse-fix", "Mac Mouse Fix"),
        ("com.naotanhaocan.BetterMouse", "BetterMouse"), ("jp.plentycom.", "SteerMouse"), ("com.logi.", "Logi Options+"),
        ("com.pilotmoon.scroll-reverser", "Scroll Reverser"), ("com.theron.UnnaturalScrollWheels", "UnnaturalScrollWheels"),
    ]
    private static let displayApps = ["BetterDisplay", "Lunar", "MonitorControl", "MonitorControlLite", "DisplayBuddy", "Crisp", "Candela", "OpenDisplay"]
    /// Other apps that change monitors, by name.
    public static func displayApps(running names: [String?]) -> [String] { displayApps.filter(names.contains) }

    private static let keyboardApps: [(id: String, name: String)] = [
        ("org.pqrs.Karabiner-", "Karabiner-Elements"), ("com.knollsoft.Hyperkey", "Hyperkey"), ("com.knollsoft.Superkey", "Superkey"),
        ("com.keyboardmaestro", "Keyboard Maestro"), ("com.hegenberg.BetterTouchTool", "BetterTouchTool"),
    ]
    /// Other apps that change keys, by name.
    public static func keyboardApps(running ids: [String?]) -> [String] {
        keyboardApps.filter { app in ids.contains { $0?.lowercased().hasPrefix(app.id.lowercased()) == true } }.map(\.name)
    }
    /// It takes hold of whole keyboards, so nothing else should change their keys.
    public static let takesKeyboards = "Karabiner-Elements"

    /// Other apps that change what a mouse does, by name.
    public static func mouseApps(running: [(id: String?, name: String?)]) -> [String] {
        mouseApps.filter { app in running.contains { $0.id?.lowercased().hasPrefix(app.id.lowercased()) == true || $0.name == app.name } }.map(\.name)
    }
}
