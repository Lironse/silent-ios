import UIKit

/// Opens another app while Silent is behind one. `UIApplication.open` is refused there; this private call is not (seen in
/// the iOS 26.5 simulator, with the pill's window up). Fine for a sideloaded app, never for the App Store.
enum AppOpener {
    static func open(_ app: AppTarget) -> Bool {
        guard let id = app.bundleID ?? AppCommands.bundles[app.name],
              let type = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              let space = type.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject else { return false }
        let call = NSSelectorFromString("openApplicationWithBundleID:")
        guard space.responds(to: call) else { Log.add("no private way to open apps on this iOS"); return false }
        typealias Open = @convention(c) (NSObject, Selector, NSString) -> Bool
        let ok = unsafeBitCast(space.method(for: call), to: Open.self)(space, call, id as NSString)
        Log.add("opened \(app.name) by itself: \(ok)")
        return ok
    }
}
