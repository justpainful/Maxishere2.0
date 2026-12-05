import SwiftUI

/// The account sheet (the avatar at the top of every place), like the TV and
/// Photos account sheets: who you are, the pair, then plain grouped rows.
struct MxProfileSheet: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @State private var confirmsSignOut = false

  var body: some View {
    @Bindable var router = router
    let user = model.sessionStore.user
    let duo = M3DuoSnapshot(model: model)

    NavigationStack(path: $router.settingsPath) {
      List {
        Section {
          VStack(spacing: 10) {
            MxAvatar(name: user?.displayName ?? "Max", url: user?.avatarUrl, size: 92)
            VStack(spacing: 2) {
              Text(verbatim: user?.displayName ?? "Max")
                .font(.title2.weight(.bold))
              if let username = user?.username, !username.isEmpty {
                Text(verbatim: "@\(username)")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
            }
            Button {
              router.settingsPath.append(.profile)
            } label: {
              Text("mx.profile.edit")
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Mx.accent)
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 4)
        }
        .listRowBackground(Color.clear)

        if let partner = duo.partner {
          Section {
            HStack(spacing: 12) {
              MxPairAvatars(
                me: (name: user?.displayName ?? "Max", url: user?.avatarUrl),
                partner: (name: partner.displayName, url: partner.avatarUrl),
                size: 40
              )
              VStack(alignment: .leading, spacing: 1) {
                Text("mx.profile.pairedWith \(duo.partnerFirstName)")
                  .font(.body.weight(.medium))
                if let agreement = duo.agreement {
                  Text("mx.profile.inSync \(agreement)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
              }
            }
            .padding(.vertical, 2)
          }
        }

        Section {
          LabeledContent {
            Text(verbatim: uploadedCount.formatted())
          } label: {
            Label("mx.profile.uploads", systemImage: "square.and.arrow.up")
          }
          LabeledContent {
            Text(verbatim: duo.entries.filter { $0.myScore != nil }.count.formatted())
          } label: {
            Label("mx.profile.rated", systemImage: "star")
          }
          LabeledContent {
            Text(verbatim: heartedCount.formatted())
          } label: {
            Label("mx.profile.hearted", systemImage: "heart")
          }
        }

        Section {
          link(.appearance, "mx.profile.appearance", "paintpalette", .indigo)
          link(.integrations, "mx.profile.integrations", "square.grid.3x3.square", .teal)
          link(.transfers, "mx.profile.transfers", "arrow.up.arrow.down", .blue)
          link(.sharedSpaces, "mx.collections.spaces", "square.stack.3d.up", .pink)
          link(.recentlyDeleted, "mx.collections.deleted", "trash", .gray)
        }

        Section {
          link(.settings, "mx.profile.settings", "gearshape", .gray)
          link(.whatsNew, "mx.profile.whatsNew", "sparkles", .orange)
        }

        Section {
          Button(role: .destructive) {
            confirmsSignOut = true
          } label: {
            Text("mx.profile.signOut")
              .frame(maxWidth: .infinity)
          }
        } footer: {
          Text(verbatim: versionString)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
      }
      .listStyle(.insetGrouped)
      .navigationTitle(Text("mx.profile.title"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            dismiss()
          } label: {
            Label("mx.action.done", systemImage: "checkmark")
          }
          .buttonStyle(.glassProminent)
          .tint(Mx.accent)
        }
      }
      .navigationDestination(for: M3SettingsRoute.self) { route in
        destination(route)
      }
    }
    .confirmationDialog("mx.profile.signOut.confirm", isPresented: $confirmsSignOut, titleVisibility: .visible) {
      Button("mx.profile.signOut", role: .destructive) {
        dismiss()
        Task { await model.signOut() }
      }
      Button("mx.action.cancel", role: .cancel) {}
    }
    .accessibilityIdentifier("ui_mx_profile")
  }

  private func link(_ route: M3SettingsRoute, _ titleKey: LocalizedStringKey, _ symbol: String, _ tint: Color) -> some View {
    NavigationLink(value: route) {
      Label {
        Text(titleKey)
      } icon: {
        Image(systemName: symbol)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(.white)
          .frame(width: 28, height: 28)
          .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      }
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
    case .sharedSpaces: MxSpacesView()
    case .recentlyDeleted: MxRecentlyDeletedView()
    case .plugins: PluginStoreView()
    case .doubleLock: M3DoubleLockSettingsView()
    case .storage: M3StorageView()
    case .accounts: M3AccountsView()
    case .developer: M3DeveloperView()
    case .collections: MxCollectionsView()
    }
  }

  private var uploadedCount: Int {
    let meID = model.sessionStore.user?.id
    return model.libraryStore.catalogItems.filter { $0.uploader.id == meID }.count
  }

  private var heartedCount: Int {
    model.libraryStore.catalogItems.filter { model.favorites.isFavorite($0) }.count
  }

  private var versionString: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "3.0.0"
    let build = info?["CFBundleVersion"] as? String ?? ""
    return "Max \(version) (\(build))"
  }
}
