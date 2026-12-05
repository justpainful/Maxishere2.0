import SwiftUI

// MARK: - Transfers

/// Uploads and downloads: what is moving now, what finished, what is kept
/// on this device. One row per transfer; swipe to cancel or retry.
struct M3TransfersView: View {
  @Environment(MaxAppModel.self) private var model
  @State private var confirmsClear = false

  var body: some View {
    let store = model.transferStore
    let active = store.records.filter { $0.state.isActive }
    let finished = store.records.filter { !$0.state.isActive }
    List {
      if store.records.isEmpty && store.items.isEmpty {
        Section {
          ContentUnavailableView {
            Label("max3.transfers.empty", systemImage: "arrow.up.arrow.down")
          } description: {
            Text("max3.transfers.emptyDetail")
          }
        }
        .listRowBackground(Color.clear)
      }
      if !active.isEmpty {
        Section {
          ForEach(active) { record in
            row(record)
              .swipeActions {
                Button(role: .destructive) {
                  store.cancel(record.id)
                } label: {
                  Label("max3.cancel", systemImage: "xmark")
                }
              }
          }
        } header: {
          Text("max3.transfers.now")
        }
      }
      if !finished.isEmpty {
        Section {
          ForEach(finished.prefix(30)) { record in
            row(record)
              .swipeActions {
                if record.state.canRetry {
                  Button {
                    store.retry(record.id)
                  } label: {
                    Label("max3.transfers.retry", systemImage: "arrow.clockwise")
                  }
                  .tint(.blue)
                }
              }
          }
        } header: {
          Text("max3.transfers.recent")
        }
      }
      if !store.items.isEmpty {
        Section {
          ForEach(store.items) { download in
            HStack(spacing: 12) {
              Image(systemName: download.kind.lowercased() == "video" ? "film" : "photo")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(Color.green.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
              VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: download.title.asMediaDisplayName)
                  .lineLimit(1)
                Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(download.sizeBytes), countStyle: .file))
                  .font(.caption)
                  .foregroundStyle(MaxTokens.Role.text2)
              }
            }
            .swipeActions {
              Button(role: .destructive) {
                store.remove(download)
              } label: {
                Label("max3.transfers.removeDownload", systemImage: "trash")
              }
            }
          }
        } header: {
          Text("max3.transfers.onDevice")
        }
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.transfers"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if !finished.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            store.clearFinishedRecords()
          } label: {
            Label("max3.transfers.clear", systemImage: "checkmark.circle")
          }
        }
      }
    }
  }

  private func row(_ record: TransferRecord) -> some View {
    let isUpload = record.kind == .upload
    return HStack(spacing: 12) {
      Image(systemName: isUpload ? "arrow.up" : "arrow.down")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 29, height: 29)
        .background((isUpload ? Color.blue : Color.teal).gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: record.displayName)
          .lineLimit(1)
        if record.state.isActive {
          ProgressView(value: record.progress ?? 0)
            .tint(isUpload ? MaxTokens.Duo.me : MaxTokens.Role.success)
        }
        Text(stateKey(record.state))
          .font(.caption)
          .foregroundStyle(record.state == .failed ? MaxTokens.Role.danger : MaxTokens.Role.text2)
      }
      Spacer(minLength: 8)
      if record.state.isActive, let progress = record.progress {
        Text(verbatim: "\(Int((progress * 100).rounded()))%")
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(MaxTokens.Role.text2)
      }
    }
    .padding(.vertical, 2)
  }

  private func stateKey(_ state: TransferState) -> LocalizedStringKey {
    switch state {
    case .queued, .preparing: "max3.transfers.state.waiting"
    case .uploading: "max3.transfers.state.uploading"
    case .downloading: "max3.transfers.state.downloading"
    case .retrying: "max3.transfers.state.retrying"
    case .completed: "max3.transfers.state.done"
    case .failed: "max3.transfers.state.failed"
    case .cancelled: "max3.transfers.state.cancelled"
    }
  }
}

// MARK: - What's New (3.0)

struct M3WhatsNewView: View {
  @Environment(MaxCustomizeStore.self) private var customize

  private struct Feature: Identifiable {
    let id: String
    let symbol: String
    let tint: Color
  }

  private let features: [Feature] = [
    Feature(id: "duo", symbol: "person.2.fill", tint: MaxTokens.Duo.partner),
    Feature(id: "saves", symbol: "heart.fill", tint: .pink),
    Feature(id: "player", symbol: "play.rectangle.fill", tint: .blue),
    Feature(id: "island", symbol: "capsule.fill", tint: .black),
    Feature(id: "widgets", symbol: "square.grid.2x2.fill", tint: .orange),
    Feature(id: "customize", symbol: "paintpalette.fill", tint: .purple),
    Feature(id: "health", symbol: "stethoscope", tint: .green),
  ]

