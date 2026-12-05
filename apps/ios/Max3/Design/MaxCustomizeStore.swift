import Observation
import SwiftUI

/// Applies Customize > Text Size without changing the view tree's shape (so a
/// change never resets screen state); "System" passes the system size through.
struct M3TextSizeModifier: ViewModifier {
  let size: MaxTextSize
  @Environment(\.dynamicTypeSize) private var systemSize

  func body(content: Content) -> some View {
    content.environment(\.dynamicTypeSize, size.dynamicTypeSize ?? systemSize)
  }
}

/// The accent families from tokens.json `max.accents`.
enum MaxAccent: String, CaseIterable, Identifiable, Sendable {
  case lavender, maxYellow, blue, pink, purple, green, orange, teal, graphite

  var id: String { rawValue }

  var color: Color {
    switch self {
    case .lavender: MaxTokens.dynamic(light: 0x7B5CF0, dark: 0xC6A4F8)
    case .maxYellow: MaxTokens.dynamic(light: 0xE8A800, dark: 0xFEC104)
    case .blue: MaxTokens.dynamic(light: 0x007AFF, dark: 0x0A84FF)
    case .pink: MaxTokens.dynamic(light: 0xFF2D55, dark: 0xFF375F)
    case .purple: MaxTokens.dynamic(light: 0xAF52DE, dark: 0xBF5AF2)
    case .green: MaxTokens.dynamic(light: 0x34C759, dark: 0x30D158)
    case .orange: MaxTokens.dynamic(light: 0xFF9500, dark: 0xFF9F0A)
    case .teal: MaxTokens.dynamic(light: 0x30B0C7, dark: 0x40C8E0)
    case .graphite: MaxTokens.dynamic(light: 0x5B5B60, dark: 0x98989D)
    }
  }

  /// Text drawn on a filled accent button.
  var onAccent: Color {
    switch self {
    case .maxYellow: MaxTokens.Brand.ink
    // light lavender in dark mode carries dark text; the deeper violet in light mode white
    case .lavender: MaxTokens.dynamic(light: 0xFFFFFF, dark: 0x15121D)
    default: .white
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .lavender: "max3.accent.lavender"
    case .maxYellow: "max3.accent.maxYellow"
    case .blue: "max3.accent.blue"
    case .pink: "max3.accent.pink"
    case .purple: "max3.accent.purple"
    case .green: "max3.accent.green"
    case .orange: "max3.accent.orange"
    case .teal: "max3.accent.teal"
    case .graphite: "max3.accent.graphite"
    }
  }
}

enum MaxAppearance: String, CaseIterable, Identifiable, Sendable {
  case auto, light, dark

  var id: String { rawValue }

  var colorScheme: ColorScheme? {
    switch self {
    case .auto: nil
    case .light: .light
    case .dark: .dark
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .auto: "max3.appearance.auto"
    case .light: "max3.appearance.light"
    case .dark: "max3.appearance.dark"
    }
  }

  var symbol: String {
    switch self {
    case .auto: "circle.lefthalf.filled"
    case .light: "sun.max"
    case .dark: "moon"
    }
  }
}

enum MaxGlassIntensity: String, CaseIterable, Identifiable, Sendable {
  case clear, regular, tinted, solid

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .clear: "max3.glass.clear"
    case .regular: "max3.glass.regular"
    case .tinted: "max3.glass.tinted"
    case .solid: "max3.glass.solid"
    }
  }
}

enum MaxDensity: String, CaseIterable, Identifiable, Sendable {
  case compact, regular, airy

  var id: String { rawValue }

  /// Multiplier for paddings and grid gaps.
  var scale: CGFloat {
    switch self {
    case .compact: 0.8
    case .regular: 1
    case .airy: 1.2
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .compact: "max3.density.compact"
    case .regular: "max3.density.regular"
    case .airy: "max3.density.airy"
    }
  }
}

enum MaxTextSize: String, CaseIterable, Identifiable, Sendable {
  case system, small, medium, large, extraLarge

  var id: String { rawValue }

  var dynamicTypeSize: DynamicTypeSize? {
    switch self {
    case .system: nil
    case .small: .small
    case .medium: .large
    case .large: .xLarge
    case .extraLarge: .xxLarge
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .system: "max3.textSize.system"
    case .small: "max3.textSize.small"
    case .medium: "max3.textSize.medium"
    case .large: "max3.textSize.large"
    case .extraLarge: "max3.textSize.extraLarge"
    }
  }
}

enum MaxMotionPreference: String, CaseIterable, Identifiable, Sendable {
  case full, reduced

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .full: "max3.motion.full"
    case .reduced: "max3.motion.reduced"
    }
  }
}

