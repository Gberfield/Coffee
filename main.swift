// Coffee: a menu bar switch between "awake" (a coffee cup, sleep blocked) and
// "normal" (zzz, the Mac may sleep).
//
// Awake mode holds a PreventUserIdleSystemSleep power assertion, the same thing
// `caffeinate -i` does. It needs no privileges and ends when the app quits.
// "Stay awake with lid closed" additionally sets `pmset -a disablesleep 1`,
// which is the only setting that survives closing the lid. That one needs root
// (passwordless via install-sudoers.sh, otherwise the macOS admin prompt) and
// persists after the app quits, so the live pmset value always wins over the
// app's saved state.

import AppKit
import IOKit.pwr_mgt

// MARK: - Power

enum Power {
    static let pmset = "/usr/bin/pmset"

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, "\(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Live `SleepDisabled` from pmset; nil when pmset can't be read.
    static func sleepDisabled() -> Bool? {
        let r = run(pmset, ["-g"])
        guard r.status == 0 else { return nil }
        for line in r.out.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "SleepDisabled" { return parts[1] == "1" }
        }
        return false
    }

    /// True when sudoers lets this user run the pmset toggle without a password.
    static func passwordless() -> Bool {
        run("/usr/bin/sudo", ["-n", "-l", pmset, "-a", "disablesleep", "1"]).status == 0
    }

    /// Returns nil on success, otherwise an error message.
    static func setSleepDisabled(_ on: Bool) -> String? {
        let v = on ? "1" : "0"
        if run("/usr/bin/sudo", ["-n", pmset, "-a", "disablesleep", v]).status == 0 { return nil }
        let src = "do shell script \"\(pmset) -a disablesleep \(v)\" with administrator privileges"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { return (err[NSAppleScript.errorMessage] as? String) ?? "cancelled" }
        return nil
    }
}

final class Assertion {
    private var id: IOPMAssertionID = 0
    var held: Bool { id != 0 }

    func set(_ on: Bool) {
        if on, id == 0 {
            var newID: IOPMAssertionID = 0
            let r = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Coffee: awake mode" as CFString, &newID)
            if r == kIOReturnSuccess { id = newID }
        } else if !on, id != 0 {
            IOPMAssertionRelease(id)
            id = 0
        }
    }
}

// MARK: - Icons

enum Icon {
    case awake, awakeLid, normal

    var symbol: String {
        switch self {
        case .awake: return "cup.and.saucer.fill"
        case .awakeLid: return "cup.and.heat.waves.fill"
        case .normal: return "zzz"
        }
    }
    var fallback: String { self == .normal ? "zZ" : "☕" }
    var tip: String {
        switch self {
        case .awake: return "Coffee: awake, idle sleep blocked (closing the lid still sleeps)"
        case .awakeLid: return "Coffee: awake, sleep off even with the lid closed"
        case .normal: return "Coffee: normal, the Mac can sleep"
        }
    }

    func image(pointSize: CGFloat) -> NSImage? {
        NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular))
    }
}

