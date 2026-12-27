import AppKit
let mode = CommandLine.arguments.last!
let d = UserDefaults.standard
switch mode {
case "volatile":
    var a = d.volatileDomain(forName: UserDefaults.argumentDomain); a["AppleKeyboardUIMode"] = 2
    d.setVolatileDomain(a, forName: UserDefaults.argumentDomain)
case "standard": d.set(2, forKey: "AppleKeyboardUIMode")
case "register": d.register(defaults: ["AppleKeyboardUIMode": 2])
default: break
}
let app = NSApplication.shared
print(mode, "before NSApp:", app.isFullKeyboardAccessEnabled)
if mode == "late" { d.set(2, forKey: "AppleKeyboardUIMode"); print("late, straight after:", app.isFullKeyboardAccessEnabled)
  DistributedNotificationCenter.default().postNotificationName(.init("com.apple.KeyboardUIModeDidChange"), object: nil, userInfo: nil, deliverImmediately: true)
  RunLoop.main.run(until: Date().addingTimeInterval(1)); print("late, after notification:", app.isFullKeyboardAccessEnabled) }
d.removeObject(forKey: "AppleKeyboardUIMode")
