import AppKit
import CoreImage

/// Shows the chosen icon everywhere, not only in the Dock while the app runs: it is also written on the app's
/// file, as Get Info does. macOS restyles only the main icon, so this follows Settings › Appearance (light,
/// dark, clear, tinted) and writes it again. The same file is in Skydeck, Meda, Pathfinder and Takeout Fixer.
///
/// The code signature stays valid for macOS and for updates; only `codesign --strict` complains, so an app
/// is never released from a copy that has an icon on it. An update replaces the app: the next launch puts it back.
@MainActor final class IconKeeper: NSObject {
    static let shared = IconKeeper()

    private static let styleKeys = ["AppleIconAppearanceTheme", "AppleIconAppearanceTintColor",
                                    "AppleIconAppearanceCustomTintColor", "AppleInterfaceStyle", "AppleAccentColor"]
    private static let markKey = "iconOnDisk"
    private let defaults = UserDefaults.standard
    private var name: String?
    private var shown: String?
    private var observing = false

    /// `name` is the resource, "icon-<name>.png"; nil is the app's own icon, which macOS styles by itself.
    func use(_ name: String?) {
        self.name = name
        if !observing {
            observing = true
            for key in Self.styleKeys { defaults.addObserver(self, forKeyPath: key, context: nil) }
            NotificationCenter.default.addObserver(self, selector: #selector(styleChanged),
                                                   name: NSApplication.didBecomeActiveNotification, object: nil)
        }
        refresh()
    }

    nonisolated override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                           change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        // Several of these change together: one refresh for all.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSObject.cancelPreviousPerformRequests(withTarget: IconKeeper.shared, selector: #selector(IconKeeper.styleChanged), object: nil)
                IconKeeper.shared.perform(#selector(IconKeeper.styleChanged), with: nil, afterDelay: 0.3)
            }
        }
    }

    @objc private func styleChanged() { refresh() }

    private func refresh() {
        let path = Bundle.main.bundlePath
        let onDisk = FileManager.default.fileExists(atPath: path + "/Icon\r")
        guard let name else {
            // Only what this class wrote: an icon pasted in Get Info stays.
            if defaults.string(forKey: Self.markKey) != nil {
                if onDisk { NSWorkspace.shared.setIcon(nil, forFile: path, options: []) }
                defaults.removeObject(forKey: Self.markKey)
            }
            if shown != nil { NSApp.applicationIconImage = nil }
            shown = nil
            return
        }
        let style = Style(defaults)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let mark = "\(name)|\(style.id)|\(version)"
        let written = onDisk && defaults.string(forKey: Self.markKey) == mark
        if shown == mark, written { return }
        guard let image = style.image(name) else { return }
        if shown != mark {
            NSApp.applicationIconImage = image
            shown = mark
        }
        // False where the app can't be changed, such as in a disk image: the Dock still shows the icon while it runs.
        if !written, path.hasSuffix(".app"), NSWorkspace.shared.setIcon(image, forFile: path, options: []) {
            defaults.set(mark, forKey: Self.markKey)
        }
    }

    /// The icon style of Settings › Appearance.
    private struct Style {
        var suffix = ""
        var tint: NSColor?
        var dark = false

        init(_ defaults: UserDefaults) {
            guard let theme = defaults.string(forKey: "AppleIconAppearanceTheme") else { return }   // never touched: light
            dark = theme.hasSuffix("Dark")
                || theme.hasSuffix("Automatic") && defaults.string(forKey: "AppleInterfaceStyle") == "Dark"
            if theme.hasPrefix("Regular") {
                suffix = dark ? "-dark" : ""
            } else {
                suffix = dark ? "-clear-dark" : "-clear-light"
                if theme.hasPrefix("Tinted") { tint = Self.tint(defaults) }
            }
        }

        var id: String { suffix + (tint.map { String(format: " %.3f %.3f %.3f", $0.redComponent, $0.greenComponent, $0.blueComponent) } ?? "") }

        private static func tint(_ defaults: UserDefaults) -> NSColor {
            let named: [String: NSColor] = ["red": .systemRed, "orange": .systemOrange, "yellow": .systemYellow,
                                            "green": .systemGreen, "blue": .systemBlue, "purple": .systemPurple,
                                            "pink": .systemPink, "graphite": .systemGray]
            var color = NSColor.controlAccentColor
            let choice = defaults.string(forKey: "AppleIconAppearanceTintColor")?.lowercased() ?? ""
            if let known = named[choice] {
                color = known
            } else if choice == "other", let custom = defaults.string(forKey: "AppleIconAppearanceCustomTintColor") {
                let parts = custom.split(separator: " ").compactMap { Double($0) }
                if parts.count >= 3 { color = NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1) }
            }
            return color.usingColorSpace(.sRGB) ?? .gray
        }

        /// Icons with no variants, such as the Launchpad ones, stay as they are.
        func image(_ name: String) -> NSImage? {
            let plain = Bundle.main.url(forResource: "icon-\(name)", withExtension: "png")
            guard !suffix.isEmpty, let url = Bundle.main.url(forResource: "icon-\(name)\(suffix)", withExtension: "heic") else {
                return plain.flatMap { NSImage(contentsOf: $0) }
            }
            guard let tint, let gray = CIImage(contentsOf: url) else { return NSImage(contentsOf: url) }
            // The clear icon is gray. Dark: from near black to the tint. Light: the tint in place of the plate's gray, up to white.
            func line(_ c: CGFloat) -> (slope: CGFloat, start: CGFloat) { dark ? (c - 0.1, 0.1) : (2 - 2 * c, 2 * c - 1) }
            let r = line(tint.redComponent), g = line(tint.greenComponent), b = line(tint.blueComponent)
            let colored = gray.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: r.slope, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: g.slope, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: b.slope, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: r.start, y: g.start, z: b.start, w: 0)
            ]).applyingFilter("CIColorClamp")
            guard let flat = CIContext(options: [.workingColorSpace: NSNull()]).createCGImage(colored, from: gray.extent) else { return NSImage(contentsOf: url) }
            return NSImage(cgImage: flat, size: NSSize(width: 512, height: 512))
        }
    }
}
