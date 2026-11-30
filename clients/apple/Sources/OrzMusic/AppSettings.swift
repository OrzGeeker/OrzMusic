import Foundation

enum AppSettings {
    private static let serverURLKey = "orzmusic.serverURL"

    static var serverURL: String {
        get {
            let stored = UserDefaults.standard.string(forKey: serverURLKey) ?? ""
            return stored.isEmpty ? URLSessionTransport.defaultServerURL : stored
        }
        set {
            UserDefaults.standard.set(newValue, forKey: serverURLKey)
        }
    }
}
