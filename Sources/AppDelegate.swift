import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = CameraViewController()
        w.tintColor = Theme.pink
        w.overrideUserInterfaceStyle = .dark
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

enum Theme {
    static let back = UIColor(red: 0.036, green: 0.125, blue: 0.13, alpha: 1)
    static let panel = UIColor(red: 0.06, green: 0.185, blue: 0.19, alpha: 1)
    static let ink = UIColor(red: 0.97, green: 0.93, blue: 0.85, alpha: 1)
    static let pink = UIColor(red: 0.94, green: 0.65, blue: 0.87, alpha: 1)
}