// MARK: - App

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let defaults = UserDefaults.standard
    let assertion = Assertion()
    var item: NSStatusItem!
    var awake = true
    var lidClosed = false
    var actualSD: Bool?
    var lastError: String?
    var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        let sd = Power.sleepDisabled()
        actualSD = sd
        if defaults.object(forKey: "awake") == nil {
            awake = true            // first run: keep today's no-sleep behaviour
            lidClosed = sd ?? false
        } else {
            awake = defaults.bool(forKey: "awake")
            lidClosed = defaults.bool(forKey: "lidClosed")
        }
        if sd == true { awake = true; lidClosed = true }   // live state wins
        apply()

        timer = Timer.scheduledTimer(timeInterval: 5, target: self, selector: #selector(poll),
                                     userInfo: nil, repeats: true)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(poll), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func save() {
        defaults.set(awake, forKey: "awake")
        defaults.set(lidClosed, forKey: "lidClosed")
    }

    /// Make the system match (awake, lidClosed); fall back to the truth on failure.
    func apply() {
        let want = awake && lidClosed
        let have = Power.sleepDisabled()
        if have != want {
            if let e = Power.setSleepDisabled(want) {
                lastError = "Couldn't turn lid-closed no-sleep \(want ? "on" : "off"): \(e)"
                if want { lidClosed = false } else if have == true { awake = true; lidClosed = true }
            } else {
                lastError = nil
            }
        }
        actualSD = Power.sleepDisabled()
        assertion.set(awake)
        save()
        refresh()
    }

    /// Pick up pmset changes made outside the app.
    @objc func poll() {
        guard let sd = Power.sleepDisabled(), sd != actualSD else { return }
        actualSD = sd
        if sd, !(awake && lidClosed) { awake = true; lidClosed = true }
        else if !sd, awake && lidClosed { lidClosed = false }
        assertion.set(awake)
        save()
        refresh()
    }

    var icon: Icon { !awake ? .normal : (actualSD == true ? .awakeLid : .awake) }

    func refresh() {
        guard let button = item.button else { return }
        let i = icon
        if let img = i.image(pointSize: 14) {
            img.isTemplate = true
            button.image = img
            button.title = ""
        } else {
            button.image = nil
            button.title = i.fallback
        }
        button.toolTip = i.tip
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        poll()
        menu.removeAllItems()

        func info(_ title: String) {
            let m = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            m.isEnabled = false
            menu.addItem(m)
        }
        func action(_ title: String, _ sel: Selector) -> NSMenuItem {
            let m = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            m.target = self
            menu.addItem(m)
            return m
        }

        info(awake ? "☕  Awake: sleep is blocked" : "💤  Normal: the Mac can sleep")
        if awake { info(actualSD == true ? "Lid closed: stays awake" : "Lid closed: sleeps") }
        if let lastError { info(lastError) }
        menu.addItem(.separator())

        _ = action(awake ? "Switch to Normal (allow sleep)" : "Switch to Awake (block sleep)",
                   #selector(toggleAwake))
        let lid = action("Stay awake with lid closed", #selector(toggleLid))
        lid.state = (awake && lidClosed) ? .on : .off
        if !Power.passwordless() {
            lid.toolTip = "Asks for an admin password on each change. Run install-sudoers.sh once to skip it."
        }
        menu.addItem(.separator())
        _ = action("Quit Coffee (starts again at login)", #selector(quit))
    }

    @objc func toggleAwake() {
        awake.toggle()
        apply()
    }

    @objc func toggleLid() {
        if awake && lidClosed { lidClosed = false } else { awake = true; lidClosed = true }
        apply()
    }

    @objc func quit() {
        if Power.sleepDisabled() == true {
            let a = NSAlert()
            a.messageText = "Lid-closed no-sleep is still on"
            a.informativeText = "pmset disablesleep stays set after Coffee quits, so the Mac won't sleep at all until it's turned off. Turn it off first?"
            a.addButton(withTitle: "Turn Off and Quit")
            a.addButton(withTitle: "Leave On and Quit")
            a.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            switch a.runModal() {
            case .alertFirstButtonReturn:
                if let e = Power.setSleepDisabled(false) {
                    lastError = "Couldn't turn lid-closed no-sleep off: \(e)"
                    return
                }
            case .alertSecondButtonReturn:
                break
            default:
                return
            }
        }
        NSApp.terminate(nil)
    }
}

// MARK: - Command line helpers (for checking without the UI)

func printStatus() {
    let sd = Power.sleepDisabled().map { $0 ? "1" : "0" } ?? "unknown"
    print("SleepDisabled: \(sd)")
    print("Passwordless pmset toggle: \(Power.passwordless() ? "yes" : "no")")
    for i in [Icon.awake, .awakeLid, .normal] {
        print("Symbol \(i.symbol): \(i.image(pointSize: 14) == nil ? "missing" : "ok")")
    }
}

func renderIcons(to path: String) {
    let icons: [Icon] = [.awake, .awakeLid, .normal]
    let cell = NSSize(width: 120, height: 96)
    let w = Int(cell.width) * icons.count, h = Int(cell.height)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0) else { return }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()
    for (n, i) in icons.enumerated() {
        guard let img = i.image(pointSize: 44) else { continue }
        let s = img.size
        let x = CGFloat(n) * cell.width + (cell.width - s.width) / 2
        img.draw(in: NSRect(x: x, y: (cell.height - s.height) / 2, width: s.width, height: s.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    print(path)
}

let args = CommandLine.arguments
if args.contains("--status") {
    printStatus()
    exit(0)
}
if let i = args.firstIndex(of: "--render-icons"), i + 1 < args.count {
    renderIcons(to: args[i + 1])
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
