import SwiftUI

// The rest of the Max 2 "Classic Settings", folded into Max 3 pages:
// Storage (offline downloads with sizes, the thumbnail and video caches),
// Accounts (saved accounts, switch, add) and Developer (server, diagnostics).

// MARK: - Storage

struct M3StorageView: View {
  @Environment(MaxAppModel.self) private var model
  @State private var confirmsRemoveAll = false
  @State private var confirmsClearCache = false
  @State private var removing: LocalDownload?
  @State private var cacheBytes: Int64?

  var body: some View {
    @Bindable var preferences = model.preferencesStore
    let transfers = model.transferStore
    List {
      Section {
        HStack(spacing: 16) {
          usageRing(fraction: usageFraction)
          VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: Self.bytes(Int64(transfers.usedBytes)))
              .font(.title3.weight(.semibold).monospacedDigit())
            Text("max3.storage.downloadsCount \(transfers.items.count)")
              .font(.subheadline)
              .foregroundStyle(MaxTokens.Role.text2)
            if let cacheBytes {
              Text("max3.storage.cacheSize \(Self.bytes(cacheBytes))")
                .font(.caption)
                .foregroundStyle(MaxTokens.Role.text3)
            }
          }
          Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
      }

      Section {
        if transfers.items.isEmpty {
          HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle")
              .font(.system(size: 20, weight: .light))
              .foregroundStyle(MaxTokens.Role.text3)
            VStack(alignment: .leading, spacing: 2) {
              Text("storage.offline.empty")
              Text("storage.offline.empty.subtitle")
                .font(.caption)
                .foregroundStyle(MaxTokens.Role.text2)
            }
          }
          .padding(.vertical, 4)
        } else {
          ForEach(transfers.items.sorted { $0.sizeBytes > $1.sizeBytes }) { download in
            HStack(spacing: 12) {
              Image(systemName: download.kind.lowercased() == "video" ? "film" : "photo")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(Color.green.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
              VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: download.title.asMediaDisplayName)
                  .lineLimit(1)
                Text(download.downloadedAt, format: .relative(presentation: .named))
                  .font(.caption)
                  .foregroundStyle(MaxTokens.Role.text3)
              }
              Spacer(minLength: 8)
              Text(verbatim: download.sizeBytes.byteString)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(MaxTokens.Role.text2)
            }
            .swipeActions {
              Button(role: .destructive) {
                removing = download
              } label: {
                Label("action.remove_download", systemImage: "trash")
              }
            }
          }
          Button(role: .destructive) {
            confirmsRemoveAll = true
          } label: {
            Text("storage.offline.remove_all")
          }
        }
      } header: {
        Text("max3.storage.offline")
      } footer: {
        Text("max3.storage.offlineFooter")
      }

      Section {
        Toggle(isOn: $preferences.enableThumbnailCache) {
          M3Row(symbol: "photo.stack", tint: .orange, titleKey: "settings.caching.enable_thumbnails")
        }
        if preferences.enableThumbnailCache {
          Picker(selection: $preferences.thumbnailCacheLimitMB) {
            ForEach([50, 100, 250, 500, 1000], id: \.self) { megabytes in
              Text(verbatim: Self.megabytes(megabytes)).tag(megabytes)
            }
          } label: {
            M3Row(symbol: "internaldrive", tint: .gray, titleKey: "settings.caching.thumbnail_limit")
          }
        }
        Toggle(isOn: $preferences.enableVideoPreCache) {
          M3Row(symbol: "film.stack", tint: .purple, titleKey: "settings.caching.enable_video_precache")
        }
        if preferences.enableVideoPreCache {
          Picker(selection: $preferences.videoPreCacheSizeMB) {
            ForEach([1, 2, 5, 10], id: \.self) { megabytes in
              Text(verbatim: Self.megabytes(megabytes)).tag(megabytes)
            }
          } label: {
            M3Row(symbol: "square.stack.3d.down.right", tint: .indigo, titleKey: "settings.caching.video_chunk_size")
          }
          Stepper(value: $preferences.videoPrefetchAdjacentCount, in: 1...5) {
            M3Row(symbol: "forward", tint: .blue, titleKey: "settings.caching.prefetch_adjacent_count",
                  value: preferences.videoPrefetchAdjacentCount.formatted())
          }
        }
        Button(role: .destructive) {
          confirmsClearCache = true
        } label: {
          Text("settings.caching.clear_cache")
        }
      } header: {
        Text("settings.caching.title")
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.storage"))
    .navigationBarTitleDisplayMode(.inline)
    .task { cacheBytes = await Self.cacheSize() }
    .confirmationDialog("storage.offline.remove_all.confirm.title", isPresented: $confirmsRemoveAll, titleVisibility: .visible) {
      Button("storage.offline.remove_all", role: .destructive) {
        model.transferStore.removeAllDownloads()
      }
      Button("max3.cancel", role: .cancel) {}
    } message: {
      Text("storage.offline.remove_all.confirm.message")
    }
    .confirmationDialog(
      "action.remove_download.confirm.title",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
      titleVisibility: .visible,
      presenting: removing
    ) { download in
      Button("action.remove_download", role: .destructive) {
        model.transferStore.remove(download)
      }
      Button("max3.cancel", role: .cancel) {}
    } message: { download in
      Text(verbatim: download.title.asMediaDisplayName)
    }
    .confirmationDialog("settings.caching.clear_cache.confirm.title", isPresented: $confirmsClearCache, titleVisibility: .visible) {
      Button("settings.caching.clear_cache", role: .destructive) {
        Task {
          await Self.clearCaches()
          cacheBytes = await Self.cacheSize()
        }
      }
      Button("max3.cancel", role: .cancel) {}
    } message: {
      Text("settings.caching.clear_cache.confirm.message")
    }
    .accessibilityIdentifier("ui_max3_storage")
  }

  private var usageFraction: Double {
    let limit = Double(max(model.preferencesStore.thumbnailCacheLimitMB, 1)) * 1_048_576
    let used = Double(model.transferStore.usedBytes) + Double(cacheBytes ?? 0)
    return min(used / max(limit * 4, 1), 1)
  }

  private func usageRing(fraction: Double) -> some View {
    ZStack {
      Circle().stroke(MaxTokens.Role.hairline, lineWidth: 7)
      Circle()
        .trim(from: 0, to: max(fraction, 0.02))
        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
        .rotationEffect(.degrees(-90))
      Image(systemName: "internaldrive")
        .font(.system(size: 19, weight: .semibold))
        .foregroundStyle(Color.accentColor)
    }
    .frame(width: 58, height: 58)
  }

  /// "0 KB", never "Zero KB".
  private static func bytes(_ count: Int64) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .file
    formatter.allowsNonnumericFormatting = false
    return formatter.string(fromByteCount: count)
  }

  private static func megabytes(_ value: Int) -> String {
    value >= 1000
      ? ByteCountFormatter.string(fromByteCount: Int64(value) * 1_000_000, countStyle: .file)
      : "\(value) MB"
  }

  /// Poster and image caches on disk (never the downloads).
  private static func cacheSize() async -> Int64 {
    await Task.detached(priority: .utility) {
      let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      var total: Int64 = 0
      for name in ["MaxVideoPosters", "MaxImageCache"] {
        total += M3FolderSize.bytes(in: caches.appendingPathComponent(name, isDirectory: true))
      }
      return total
    }.value
  }

  private static func clearCaches() async {
    await Task.detached(priority: .utility) {
      let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      for name in ["MaxVideoPosters", "MaxImageCache"] {
        let folder = caches.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      }
    }.value
    await MaxImageLoader.shared.removeAll()
    await MaxVideoPosterCache.shared.purge()
  }
}

