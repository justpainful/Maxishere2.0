import SwiftUI

/// Profile & Settings, behind the avatar. Every Max 2 screen that is not
/// redesigned yet stays reachable from here, so no feature is lost.
struct M3ProfileSheet: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.dismiss) private var dismiss
  @State private var confirmsSignOut = false

  var body: some View {
    @Bindable var router = router
    NavigationStack(path: $router.settingsPath) {
      List {
        Section {
          header
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))

        Section {
          NavigationLink(value: M3SettingsRoute.appearance) {
            M3Row(symbol: "paintpalette", tint: customize.accentColor, titleKey: "max3.settings.appearance")
          }
          .accessibilityIdentifier("ui_max3_customize")
          NavigationLink(value: M3SettingsRoute.integrations) {
            M3Row(symbol: "square.grid.3x3.square", tint: .indigo, titleKey: "max3.settings.integrations")
          }
          NavigationLink(value: M3SettingsRoute.settings) {
            M3Row(symbol: "gearshape", tint: .gray, titleKey: "max3.settings.all")
          }
          .accessibilityIdentifier("ui_max3_settings_all")
        } header: {
          Text("max3.settings.section.app")
        }

        Section {
          NavigationLink(value: M3SettingsRoute.profile) {
            M3Row(symbol: "person.crop.circle", tint: .blue, titleKey: "max3.settings.profile")
          }
          NavigationLink(value: M3SettingsRoute.transfers) {
            M3Row(symbol: "arrow.up.arrow.down", tint: .teal, titleKey: "max3.settings.transfers",
                  value: transferSummary)
          }
          NavigationLink(value: M3SettingsRoute.channels) {
            M3Row(symbol: "antenna.radiowaves.left.and.right", tint: .orange, titleKey: "max3.settings.channels")
          }
          NavigationLink(value: M3SettingsRoute.sharedSpaces) {
            M3Row(symbol: "rectangle.stack.badge.person.crop", tint: .pink, titleKey: "max3.settings.sharedSpaces")
          }
        } header: {
          Text("max3.settings.section.yours")
        }

        Section {
          NavigationLink(value: M3SettingsRoute.recentlyDeleted) {
            M3Row(symbol: "trash", tint: .red, titleKey: "max3.settings.recentlyDeleted")
          }
          NavigationLink(value: M3SettingsRoute.collections) {
            M3Row(symbol: "rectangle.stack", tint: .indigo, titleKey: "max3.library.section.collections")
          }
          NavigationLink(value: M3SettingsRoute.plugins) {
            M3Row(symbol: "puzzlepiece.extension", tint: .purple, titleKey: "max3.settings.plugins")
          }
        } header: {
          Text("max3.settings.section.more")
        }

        Section {
          NavigationLink(value: M3SettingsRoute.whatsNew) {
            M3Row(symbol: "sparkles", tint: .yellow, titleKey: "max3.settings.whatsNew")
          }
          Button(role: .destructive) {
            confirmsSignOut = true
          } label: {
            M3Row(symbol: "rectangle.portrait.and.arrow.right", tint: .red, titleKey: "max3.settings.signOut")
          }
          .buttonStyle(.plain)
        } footer: {
          Text(verbatim: versionString)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
      }
      .m3GroupedList()
      .navigationTitle(Text("max3.settings.title"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            dismiss()
          } label: {
            Label("max3.done", systemImage: "checkmark")
          }
        }
      }
      .navigationDestination(for: M3SettingsRoute.self) { route in
        destination(route)
      }
    }
    .confirmationDialog("max3.settings.signOut.confirm", isPresented: $confirmsSignOut, titleVisibility: .visible) {
      Button("max3.settings.signOut", role: .destructive) {
        dismiss()
        Task { await model.signOut() }
      }
      Button("max3.cancel", role: .cancel) {}
    }
  }

  @ViewBuilder
  private func destination(_ route: M3SettingsRoute) -> some View {
    switch route {
    case .appearance: M3CustomizeView()
    case .integrations: M3IntegrationsSettingsView()
    case .settings: M3SettingsView()
    case .mediaHealth: M3MediaHealthView()
    case .profile: M3ProfilePage()
    case .transfers: M3TransfersView()
    case .channels: M3ChannelsView()
    case .whatsNew: M3WhatsNewView()
    case .sharedSpaces: SharedView()
    case .recentlyDeleted: TrashView()
    case .plugins: PluginStoreView()
    case .doubleLock: M3DoubleLockSettingsView()
    case .storage: M3StorageView()
    case .accounts: M3AccountsView()
    case .developer: M3DeveloperView()
    case .collections: M3CollectionsView()
    }
  }

  private var header: some View {
    let user = model.sessionStore.user
    return HStack(spacing: 14) {
      M3Avatar(url: user?.avatarUrl, name: user?.displayName ?? "Max", size: 64)
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: user?.displayName ?? "Max")
          .font(.title3.weight(.semibold))
        if let username = user?.username {
          Text(verbatim: "@\(username)")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
        }
        if let partner = M3Duo.partnerName(model: model) {
          HStack(spacing: 5) {
            Image(systemName: "person.2.fill")
            Text("max3.settings.pairedWith \(partner)")
          }
          .font(.caption.weight(.medium))
          .foregroundStyle(MaxTokens.Duo.partner)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 6)
  }

  private var transferSummary: String? {
    let active = model.transferStore.activeRecords.count
    return active > 0 ? "\(active)" : nil
  }

  private var versionString: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "3.0.0"
    let build = info?["CFBundleVersion"] as? String ?? ""
    return "Max \(version) (\(build))"
  }
}

/// A settings row: a tinted rounded-square icon, a label, an optional value.
struct M3Row: View {
  let symbol: String
  var tint: Color = .accentColor
  let titleKey: LocalizedStringKey
  var value: String? = nil

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: 29, height: 29)
        .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      Text(titleKey)
        .foregroundStyle(MaxTokens.Role.text)
      Spacer(minLength: 8)
      if let value {
        Text(verbatim: value)
          .foregroundStyle(MaxTokens.Role.text2)
      }
    }
    .contentShape(Rectangle())
  }
}
