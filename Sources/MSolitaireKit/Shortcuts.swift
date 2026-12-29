// Shortcuts.swift — 메뉴 키보드 단축키의 단일 정의(창 없이 검증 가능).

import Foundation

public enum ShortcutAction: String, CaseIterable, Sendable {
    case newGame
    case restart
    case undo
    case redo
    case hint
    case autoFinish
    case stats
    case daily
    case starClub
    case collections
    case adventure
    case settings
    case switchGame
}

public struct GameShortcut: Equatable, Hashable, Sendable {
    public enum Modifier: String, Hashable, Sendable {
        case command
        case shift
        case option
        case control
    }

    public let action: ShortcutAction
    public let key: Character
    public let modifiers: Set<Modifier>

    public init(action: ShortcutAction, key: Character, modifiers: Set<Modifier>) {
        self.action = action
        self.key = key
        self.modifiers = modifiers
    }

    /// 메뉴 표시·검사용 문자열(예: `⇧⌘H`).
    public var display: String {
        var result = ""
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        result.append(String(key).uppercased())
        return result
    }
}

public enum GameShortcuts {
    public static let newGame = GameShortcut(action: .newGame, key: "n", modifiers: [.command])
    public static let restart = GameShortcut(action: .restart, key: "r", modifiers: [.command])
    public static let undo = GameShortcut(action: .undo, key: "z", modifiers: [.command])
    public static let redo = GameShortcut(action: .redo, key: "z", modifiers: [.command, .shift])
    public static let hint = GameShortcut(action: .hint, key: "h", modifiers: [.command, .shift])
    public static let autoFinish = GameShortcut(action: .autoFinish, key: "f",
                                                modifiers: [.command, .shift])
    public static let stats = GameShortcut(action: .stats, key: "t", modifiers: [.command])
    public static let daily = GameShortcut(action: .daily, key: "d", modifiers: [.command])
    public static let starClub = GameShortcut(action: .starClub, key: "s",
                                              modifiers: [.command, .shift])
    public static let collections = GameShortcut(action: .collections, key: "c",
                                                 modifiers: [.command, .shift])
    public static let adventure = GameShortcut(action: .adventure, key: "j", modifiers: [.command])
    public static let settings = GameShortcut(action: .settings, key: ",", modifiers: [.command])

    public static let menu: [GameShortcut] = [
        newGame, restart, undo, redo, hint, autoFinish,
        stats, daily, starClub, collections, adventure, settings,
    ]

    /// ⌘1–⌘6 게임 전환.
    public static let switchGameShortcuts: [GameShortcut] = (0..<6).map { index in
        GameShortcut(action: .switchGame,
                     key: Character(String(index + 1)),
                     modifiers: [.command])
    }

    public static var all: [GameShortcut] { menu + switchGameShortcuts }

    public static func switchGameShortcut(at index: Int) -> GameShortcut {
        switchGameShortcuts[min(max(index, 0), switchGameShortcuts.count - 1)]
    }

    public static func shortcut(for action: ShortcutAction) -> GameShortcut? {
        all.first { $0.action == action }
    }
}