  var body: some View {
    List {
      Section {
        VStack(alignment: .leading, spacing: 8) {
          Text(verbatim: "3.0")
            .font(.system(size: 52, weight: .heavy, design: .rounded))
            .foregroundStyle(customize.accentColor)
          Text("max3.whatsnew.title")
            .font(.title2.weight(.bold))
          Text("max3.whatsnew.subtitle")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
        }
        .padding(.vertical, 8)
      }
      .listRowBackground(Color.clear)

      Section {
        ForEach(features) { feature in
          HStack(alignment: .top, spacing: 14) {
            Image(systemName: feature.symbol)
              .font(.system(size: 17, weight: .semibold))
              .foregroundStyle(.white)
              .frame(width: 34, height: 34)
              .background(feature.tint.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
              Text(LocalizedStringKey(String("max3.whatsnew." + feature.id + ".title")))
                .font(.headline)
              Text(LocalizedStringKey(String("max3.whatsnew." + feature.id + ".detail")))
                .font(.subheadline)
                .foregroundStyle(MaxTokens.Role.text2)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .padding(.vertical, 6)
        }
      } header: {
        Text("max3.whatsnew.section")
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.whatsNew"))
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("ui_max3_whats_new")
  }
}

// MARK: - Profile

/// You, the pair, and your numbers. Editing opens the existing editor.
struct M3ProfilePage: View {
  @Environment(MaxAppModel.self) private var model
  @State private var editing: MaxUser?

  var body: some View {
    let profile = model.profileStore.phase.value
    let user = profile?.user ?? model.sessionStore.user
    List {
      Section {
        VStack(spacing: 10) {
          M3Avatar(url: user?.avatarUrl, name: user?.displayName ?? "Max", size: 88)
          VStack(spacing: 3) {
            Text(verbatim: user?.displayName ?? "Max")
              .font(.title2.weight(.bold))
            if let username = user?.username {
              Text(verbatim: "@\(username)")
                .font(.subheadline)
                .foregroundStyle(MaxTokens.Role.text2)
                .environment(\.layoutDirection, .leftToRight)
            }
          }
          if let partner = M3Pair.partner(model) {
            HStack(spacing: 6) {
              M3Avatar(url: partner.avatarURL, name: partner.name, size: 22, ring: MaxTokens.Duo.partner)
              Text("max3.settings.pairedWith \(partner.firstName)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MaxTokens.Duo.partner)
            }
          }
          if let user {
            Button {
              editing = user
            } label: {
              Text("max3.profile.edit")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(height: 34)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .padding(.top, 4)
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
      }
      .listRowBackground(Color.clear)

      if let profile {
        Section {
          stat("star.fill", .yellow, "max3.profile.rated", value: "\(profile.stats.ratedFiles ?? 0)")
          stat("eye.fill", .blue, "max3.profile.viewed", value: "\(profile.stats.totalViewed)")
          stat("clock.fill", .orange, "max3.profile.watched",
               value: Duration.seconds(profile.stats.totalWatchSeconds)
                 .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
          stat("photo.stack.fill", .purple, "max3.profile.files", value: "\(profile.storage.fileCount)")
          stat("internaldrive.fill", .gray, "max3.profile.storage",
               value: ByteCountFormatter.string(fromByteCount: Int64(profile.storage.usedBytes), countStyle: .file))
        } header: {
          Text("max3.profile.numbers")
        }
      }

      Section {
        NavigationLink {
          ProfileView()
        } label: {
          M3Row(symbol: "person.text.rectangle", tint: .gray, titleKey: "max3.profile.classic")
        }
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.profile"))
    .navigationBarTitleDisplayMode(.inline)
    .task {
      if model.profileStore.phase.value == nil { await model.profileStore.load() }
    }
    .sheet(item: $editing) { user in
      EditProfileView(user: user)
    }
  }

  private func stat(_ symbol: String, _ tint: Color, _ key: LocalizedStringKey, value: String) -> some View {
    M3Row(symbol: symbol, tint: tint, titleKey: key, value: value)
  }
}

// MARK: - Channels

/// Channels in the Max 3 look: one row per channel, live state on the
/// trailing edge; tune in full screen, build or edit in a sheet.
struct M3ChannelsView: View {
  @Environment(MaxAppModel.self) private var model
  @State private var tuned: ChannelDoc?
  @State private var building = false
  @State private var editing: ChannelDoc?

  var body: some View {
    let channels = model.channelStore.channels
    List {
      if model.channelStore.loaded && channels.isEmpty {
        Section {
          ContentUnavailableView {
            Label("max3.channels.empty", systemImage: "antenna.radiowaves.left.and.right")
          } description: {
            Text("max3.channels.emptyDetail")
          }
        }
        .listRowBackground(Color.clear)
      } else {
        Section {
          ForEach(channels, id: \.id) { doc in
            Button {
              tuned = doc
            } label: {
              row(doc)
            }
            .buttonStyle(.plain)
            .contextMenu {
              Button {
                editing = doc
              } label: {
                Label("max3.channels.edit", systemImage: "slider.horizontal.3")
              }
            }
          }
        } footer: {
          Text("max3.channels.footer")
        }
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.channels"))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          building = true
        } label: {
          Label("max3.channels.new", systemImage: "plus")
        }
      }
    }
    .task { await model.channelStore.refresh() }
    .refreshable { await model.channelStore.refresh() }
    .sheet(isPresented: $building) {
      ChannelBuilderView(existing: nil)
    }
    .sheet(item: $editing) { doc in
      ChannelBuilderView(existing: doc)
    }
    .fullScreenCover(item: $tuned) { doc in
      ChannelLiveView(channelID: doc.id)
    }
  }

  private func row(_ doc: ChannelDoc) -> some View {
    let listening = doc.listeners.filter(\.live).count
    let onAir = doc.started && !doc.empty
    return HStack(spacing: 12) {
      Image(systemName: "antenna.radiowaves.left.and.right")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: 29, height: 29)
        .background((onAir ? Color.orange : Color.gray).gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: doc.name)
          .foregroundStyle(MaxTokens.Role.text)
          .lineLimit(1)
        Text(m3Key(onAir, "max3.channels.listening \(listening)", "max3.channels.offAir"))
          .font(.caption)
          .foregroundStyle(MaxTokens.Role.text2)
      }
      Spacer(minLength: 8)
      if onAir {
        Text("max3.channels.live")
          .font(.caption2.weight(.bold))
          .foregroundStyle(.white)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(Color.red, in: Capsule())
      }
      Image(systemName: "chevron.forward")
        .font(.caption.weight(.semibold))
        .foregroundStyle(MaxTokens.Role.text3)
    }
    .contentShape(Rectangle())
  }
}
