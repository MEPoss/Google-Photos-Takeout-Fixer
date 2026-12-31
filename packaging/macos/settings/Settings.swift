import AppKit
import SwiftUI

// Le impostazioni su Mac, con lo stesso aspetto di Meda. L'app è in Python: questa libreria
// si carica da settings.py, che le passa il controllo degli aggiornamenti di Sparkle.

private let italian = Locale.preferredLanguages.first?.lowercased().hasPrefix("it") ?? false
private func L(_ it: String, _ en: String) -> String { italian ? it : en }

/// L'icona dell'app. Le alternative citano altre app dello stesso autore: i sorgenti stanno in ../icone.
private enum AppIcon: String, CaseIterable, Identifiable {
    case standard = "Takeout Fixer", meda = "Meda", skydeck = "Skydeck", pathfinder = "Pathfinder",
         pantry = "Pantry", lexiGlass = "Lexi Glass"

    static let key = "appIcon"
    static var chosen: AppIcon { AppIcon(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .standard }

    var id: String { rawValue }

    /// Il nome nelle impostazioni. I rawValue non cambiano: danno il nome ai file e alla scelta salvata.
    var name: String { self == .lexiGlass ? "Lexi" : rawValue }

    var image: NSImage {
        if self != .standard, let url = Bundle.main.url(forResource: "icon-\(rawValue)", withExtension: "png"),
           let image = NSImage(contentsOf: url) { return image }
        // Non da NSWorkspace, che dà l'icona scelta una volta scritta sul file.
        return Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage
    }

    /// Nel Dock, nel Finder e ovunque compaia l'app.
    @MainActor func apply() { IconKeeper.shared.use(self == .standard ? nil : rawValue) }
}

/// Ponte verso Sparkle, che è caricato da Python: si legge e si scrive per nome.
private final class Updates: NSObject, ObservableObject {
    static let shared = Updates()

    @Published var available: String?
    private var controller: NSObject?
    private var updater: NSObject?
    private static let watched = ["automaticallyChecksForUpdates", "automaticallyDownloadsUpdates", "canCheckForUpdates"]

    func connect(_ controller: NSObject) {
        guard updater == nil, let updater = controller.value(forKey: "updater") as? NSObject else { return }
        self.controller = controller
        self.updater = updater
        for key in Self.watched { updater.addObserver(self, forKeyPath: key, options: [], context: nil) }
        objectWillChange.send()
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { self.objectWillChange.send() }
    }

    private func flag(_ key: String) -> Bool { updater?.value(forKey: key) as? Bool ?? false }

