import SwiftUI
import Observation

enum DesignModeValue: String, CaseIterable, Codable, Identifiable {
    case legacy = "LEGACY"
    case grafito = "GRAFITO"
    case liquidGlass = "LIQUID_GLASS"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .legacy: return "Liquid Obsidian"
        case .grafito: return "Grafito"
        case .liquidGlass: return "Liquid Glass (iOS)"
        }
    }

    var subtitle: String {
        switch self {
        case .legacy: return "El diseño original: vidrio, degradados y neón"
        case .grafito: return "Superficies tonales sobrias, sin bordes"
        case .liquidGlass: return "Cristal tallado Apple HIG, brillos especulares y profundidad"
        }
    }
}

enum ThemeVariant: String, CaseIterable, Codable, Identifiable {
    case emerald = "EMERALD"
    case cyan = "CYAN"
    case violet = "VIOLET"
    case crimson = "CRIMSON"
    case amber = "AMBER"
    case rose = "ROSE"
    case blue = "BLUE"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .emerald: return "Esmeralda"
        case .cyan: return "Cian"
        case .violet: return "Violeta"
        case .crimson: return "Carmesí"
        case .amber: return "Ámbar"
        case .rose: return "Rosa"
        case .blue: return "Azul"
        }
    }
}

enum BackgroundTheme: String, CaseIterable, Codable, Identifiable {
    case obsidian = "OBSIDIAN"
    case midnight = "MIDNIGHT"
    case pitch = "PITCH"

    var id: String { rawValue }
}

@Observable
final class DesignThemeManager {
    static let shared = DesignThemeManager()

    var current: DesignModeValue = .liquidGlass
    var variant: ThemeVariant = .emerald
    var bgTheme: BackgroundTheme = .obsidian

    var isLiquidGlass: Bool { current == .liquidGlass }
    var isLegacy: Bool { current == .legacy }
    var isGrafito: Bool { current == .grafito }
    var grafito: Bool { current != .legacy }

    func triMode<T>(_ liquidGlass: T, _ grafito: T, _ legacy: T) -> T {
        switch current {
        case .liquidGlass: return liquidGlass
        case .grafito: return grafito
        case .legacy: return legacy
        }
    }

    func ink<T>(_ grafito: T, _ legacy: T) -> T {
        current == .legacy ? legacy : grafito
    }

    func glass<T>(_ liquidGlass: T, _ other: T) -> T {
        current == .liquidGlass ? liquidGlass : other
    }
}
