import SwiftUI

// The player's "…" surface and the pieces it opens: Watch Together (start,
// join, invite, leave), clips (make, play, export, delete), Save to Photos,
// Add to Collection, Send, Download and Move to Recently Deleted. Everything
// here turns taps into M3PlayerAction values; M3PlayerView carries them out
// after the sheet has left, so one sheet never stacks on another.

enum M3PlayerAction: Equatable {
  case toggleFill
  case startWatchTogether
  case joinWatchTogether
  case inviteToRoom
  case leaveRoom
  case endRoom
  case makeClip
  case playClip(MediaClip)
  case exportClip(MediaClip, format: String)
  case deleteClip(MediaClip)
  case saveToPhotos
  case addToCollection
  case send
  case download
  case moveToTrash
}

/// The actions sheet. Quick actions on top (one row of round buttons), then
/// grouped rows; destructive last.
struct M3PlayerActionsSheet: View {
  let item: MaxMediaItem
  let fill: Bool
  let onAction: (M3PlayerAction) -> Void

  @Environment(MaxAppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  private var room: WatchRoomStore { model.watchRoomStore }
  private var clips: [MediaClip] { model.clipsStore.clips(for: item.id) }
  private var watchAvailable: Bool { model.watchPartiesEnabled }

  var body: some View {
    NavigationStack {
      List {
        Section {
          header
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4))
          quickActions
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        }

        Section {
          row("max3.player.addToCollection", symbol: "rectangle.stack.badge.plus", tint: .indigo, action: .addToCollection)
          if item.isVideo {
            row(m3Key(fill, "max3.watch.fit", "max3.watch.fill"),
                symbol: fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                tint: .gray, action: .toggleFill)
          }
          if item.downloadable, model.transferStore.localURL(for: item) == nil {
            row("max3.player.download", symbol: "arrow.down.circle", tint: .teal, action: .download)
          }
        }

        watchSection

        if item.isVideo {
          clipsSection
        }

        if !room.isInRoom {
          Section {
            Button(role: .destructive) {
              run(.moveToTrash)
            } label: {
              M3Row(symbol: "trash", tint: .red, titleKey: "max3.player.moveToTrash")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ui_max3_player_trash")
          } footer: {
            Text("max3.player.moveToTrashFooter")
          }
        }
      }
      .m3GroupedList()
      .navigationTitle(Text("max3.player.actions"))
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
      .task { await model.clipsStore.load(mediaID: item.id) }
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .accessibilityIdentifier("ui_max3_player_actions")
  }

  // MARK: Header and quick actions

  private var header: some View {
    HStack(spacing: 12) {
      M3Poster(item: item)
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: item.displayTitle)
          .font(.headline)
          .foregroundStyle(MaxTokens.Role.text)
          .lineLimit(1)
        Text(verbatim: subtitle)
          .font(.subheadline)
          .foregroundStyle(MaxTokens.Role.text2)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
    }
  }

