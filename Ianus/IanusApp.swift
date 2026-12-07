import SwiftUI

@main
struct IanusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegato

    var body: some Scene {
        Settings {
            VistaImpostazioni()
                .environmentObject(Servizio.condiviso)
                .environmentObject(Coordinatore.condiviso)
                .frame(width: 560, height: 640)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var finestra: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        Impostazioni.applicaAspetto(Servizio.condiviso.imp.aspetto)
        if Permesso.spostaFuoriDaXcode() { return }  // si riapre da Applicazioni come app normale
        let c = Coordinatore.condiviso
        c.apriFinestra = { [weak self] in self?.mostraFinestra() }
        c.avvia()
        if AX.autorizzato() { mostraFinestra() }  // altrimenti prima il benvenuto con «Autorizza»
    }

    /// Clic sull'icona nel Dock: riapre la finestra.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mostraFinestra()
        return true
    }

    /// Chiudere la finestra non chiude Ianus: continua a proteggerti dalla barra dei menu.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func mostraFinestra() {
        if finestra == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 720),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "IANUS"
            w.isReleasedWhenClosed = false
            w.isRestorable = false   // il testo scritto in Ianus non viene salvato per la riapertura
            w.sharingType = Riservatezza.condivisione    // non compare in registrazioni dello schermo, screenshot di altre app, condivisione schermo
            // chiudendo la finestra si cancella tutto quello che c'era scritto dentro
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                w.contentView = NSHostingView(rootView: FinestraPrincipale()
                    .environmentObject(Servizio.condiviso)
                    .environmentObject(Coordinatore.condiviso))
            }
            w.minSize = NSSize(width: 640, height: 480)
            w.center()
            w.setFrameAutosaveName("IanusFinestraPrincipale")
            w.contentView = NSHostingView(rootView: FinestraPrincipale()
                .environmentObject(Servizio.condiviso)
                .environmentObject(Coordinatore.condiviso))
            finestra = w
        }
        NSApp.activate(ignoringOtherApps: true)
        finestra?.makeKeyAndOrderFront(nil)
    }
}