/// Everything the owner can tune in Settings > Appearance (Customize). Persisted
/// in UserDefaults under `max3.customize.*` (the same keys `@AppStorage` reads),
/// local to the device. The whole Max 3 shell reads accent and tint from here.
@MainActor
@Observable
final class MaxCustomizeStore {
  private enum Key {
    static let accent = "max3.customize.accent"
    static let appearance = "max3.customize.appearance"
    static let glass = "max3.customize.glass"
    static let density = "max3.customize.density"
    static let textSize = "max3.customize.textSize"
    static let motion = "max3.customize.motion"
    static let tabOrder = "max3.customize.tabOrder"
    static let hiddenTabs = "max3.customize.hiddenTabs"
    static let appIcon = "max3.customize.appIcon"
  }

  @ObservationIgnored private let defaults: UserDefaults

  var accent: MaxAccent { didSet { defaults.set(accent.rawValue, forKey: Key.accent) } }
  var appearance: MaxAppearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
  var glass: MaxGlassIntensity { didSet { defaults.set(glass.rawValue, forKey: Key.glass) } }
  var density: MaxDensity { didSet { defaults.set(density.rawValue, forKey: Key.density) } }
  var textSize: MaxTextSize { didSet { defaults.set(textSize.rawValue, forKey: Key.textSize) } }
  var motion: MaxMotionPreference { didSet { defaults.set(motion.rawValue, forKey: Key.motion) } }
  var tabOrder: [MaxPlace] {
    didSet { defaults.set(tabOrder.map(\.rawValue), forKey: Key.tabOrder) }
  }
  var hiddenTabs: Set<MaxPlace> {
    didSet { defaults.set(hiddenTabs.map(\.rawValue), forKey: Key.hiddenTabs) }
  }
  /// The alternate icon name, nil for the primary icon.
  var appIcon: String? { didSet { defaults.set(appIcon, forKey: Key.appIcon) } }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    accent = MaxAccent(rawValue: defaults.string(forKey: Key.accent) ?? "") ?? .lavender
    appearance = MaxAppearance(rawValue: defaults.string(forKey: Key.appearance) ?? "") ?? .auto
    glass = MaxGlassIntensity(rawValue: defaults.string(forKey: Key.glass) ?? "") ?? .regular
    density = MaxDensity(rawValue: defaults.string(forKey: Key.density) ?? "") ?? .regular
    textSize = MaxTextSize(rawValue: defaults.string(forKey: Key.textSize) ?? "") ?? .system
    motion = MaxMotionPreference(rawValue: defaults.string(forKey: Key.motion) ?? "") ?? .full
    let storedOrder = (defaults.stringArray(forKey: Key.tabOrder) ?? []).compactMap(MaxPlace.init(rawValue:))
    tabOrder = MaxCustomizeStore.normalizedOrder(storedOrder)
    hiddenTabs = Set((defaults.stringArray(forKey: Key.hiddenTabs) ?? []).compactMap(MaxPlace.init(rawValue:)))
    appIcon = defaults.string(forKey: Key.appIcon)
  }

  var accentColor: Color { accent.color }

  /// The places shown in the tab bar / sidebar, in the owner's order. Home can
  /// never be hidden so there is always somewhere to land.
  var visiblePlaces: [MaxPlace] {
    tabOrder.filter { $0 == .home || !hiddenTabs.contains($0) }
  }

  func isVisible(_ place: MaxPlace) -> Bool {
    place == .home || !hiddenTabs.contains(place)
  }

  func setVisible(_ place: MaxPlace, _ visible: Bool) {
    guard place != .home else { return }
    if visible { hiddenTabs.remove(place) } else { hiddenTabs.insert(place) }
  }

  func moveTabs(from source: IndexSet, to destination: Int) {
    tabOrder.move(fromOffsets: source, toOffset: destination)
  }

  func resetTabs() {
    tabOrder = MaxPlace.defaultOrder
    hiddenTabs = []
  }

  func resetAll() {
    accent = .lavender
    appearance = .auto
    glass = .regular
    density = .regular
    textSize = .system
    motion = .full
    resetTabs()
  }

  /// Animation helper: springs when motion is on, a plain fade of the same
  /// length when the owner (or the system) asked for reduced motion.
  func animation(_ animation: Animation, reduceMotion: Bool) -> Animation {
    (motion == .reduced || reduceMotion) ? .easeInOut(duration: 0.2) : animation
  }

  private static func normalizedOrder(_ stored: [MaxPlace]) -> [MaxPlace] {
    var result: [MaxPlace] = []
    for place in stored where !result.contains(place) { result.append(place) }
    for place in MaxPlace.defaultOrder where !result.contains(place) { result.append(place) }
    return result
  }
}
