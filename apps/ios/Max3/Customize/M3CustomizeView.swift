import SwiftUI
import UIKit

/// Settings > Appearance: accent, appearance, glass, density, text size,
/// motion, tab order and visibility, app icon, language, with a live preview.
struct M3CustomizeView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(MaxHomeLayoutStore.self) private var layout
  @State private var editMode: EditMode = .inactive

  var body: some View {
    @Bindable var customize = customize
    List {
      Section {
        M3CustomizePreview()
          .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
          .listRowBackground(Color.clear)
      }

      Section {
        accentPicker
      } header: {
        Text("max3.customize.accent")
      }

      Section {
        M3SegmentedLens(options: MaxAppearance.allCases, selection: $customize.appearance,
                        title: { $0.titleKey }, symbol: { $0.symbol })
          .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
        M3SegmentedLens(options: MaxGlassIntensity.allCases, selection: $customize.glass,
                        title: { $0.titleKey })
          .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
      } header: {
        Text("max3.customize.appearanceAndGlass")
      }

      Section {
        M3SegmentedLens(options: MaxDensity.allCases, selection: $customize.density, title: { $0.titleKey })
          .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
        Picker(selection: $customize.textSize) {
          ForEach(MaxTextSize.allCases) { size in
            Text(size.titleKey).tag(size)
          }
        } label: {
          Label("max3.customize.textSize", systemImage: "textformat.size")
        }
        Toggle(isOn: Binding(
          get: { customize.motion == .reduced },
          set: { customize.motion = $0 ? .reduced : .full }
        )) {
          Label("max3.customize.reduceMotion", systemImage: "figure.walk.motion")
        }
      } header: {
        Text("max3.customize.layout")
      }

      Section {
        ForEach(customize.tabOrder) { place in
          HStack(spacing: 12) {
            Image(systemName: place.symbol)
              .font(.system(size: 17, weight: .medium))
              .foregroundStyle(customize.accentColor)
              .frame(width: 26)
            Text(place.titleKey)
            Spacer()
            if place != .home {
              Toggle(isOn: Binding(
                get: { customize.isVisible(place) },
                set: { customize.setVisible(place, $0) }
              )) {
                Text(place.titleKey)
              }
              .labelsHidden()
            }
          }
        }
        .onMove { source, destination in
          customize.moveTabs(from: source, to: destination)
        }
        Button("max3.customize.resetTabs") {
          withAnimation { customize.resetTabs() }
        }
      } header: {
        HStack {
          Text("max3.customize.tabs")
          Spacer()
          Button(m3Key(editMode.isEditing, "max3.done", "max3.customize.reorder")) {
            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
          }
          .font(.footnote.weight(.semibold))
          .textCase(nil)
        }
      } footer: {
        Text("max3.customize.tabs.footer")
      }

      Section {
        appIconRow
      } header: {
        Text("max3.customize.appIcon")
      } footer: {
        if !M3AppIcons.alternatesAvailable {
          Text("max3.customize.appIcon.footer")
        }
      }

      Section {
        Picker(selection: Binding(
          get: { model.preferencesStore.language },
          set: { model.preferencesStore.language = $0 }
        )) {
          ForEach(AppLanguage.allCases) { language in
            Text(language.titleKey).tag(language)
          }
        } label: {
          Label("max3.customize.language", systemImage: "globe")
        }
        Button("max3.customize.homeLayoutReset") {
          layout.reset()
        }
        Button("max3.customize.resetAll", role: .destructive) {
          withAnimation { customize.resetAll() }
        }
      }
    }
    .listStyle(.insetGrouped)
    .environment(\.editMode, $editMode)
    .navigationTitle(Text("max3.settings.appearance"))
    .navigationBarTitleDisplayMode(.inline)
  }

  private var accentPicker: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 14) {
      ForEach(MaxAccent.allCases) { accent in
        Button {
          withAnimation(MaxTokens.Motion.snappy) { customize.accent = accent }
        } label: {
          VStack(spacing: 6) {
            Circle()
              .fill(accent.color.gradient)
              .frame(width: 38, height: 38)
              .overlay {
                if customize.accent == accent {
                  Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(accent.onAccent)
                }
              }
              .overlay(
                Circle()
                  .strokeBorder(customize.accent == accent ? accent.color : .clear, lineWidth: 2)
                  .padding(-4)
              )
            Text(accent.titleKey)
              .font(.caption2)
              .foregroundStyle(MaxTokens.Role.text2)
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
          .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accent.titleKey))
        .accessibilityAddTraits(customize.accent == accent ? .isSelected : [])
      }
    }
    .padding(.vertical, 6)
  }

  private var appIconRow: some View {
    HStack(spacing: 14) {
      ForEach(M3AppIcons.all) { icon in
        Button {
          M3AppIcons.set(icon, store: customize)
        } label: {
          VStack(spacing: 6) {
            Image(icon.previewAsset)
              .resizable()
              .interpolation(.high)
              .frame(width: 60, height: 60)
              .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
              .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                  .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                  .strokeBorder((customize.appIcon ?? "") == (icon.alternateName ?? "") ? customize.accentColor : .clear,
                                lineWidth: 2.5)
                  .padding(-4)
              )
              .opacity(icon.isAvailable ? 1 : 0.45)
            Text(icon.titleKey)
              .font(.caption2)
              .foregroundStyle(MaxTokens.Role.text2)
          }
        }
        .buttonStyle(.plain)
        .disabled(!icon.isAvailable)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 6)
  }
}