  private var subtitle: String {
    var parts: [String] = []
    if let name = item.uploader.name { parts.append(name) }
    if let duration = item.duration, item.isVideo { parts.append(M3Time.format(duration)) }
    if let date = item.uploadedDate { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
    return parts.joined(separator: " \u{00B7} ")
  }

  private var quickActions: some View {
    HStack(alignment: .top, spacing: 0) {
      quick("max3.player.watchTogether", symbol: "shareplay",
            action: room.isInRoom ? .inviteToRoom : .startWatchTogether,
            enabled: watchAvailable && item.isVideo)
      quick("max3.player.clip", symbol: "scissors", action: .makeClip, enabled: item.isVideo)
      quick("max3.player.saveToPhotos", symbol: "square.and.arrow.down", action: .saveToPhotos,
            enabled: item.downloadable || model.transferStore.localURL(for: item) != nil)
      quick("max3.watch.send", symbol: "paperplane", action: .send)
    }
    .frame(maxWidth: .infinity)
  }

  private func quick(_ key: LocalizedStringKey, symbol: String, action: M3PlayerAction, enabled: Bool = true) -> some View {
    Button {
      run(action)
    } label: {
      VStack(spacing: 7) {
        Image(systemName: symbol)
          .font(.system(size: 20, weight: .medium))
          .foregroundStyle(MaxTokens.Role.text)
          .frame(width: 54, height: 54)
          .background(MaxTokens.Role.surface2, in: Circle())
        Text(key)
          .font(.caption.weight(.medium))
          .foregroundStyle(MaxTokens.Role.text2)
          .lineLimit(2)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity)
      }
      .padding(.horizontal, 2)
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(M3PressStyle(scale: 0.92))
    .disabled(!enabled)
    .opacity(enabled ? 1 : 0.4)
  }

  // MARK: Watch Together

  @ViewBuilder
  private var watchSection: some View {
    if item.isVideo {
      Section {
        if room.isInRoom {
          row("max3.watch.invite", symbol: "person.badge.plus", tint: .green, action: .inviteToRoom)
          row("max3.watch.leave", symbol: "rectangle.portrait.and.arrow.right", tint: .orange, action: .leaveRoom)
          if room.isHost {
            row("max3.watch.endForAll", symbol: "xmark.circle", tint: .red, action: .endRoom)
          }
        } else {
          row("max3.watch.start", symbol: "shareplay", tint: .green, action: .startWatchTogether)
            .disabled(!watchAvailable)
            .opacity(watchAvailable ? 1 : 0.45)
          row("max3.watch.join", symbol: "person.2.wave.2", tint: .blue, action: .joinWatchTogether)
            .disabled(!watchAvailable)
            .opacity(watchAvailable ? 1 : 0.45)
        }
      } header: {
        Text("max3.player.watchTogether")
      } footer: {
        if !watchAvailable {
          Text("max3.watch.unavailable")
        } else if room.isInRoom {
          Text("max3.watch.inRoom \(room.participants.count)")
        }
      }
    }
  }

  // MARK: Clips

  private var clipsSection: some View {
    Section {
      row("max3.clips.make", symbol: "scissors", tint: .purple, action: .makeClip)
      ForEach(clips) { clip in
        HStack(spacing: 12) {
          Button {
            run(.playClip(clip))
          } label: {
            HStack(spacing: 12) {
              Image(systemName: "play.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(Color.purple.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
              VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: clip.title)
                  .foregroundStyle(MaxTokens.Role.text)
                  .lineLimit(1)
                Text(verbatim: "\(M3Time.format(clip.startSeconds)) \u{2013} \(M3Time.format(clip.endSeconds))")
                  .font(.caption.monospacedDigit())
                  .foregroundStyle(MaxTokens.Role.text2)
                  .environment(\.layoutDirection, .leftToRight)
              }
              Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          Menu {
            Button {
              run(.exportClip(clip, format: "mp4"))
            } label: {
              Label("max3.clips.exportVideo", systemImage: "film")
            }
            Button {
              run(.exportClip(clip, format: "gif"))
            } label: {
              Label("max3.clips.exportGIF", systemImage: "photo.on.rectangle")
            }
            Divider()
            Button(role: .destructive) {
              run(.deleteClip(clip))
            } label: {
              Label("max3.clips.delete", systemImage: "trash")
            }
          } label: {
            Image(systemName: "ellipsis")
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(MaxTokens.Role.text2)
              .frame(width: 34, height: 34)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(Text("max3.more"))
        }
      }
    } header: {
      Text("max3.clips.title")
    } footer: {
      Text("max3.clips.footer")
    }
  }

  // MARK: Rows

  private func row(_ key: LocalizedStringKey, symbol: String, tint: Color, action: M3PlayerAction) -> some View {
    Button {
      run(action)
    } label: {
      M3Row(symbol: symbol, tint: tint, titleKey: key)
    }
    .buttonStyle(.plain)
  }

  private func run(_ action: M3PlayerAction) {
    onAction(action)
    dismiss()
  }
}

// MARK: - Join a room

/// Joining: pick the chat whose room is live. One active room per chat.
struct M3WatchJoinSheet: View {
  let onJoined: (MaxMediaItem?) -> Void

  @Environment(MaxAppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var busyID: String?
  @State private var missing: Set<String> = []

  private var threads: [ChatThread] { model.chatStore.threads.value ?? [] }

  var body: some View {
    NavigationStack {
      List {
        if threads.isEmpty {
          Section {
            if model.chatStore.threads.isLoading {
              HStack {
                Spacer()
                ProgressView()
                Spacer()
              }
              .padding(.vertical, 20)
            } else {
              ContentUnavailableView {
                Label("max3.watch.joinEmpty", systemImage: "bubble.left.and.bubble.right")
              } description: {
                Text("max3.watch.joinEmptyDetail")
              }
            }
          }
          .listRowBackground(Color.clear)
        } else {
          Section {
            ForEach(threads) { thread in
              Button {
                join(thread)
              } label: {
                HStack(spacing: 12) {
                  M3Avatar(url: thread.avatarUrl, name: thread.displayTitle, size: 36)
                  VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: thread.displayTitle)
                      .foregroundStyle(MaxTokens.Role.text)
                      .lineLimit(1)
                    if missing.contains(thread.id) {
                      Text("max3.watch.noRoom")
                        .font(.caption)
                        .foregroundStyle(MaxTokens.Role.text2)
                    }
                  }
                  Spacer(minLength: 8)
                  if busyID == thread.id {
                    ProgressView()
                  } else {
                    Text("max3.watch.joinShort")
                      .font(.subheadline.weight(.semibold))
                      .foregroundStyle(Color.accentColor)
                  }
                }
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .disabled(busyID != nil)
            }
          } footer: {
            Text("max3.watch.joinFooter")
          }
        }
      }
      .m3GroupedList()
      .navigationTitle(Text("max3.watch.join"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("max3.cancel") { dismiss() }
        }
      }
      .task {
        if model.chatStore.threads.value == nil {
          await model.chatStore.loadThreads(loadSelectedMessages: false)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
  }

  private func join(_ thread: ChatThread) {
    busyID = thread.id
    Task {
      defer { busyID = nil }
      if model.chatLockStore.needsUnlock(thread.id) {
        guard await model.chatLockStore.unlock(thread.id) else { return }
      }
      if await model.watchRoomStore.joinActiveRoom(conversationID: thread.id) {
        // The room names its media; give the store a beat to resolve it.
        var media = model.watchRoomStore.currentMediaItem
        if media == nil, let id = model.watchRoomStore.state?.mediaId ?? model.watchRoomStore.room?.mediaId {
          media = await model.resolveMediaItem(id: id)
        }
        onJoined(media)
        dismiss()
      } else {
        missing.insert(thread.id)
      }
    }
  }
}

// MARK: - In-room capsule

/// "Watching together" with the seat count and the 3-2-1 countdown; tapping
/// opens the actions sheet (invite, leave, end).
struct M3RoomCapsule: View {
  let store: WatchRoomStore
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: "shareplay")
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(MaxTokens.Role.success)
          .symbolEffect(.pulse, isActive: store.state?.playing == true)
        Text("max3.watch.together")
          .font(.footnote.weight(.semibold))
        Text(verbatim: "\(store.participants.count)")
          .font(.footnote.weight(.bold).monospacedDigit())
          .foregroundStyle(.white.opacity(0.7))
        if let countdown = store.startCountdownRemaining {
          Text(verbatim: "\(Int(countdown.rounded(.up)))")
            .font(.footnote.weight(.bold).monospacedDigit())
            .foregroundStyle(.black)
            .frame(width: 20, height: 20)
            .background(Color.white, in: Circle())
            .contentTransition(.numericText(countsDown: true))
        } else if !store.canControl {
          Image(systemName: "lock.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.7))
        }
      }
      .padding(.horizontal, 14)
      .frame(height: 36)
      .contentShape(Capsule())
    }
    .buttonStyle(M3PressStyle())
    .foregroundStyle(.white)
    .m3GlassCapsule(interactive: true)
    .accessibilityIdentifier("ui_max3_player_room")
  }
}

// MARK: - Clip bar

/// Making a clip: Start and End stamp the playhead (tap again to move them),
/// Save names it. Replaces the action row while it is open.
struct M3ClipBar: View {
  let draft: PlayerClipDraft
  let onStamp: (PlayerClipPoint) -> Void
  let onSave: () -> Void
  let onCancel: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Button(action: onCancel) {
        Image(systemName: "xmark")
          .font(.system(size: 15, weight: .bold))
          .frame(width: 40, height: 40)
          .contentShape(Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .accessibilityLabel(Text("max3.cancel"))

      point("max3.clips.start", value: draft.a) { onStamp(.a) }
      point("max3.clips.end", value: draft.b) { onStamp(.b) }

      Button(action: onSave) {
        Text("max3.clips.save")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(canSave ? Color.black : Color.white.opacity(0.5))
          .padding(.horizontal, 16)
          .frame(height: 36)
          .background(canSave ? Color.white : Color.white.opacity(0.14), in: Capsule())
      }
      .buttonStyle(M3PressStyle())
      .disabled(!canSave)
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 4)
    .m3GlassCapsule(interactive: true)
    .foregroundStyle(.white)
    .accessibilityIdentifier("ui_max3_player_clipbar")
  }

  private var canSave: Bool {
    guard let a = draft.a, let b = draft.b else { return false }
    return abs(b - a) >= 1
  }

  private func point(_ key: LocalizedStringKey, value: Double?, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(spacing: 0) {
        Text(key)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(.white.opacity(0.65))
        Text(verbatim: value.map(M3Time.format) ?? "\u{2013}:\u{2013}\u{2013}")
          .font(.subheadline.weight(.semibold).monospacedDigit())
          .environment(\.layoutDirection, .leftToRight)
      }
      .frame(minWidth: 64)
      .frame(height: 40)
      .background(Color.white.opacity(value == nil ? 0.08 : 0.16), in: Capsule())
      .contentShape(Capsule())
    }
    .buttonStyle(M3PressStyle())
  }
}

/// Playing a saved clip: its name, loop, and leave the range.
struct M3ClipRangeCapsule: View {
  let range: PlayerClipRange
  let onToggleLoop: () -> Void
  let onExit: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "scissors")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.purple)
      VStack(alignment: .leading, spacing: 0) {
        Text(verbatim: range.title)
          .font(.footnote.weight(.semibold))
          .lineLimit(1)
        Text(verbatim: "\(M3Time.format(range.start)) \u{2013} \(M3Time.format(range.end))")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.white.opacity(0.65))
          .environment(\.layoutDirection, .leftToRight)
      }
      Button(action: onToggleLoop) {
        Image(systemName: "repeat")
          .font(.footnote.weight(.bold))
          .foregroundStyle(range.loop ? Color.black : Color.white)
          .frame(width: 30, height: 30)
          .background(range.loop ? Color.white : Color.white.opacity(0.14), in: Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .accessibilityLabel(Text("max3.clips.loop"))
      Button(action: onExit) {
        Image(systemName: "xmark")
          .font(.footnote.weight(.bold))
          .frame(width: 30, height: 30)
          .background(Color.white.opacity(0.14), in: Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .accessibilityLabel(Text("max3.clips.exit"))
    }
    .padding(.leading, 14)
    .padding(.trailing, 5)
    .frame(height: 40)
    .foregroundStyle(.white)
    .m3GlassCapsule(interactive: true)
  }
}

// MARK: - Toast

struct M3PlayerToast: Equatable, Identifiable {
  let id = UUID()
  let symbol: String
  let tint: Color
  let message: String
  var actionKey: LocalizedStringKey? = nil
  var action: M3PlayerToastAction? = nil

  static func == (lhs: M3PlayerToast, rhs: M3PlayerToast) -> Bool { lhs.id == rhs.id }
}

enum M3PlayerToastAction {
  case askForControl
}

struct M3PlayerToastView: View {
  let toast: M3PlayerToast
  let onAction: (M3PlayerToastAction) -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: toast.symbol)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(toast.tint)
      Text(verbatim: toast.message)
        .font(.subheadline.weight(.semibold))
        .lineLimit(2)
      if let key = toast.actionKey, let action = toast.action {
        Button {
          onAction(action)
        } label: {
          Text(key)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.white, in: Capsule())
        }
        .buttonStyle(M3PressStyle())
      }
    }
    .foregroundStyle(.white)
    .padding(.leading, 16)
    .padding(.trailing, toast.actionKey == nil ? 16 : 6)
    .frame(minHeight: 44)
    .m3GlassCapsule()
    .frame(maxWidth: 440)
  }
}
