// MSolitaireApp.swift — 앱 진입점·메뉴·단축키.

import SwiftUI
import AppKit
import MSolitaireKit

@main
struct MSolitaireApp: App {
    @StateObject private var controller: GameController
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
        let args = CommandLine.arguments
        if args.contains("--selftest") {
            let code = MainActor.assumeIsolated { SelfTest.run() }
            exit(code)
        }
        if let index = args.firstIndex(of: "--shots") {
            let dir = index + 1 < args.count ? args[index + 1] : NSTemporaryDirectory()
            let code = MainActor.assumeIsolated { SelfTest.shots(dir) }
            exit(code)
        }
        if args.contains("--bench") {
            let code = MainActor.assumeIsolated { SelfTest.bench() }
            exit(code)
        }
        if args.contains("--audit-collections") || args.contains("--audit-probe")
            || args.contains("--audit-puzzles") || args.contains("--audit-goals")
            || args.contains("--audit-verified")
            || args.contains("--regenerate-verified")
            || args.contains("--solve-one") || args.contains("--print-deal")
            || args.contains("--scan") || args.contains("--layout-scan")
            || args.contains("--list-challenges") {
            exit(CollectionAudit.run(args))
        }
        _controller = StateObject(wrappedValue: GameController())
    }

    var body: some Scene {
        WindowGroup(L("app.title")) {
            RootView(controller: controller)
                .onAppear { appDelegate.controller = controller }
        }
        .defaultSize(width: Metrics.windowW, height: Metrics.windowH)
        .windowResizability(.contentMinSize)
        .commands { GameCommands(controller: controller) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var controller: GameController?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.saveNow()
    }
}

struct GameCommands: Commands {
    @ObservedObject var controller: GameController

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(L("menu.new")) { controller.requestNewGame() }
                .keyboardShortcut(GameShortcuts.newGame.swiftUIShortcut)
        }

        CommandGroup(replacing: .undoRedo) {
            Button(L("menu.undo")) { controller.undo() }
                .keyboardShortcut(GameShortcuts.undo.swiftUIShortcut)
                .disabled(!controller.canUndo)
            Button(L("menu.redo")) { controller.redo() }
                .keyboardShortcut(GameShortcuts.redo.swiftUIShortcut)
                .disabled(!controller.canRedo)
        }

        CommandMenu(L("menu.game")) {
            Button(L("menu.restart")) { controller.requestRestart() }
                .keyboardShortcut(GameShortcuts.restart.swiftUIShortcut)

            Button(L("menu.hint")) { controller.showHint() }
                .keyboardShortcut(GameShortcuts.hint.swiftUIShortcut)
                .disabled(controller.status != .playing)

            Button(L("menu.autoFinish")) { controller.requestAutoFinish() }
                .keyboardShortcut(GameShortcuts.autoFinish.swiftUIShortcut)
                .disabled(!controller.canRequestAutoFinish)

            Divider()

            ForEach(Array(GameKind.allCases.enumerated()), id: \.element) { index, kind in
                Button("\(L(kind.titleKey)) · \(L(DifficultyScale.titleKey(controller.difficultyTier(for: kind))))") {
                    controller.requestNewGame(kind: kind)
                }
                .keyboardShortcut(GameShortcuts.switchGameShortcut(at: index).swiftUIShortcut)
            }

            if controller.difficultyVariants.count > 1 {
                Menu(L("menu.difficulty")) {
                    ForEach(controller.difficultyVariants) { variant in
                        Button {
                            controller.requestNewGame(kind: variant.kind, options: variant.options)
                        } label: {
                            let title = "\(L(variant.titleKey)) · \(L(DifficultyScale.titleKey(variant.tier)))"
                            Text(controller.isCurrentVariant(variant) ? "✓ \(title)" : title)
                        }
                    }
                }
            }

            Divider()

            Button(L("menu.stats")) { controller.showStats = true }
                .keyboardShortcut(GameShortcuts.stats.swiftUIShortcut)
            Button(L("menu.daily")) { controller.showDaily = true }
                .keyboardShortcut(GameShortcuts.daily.swiftUIShortcut)
            Button(L("menu.starclub")) { controller.showStarClub = true }
                .keyboardShortcut(GameShortcuts.starClub.swiftUIShortcut)
            Button(L("menu.collections")) { controller.showCollections = true }
                .keyboardShortcut(GameShortcuts.collections.swiftUIShortcut)
            Button(L("menu.adventure")) { controller.openAdventure() }
                .keyboardShortcut(GameShortcuts.adventure.swiftUIShortcut)
            Button(L("menu.settings")) { controller.showSettings = true }
                .keyboardShortcut(GameShortcuts.settings.swiftUIShortcut)
            Button(L("menu.help")) { controller.showHelp = true }
        }
    }
}

private extension GameShortcut {
    var swiftUIShortcut: KeyboardShortcut {
        var result: EventModifiers = []
        if modifiers.contains(.command) { result.insert(.command) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.control) { result.insert(.control) }
        return KeyboardShortcut(KeyEquivalent(key), modifiers: result)
    }
}