/// A small live mock of the shell: it re-renders with every change above.
struct M3CustomizePreview: View {
  @Environment(MaxCustomizeStore.self) private var customize

  var body: some View {
    ZStack(alignment: .bottom) {
      LinearGradient(colors: [Color(hex: 0x6A5ACD), Color(hex: 0xFF7E5F), Color(hex: 0xFEC104)],
                     startPoint: .topLeading, endPoint: .bottomTrailing)
      VStack(alignment: .leading, spacing: 10 * customize.density.scale) {
        HStack {
          Text("max3.home.today")
            .font(.title3.weight(.bold))
            .foregroundStyle(.white)
          Spacer()
          Circle()
            .fill(.white.opacity(0.9))
            .frame(width: 26, height: 26)
            .padding(5)
            .m3GlassCapsule()
        }
        HStack(spacing: 10 * customize.density.scale) {
          previewWidget(symbol: "person.2.fill", value: "3")
          previewWidget(symbol: "play.circle.fill", value: "42%")
        }
        Spacer(minLength: 0)
        HStack(spacing: 0) {
          ForEach(customize.visiblePlaces) { place in
            Image(systemName: place.symbol)
              .font(.system(size: 16, weight: .semibold))
              .symbolVariant(place == .home ? .fill : .none)
              .foregroundStyle(place == .home ? customize.accentColor : Color.primary)
              .frame(maxWidth: .infinity)
              .frame(height: 40)
          }
        }
        .padding(.horizontal, 6)
        .m3GlassCapsule()
      }
      .padding(14)
    }
    .frame(height: 230)
    .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.panel, style: .continuous))
    .animation(MaxTokens.Motion.morph, value: customize.visiblePlaces)
    .animation(MaxTokens.Motion.snappy, value: customize.accent)
    .padding(.horizontal, 4)
    .accessibilityHidden(true)
  }

  private func previewWidget(symbol: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Image(systemName: symbol)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(customize.accentColor)
      Text(verbatim: value)
        .font(.title2.weight(.bold))
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(height: 76)
    .background(MaxTokens.Role.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// The app icon family (design/identity/ios): the default yellow mark (with
/// its dark and tinted appearances) and two alternates, Graphite and Glass,
/// compiled by actool from ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES.
struct M3AppIcon: Identifiable {
  let id: String
  let alternateName: String?
  let titleKey: LocalizedStringKey
  let previewAsset: String

  @MainActor
  var isAvailable: Bool {
    alternateName == nil || UIApplication.shared.supportsAlternateIcons
  }
}

@MainActor
enum M3AppIcons {
  static let all: [M3AppIcon] = [
    M3AppIcon(id: "default", alternateName: nil, titleKey: "max3.appIcon.default",
              previewAsset: "AppIconPreview-Default"),
    M3AppIcon(id: "graphite", alternateName: "AppIcon-Graphite", titleKey: "max3.appIcon.graphite",
              previewAsset: "AppIconPreview-Graphite"),
    M3AppIcon(id: "glass", alternateName: "AppIcon-Glass", titleKey: "max3.appIcon.glass",
              previewAsset: "AppIconPreview-Glass"),
  ]

  /// Alternate icon names declared in Info.plist (CFBundleAlternateIcons).
  static var bundled: Set<String> {
    let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
    let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any]
    return Set(alternates?.keys.map { $0 } ?? [])
  }

  static var alternatesAvailable: Bool { UIApplication.shared.supportsAlternateIcons }

  static func set(_ icon: M3AppIcon, store: MaxCustomizeStore) {
    guard icon.isAvailable, UIApplication.shared.supportsAlternateIcons else { return }
    let name = icon.alternateName
    Task { @MainActor in
      do {
        try await UIApplication.shared.setAlternateIconName(name)
        store.appIcon = name
      } catch {
        // The icon stays as it was; nothing else to undo.
      }
    }
  }
}