/// Synchronous on purpose: directory enumeration is not available from
/// async contexts, so the detached task calls into this.
enum M3FolderSize {
  nonisolated static func bytes(in folder: URL) -> Int64 {
    guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else {
      return 0
    }
    var total: Int64 = 0
    for case let url as URL in files {
      total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    return total
  }
}

// MARK: - Accounts

struct M3AccountsView: View {
  @Environment(MaxAppModel.self) private var model
  @State private var switching: String?

  var body: some View {
    List {
      Section {
        ForEach(model.accountStore.accounts) { account in
          let isCurrent = account.id == model.sessionStore.user?.id
          Button {
            guard !isCurrent else { return }
            switching = account.id
            Task {
              await model.switchAccount(to: account)
              switching = nil
            }
          } label: {
            HStack(spacing: 12) {
              M3Avatar(url: nil, name: account.displayName, size: 36)
              VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: account.displayName)
                  .fontWeight(isCurrent ? .semibold : .regular)
                  .foregroundStyle(MaxTokens.Role.text)
                if let username = account.username, !username.isEmpty {
                  Text(verbatim: "@\(username)")
                    .font(.caption)
                    .foregroundStyle(MaxTokens.Role.text2)
                    .environment(\.layoutDirection, .leftToRight)
                }
              }
              Spacer(minLength: 8)
              if switching == account.id {
                ProgressView()
              } else if isCurrent {
                Image(systemName: "checkmark")
                  .font(.body.weight(.semibold))
                  .foregroundStyle(Color.accentColor)
              }
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(switching != nil)
        }
        Button {
          Task { await model.beginAddAccount() }
        } label: {
          M3Row(symbol: "person.badge.plus", tint: .blue, titleKey: "max3.accounts.add")
        }
        .buttonStyle(.plain)
        .disabled(model.isDemoMode || switching != nil)
      } footer: {
        Text("max3.accounts.footer")
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.accounts"))
    .navigationBarTitleDisplayMode(.inline)
  }
}

// MARK: - Developer

struct M3DeveloperView: View {
  @Environment(MaxAppModel.self) private var model

  var body: some View {
    List {
      Section {
        NavigationLink {
          ServerSettingsView(isPresentedAsSheet: false)
        } label: {
          M3Row(symbol: "network", tint: .blue, titleKey: "server.settings")
        }
        NavigationLink {
          DiagnosticsView()
        } label: {
          M3Row(symbol: "waveform.path.ecg", tint: .green, titleKey: "diagnostics.title")
        }
      } footer: {
        Text(verbatim: model.serverURLString)
          .environment(\.layoutDirection, .leftToRight)
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("settings.developer"))
    .navigationBarTitleDisplayMode(.inline)
  }
}