    var checks: Bool {
        get { flag(Self.watched[0]) }
        set { updater?.setValue(newValue, forKey: Self.watched[0]) }
    }
    var installs: Bool {
        get { flag(Self.watched[1]) }
        set { updater?.setValue(newValue, forKey: Self.watched[1]) }
    }
    var canCheck: Bool { flag(Self.watched[2]) }
    func check() { _ = controller?.perform(NSSelectorFromString("checkForUpdates:"), with: nil) }
}

private enum Pane: CaseIterable, Identifiable {
    case general, about
    var id: Self { self }
    var title: String { self == .general ? L("Generali", "General") : L("Info", "About") }
    var symbol: String { self == .general ? "gearshape" : "info.circle" }
}

/// Una sezione nella barra in alto.
private struct PaneTab: View {
    let pane: Pane
    let isSelected: Bool
    let select: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: select) {
            VStack(spacing: 5) {
                Image(systemName: pane.symbol).font(.system(size: 20)).frame(height: 24)
                Text(pane.title).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(width: 92, height: 58)
            .background(Color.primary.opacity(isSelected ? 0.07 : hover ? 0.04 : 0), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct IconChoice: View {
    let icon: AppIcon
    let isSelected: Bool
    let select: () -> Void
    @State private var image: NSImage?   // letta una volta, non a ogni ridisegno

    var body: some View {
        Button(action: select) {
            VStack(spacing: 4) {
                Image(nsImage: image ?? NSImage()).resizable().frame(width: 58, height: 58)
                Text(icon.name).font(.caption2).lineLimit(1).fixedSize().foregroundStyle(isSelected ? .primary : .secondary)
                Circle().fill(.tint).frame(width: 5, height: 5).opacity(isSelected ? 1 : 0)
            }
            .frame(width: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onAppear { image = icon.image }
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private extension View {
    /// I riquadri di Impostazioni di Sistema esistono da macOS 13.
    @ViewBuilder func groupedForm() -> some View {
        if #available(macOS 13, *) { formStyle(.grouped) } else { padding(20) }
    }
}

private struct SettingsView: View {
    @AppStorage(AppIcon.key) private var icon = AppIcon.standard
    @ObservedObject private var updates = Updates.shared
    @State private var pane = Pane.general

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Pane.allCases) { choice in
                    PaneTab(pane: choice, isSelected: pane == choice) { pane = choice }
                }
            }
            .padding(.vertical, 10)
            Divider()
            // Info è una pagina a sé: un modulo metterebbe in un riquadro icona e nome.
            if pane == .about { about } else { general }
        }
        .frame(width: 480, height: 500, alignment: .top)
    }

    private var general: some View {
        Form {
            if let version = updates.available {
                Section {
                    HStack {
                        Text(L("È disponibile la versione \(version)", "Version \(version) is available"))
                        Spacer()
                        Button(L("Aggiorna…", "Update…")) { updates.check() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            Section {
                HStack(spacing: 6) {
                    ForEach(AppIcon.allCases) { choice in
                        IconChoice(icon: choice, isSelected: icon == choice) {
                            icon = choice
                            choice.apply()
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            } header: {
                Text(L("Icona", "Icon"))
            } footer: {
                Text(L("Si vede nel Dock, nel Finder e in Spotlight.", "Shown in the Dock, the Finder and Spotlight."))
            }
            Section {
                Toggle(L("Cerca aggiornamenti automaticamente", "Check for updates automatically"),
                       isOn: Binding(get: { updates.checks }, set: { updates.checks = $0 }))
                Toggle(L("Installa gli aggiornamenti automaticamente", "Install updates automatically"),
                       isOn: Binding(get: { updates.installs }, set: { updates.installs = $0 }))
                    .disabled(!updates.checks)
            }
        }
        .groupedForm()
        .toggleStyle(.switch)
    }

    private var about: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon.image)
                .resizable().frame(width: 128, height: 128)
                .padding(.top, 20)
            Text("Takeout Fixer").font(.system(size: 30, weight: .bold))
                .padding(.top, 8)
            Text(L("Versione ", "Version ") + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"))
                .font(.system(size: 15)).foregroundStyle(.secondary)
                .padding(.top, 2)
            Button(L("Cerca aggiornamenti…", "Check for Updates…")) { updates.check() }
                .disabled(!updates.canCheck)
                .padding(.top, 12)

            portfolioCard.padding(.top, 24)

            Spacer()
            Label(L("Gratis per sempre", "Free forever"), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(L("Un’app open source per le foto di Google Takeout.", "An open source app for Google Takeout photos."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var portfolioCard: some View {
        Link(destination: URL(string: "https://ugopossenti.com")!) {
            HStack(spacing: 14) {
                if let url = Bundle.main.url(forResource: "portfolio", withExtension: "png"), let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ugo Possenti").font(.system(size: 14, weight: .medium))
                    Text(L("Takeout Fixer è un progetto di Ugo Possenti", "Takeout Fixer is a project by Ugo Possenti"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
            }
            .padding(14)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Quello che vede Python. Tutto sul main thread.
@objc(TakeoutSettings) final class TakeoutSettings: NSObject {
    private static var window: NSWindow?

    @MainActor @objc static func applyIcon() { AppIcon.chosen.apply() }
    @objc static func connect(_ controller: NSObject) { Updates.shared.connect(controller) }
    @objc static func setAvailable(_ version: String?) { Updates.shared.available = version }

    @objc static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = L("Impostazioni", "Settings")
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
