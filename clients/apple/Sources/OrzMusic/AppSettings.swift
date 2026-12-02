import Foundation

enum AppSettings {
    private static let serverURLKey = "orzmusic.serverURL"
    private static let visualizerKey = "orzmusic.visualizerEnabled"

    static var serverURL: String {
        get {
            let stored = UserDefaults.standard.string(forKey: serverURLKey) ?? ""
            return stored.isEmpty ? URLSessionTransport.defaultServerURL : stored
        }
        set {
            UserDefaults.standard.set(newValue, forKey: serverURLKey)
        }
    }

    /// 声场动画默认打开；用户关掉后不装音频 tap。
    static var visualizerEnabled: Bool {
        get {
            let defaults = UserDefaults.standard
            if defaults.object(forKey: visualizerKey) == nil { return true }
            return defaults.bool(forKey: visualizerKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: visualizerKey)
        }
    }
}
