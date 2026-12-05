import Observation
import SwiftUI

// MARK: - Store

/// Max 3 Collections: the list comes from the library response; this store
/// adds the 2x2 previews, item counts and the create / rename / delete /
/// add / remove calls, patching the library list in place so every screen
/// agrees at once.
@MainActor
@Observable
final class M3CollectionsStore {
  private(set) var previews: [String: [MaxMediaItem]] = [:]
  private(set) var counts: [String: Int] = [:]
  private(set) var items: [String: [MaxMediaItem]] = [:]
  private(set) var loadingItems: Set<String> = []
  /// Items added in this session, so the picker can show a check.
  private(set) var added: Set<String> = []
  var failed = false

  func collections(_ model: MaxAppModel) -> [CollectionSummary] {
    model.libraryStore.phase.value?.collections ?? []
  }

  func count(_ collection: CollectionSummary) -> Int? {
    counts[collection.id] ?? collection.itemCount
  }

  /// The first four items of every collection that has no preview yet.
  func loadPreviews(model: MaxAppModel, force: Bool = false) async {
    if model.libraryStore.phase.value == nil {
      await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
    }
    let pending = collections(model).filter { force || previews[$0.id] == nil }
    await withTaskGroup(of: (String, [MaxMediaItem], Int?).self) { group in
      for collection in pending {
        let api = model.apiClient
        let id = collection.id
        group.addTask {
          var query = MediaQuery()
          query.collectionId = id
          query.limit = 4
          guard let page = try? await api.media(query: query) else { return (id, [], nil) }
          let total = page.pagination.total ?? (page.pagination.nextOffset == nil ? page.items.count : nil)
          return (id, page.items, total)
        }
      }
      for await (id, items, total) in group {
        previews[id] = items
        if let total { counts[id] = total }
      }
    }
  }

  func loadItems(_ collection: CollectionSummary, model: MaxAppModel) async {
    guard !loadingItems.contains(collection.id) else { return }
    loadingItems.insert(collection.id)
    defer { loadingItems.remove(collection.id) }
    var query = MediaQuery()
    query.collectionId = collection.id
    query.limit = 100
    do {
      let page = try await model.apiClient.media(query: query)
      items[collection.id] = page.items
      previews[collection.id] = Array(page.items.prefix(4))
      counts[collection.id] = page.pagination.total ?? page.items.count
    } catch {
      if items[collection.id] == nil { items[collection.id] = [] }
    }
  }

  @discardableResult
  func create(name: String, model: MaxAppModel) async -> CollectionSummary? {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    do {
      let created = try await model.apiClient.createCollection(name: trimmed)
      model.libraryStore.replaceCollections([created] + collections(model).filter { $0.id != created.id })
      previews[created.id] = []
      counts[created.id] = 0
      items[created.id] = []
      return created
    } catch {
      failed = true
      return nil
    }
  }

  @discardableResult
  func rename(_ collection: CollectionSummary, to name: String, model: MaxAppModel) async -> Bool {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed != collection.name else { return false }
    do {
      let renamed = try await model.apiClient.renameCollection(collectionID: collection.id, name: trimmed)
      model.libraryStore.replaceCollections(collections(model).map { existing in
        guard existing.id == collection.id else { return existing }
        return CollectionSummary(
          id: existing.id,
          name: renamed.name ?? trimmed,
          userId: existing.userId,
          coverUrlFileId: existing.coverUrlFileId,
          itemCount: existing.itemCount
        )
      })
      return true
    } catch {
      failed = true
      return false
    }
  }

  @discardableResult
  func delete(_ collection: CollectionSummary, model: MaxAppModel) async -> Bool {
    do {
      _ = try await model.apiClient.deleteCollection(collectionID: collection.id)
      model.libraryStore.replaceCollections(collections(model).filter { $0.id != collection.id })
      previews[collection.id] = nil
      counts[collection.id] = nil
      items[collection.id] = nil
      return true
    } catch {
      failed = true
      return false
    }
  }

  @discardableResult
  func add(_ item: MaxMediaItem, to collection: CollectionSummary, model: MaxAppModel) async -> Bool {
    do {
      _ = try await model.apiClient.addToCollection(fileID: item.id, collectionID: collection.id)
      added.insert(key(item, collection))
      var preview = previews[collection.id] ?? []
      if !preview.contains(where: { $0.id == item.id }) {
        preview.insert(item, at: 0)
        previews[collection.id] = Array(preview.prefix(4))
        counts[collection.id] = (count(collection) ?? 0) + 1
      }
      if var list = items[collection.id], !list.contains(where: { $0.id == item.id }) {
        list.insert(item, at: 0)
        items[collection.id] = list
      }
      return true
    } catch {
      failed = true
      return false
    }
  }

  @discardableResult
  func remove(_ item: MaxMediaItem, from collection: CollectionSummary, model: MaxAppModel) async -> Bool {
    do {
      _ = try await model.apiClient.removeCollectionMedia(collectionID: collection.id, mediaID: item.id)
      items[collection.id]?.removeAll { $0.id == item.id }
      previews[collection.id]?.removeAll { $0.id == item.id }
      added.remove(key(item, collection))
      if let current = count(collection) { counts[collection.id] = max(current - 1, 0) }
      return true
    } catch {
      failed = true
      return false
    }
  }

  func wasAdded(_ item: MaxMediaItem, to collection: CollectionSummary) -> Bool {
    added.contains(key(item, collection))
  }

  private func key(_ item: MaxMediaItem, _ collection: CollectionSummary) -> String {
    collection.id + "/" + item.id
  }
}

// MARK: - Mosaic

/// A collection's cover: its first four items as a 2x2 mosaic with thin
/// gutters; fewer items keep calm placeholders, none shows the stack symbol.
struct M3CollectionMosaic: View {
  let items: [MaxMediaItem]
  var cornerRadius: CGFloat = MaxTokens.Radius.card
  var gap: CGFloat = 2

  var body: some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if items.isEmpty {
          ZStack {
            MaxTokens.Role.surface2
            Image(systemName: "rectangle.stack")
              .font(.system(size: 30, weight: .light))
              .foregroundStyle(MaxTokens.Role.text3)
          }
        } else {
          Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            GridRow {
              cell(0)
              cell(1)
            }
            GridRow {
              cell(2)
              cell(3)
            }
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(MaxTokens.Role.cardBorder.opacity(0.5), lineWidth: 0.5)
      )
  }

  private func cell(_ index: Int) -> some View {
    Color.clear
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .overlay {
        if items.indices.contains(index) {
          M3Poster(item: items[index])
        } else {
          MaxTokens.Role.surface2
        }
      }
      .clipped()
  }
}

// MARK: - Grid

/// Collections, Max 3: a grid of cards (2x2 mosaic, name, count). "+" makes
/// one; hold a card to rename or delete it.
struct M3CollectionsView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(M3CollectionsStore.self) private var store
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @State private var naming: M3CollectionNaming?
  @State private var deleting: CollectionSummary?

  private var collections: [CollectionSummary] { store.collections(model) }

  var body: some View {
    ScrollView {
      if collections.isEmpty {
        emptyState
      } else {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: horizontalSizeClass == .regular ? 190 : 150), spacing: 16)],
          alignment: .leading,
          spacing: 22
        ) {
          ForEach(collections) { collection in
            NavigationLink {
              M3CollectionDetailView(collection: collection)
            } label: {
              M3CollectionCard(collection: collection)
            }
            .buttonStyle(M3PressStyle())
            .contextMenu {
              Button {
                naming = .rename(collection)
              } label: {
                Label("max3.collections.rename", systemImage: "pencil")
              }
              Button(role: .destructive) {
                deleting = collection
              } label: {
                Label("max3.collections.delete", systemImage: "trash")
              }
            }
            .accessibilityIdentifier("ui_max3_collection_\(collection.id.maxAccessibilityToken)")
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
      }
    }
    .m3Background()
    .navigationTitle(Text("max3.library.section.collections"))
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        Button {
          naming = .create
        } label: {
          Label("max3.collections.new", systemImage: "plus")
        }
        .accessibilityIdentifier("ui_max3_collections_new")
        M3AvatarButton()
      }
    }
    .refreshable {
      await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      await store.loadPreviews(model: model, force: true)
    }
    .task { await store.loadPreviews(model: model) }
    .m3CollectionNaming($naming, store: store, model: model)
    .confirmationDialog(
      deletingTitle,
      isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
      titleVisibility: .visible,
      presenting: deleting
    ) { collection in
      Button("max3.collections.delete", role: .destructive) {
        Task { await store.delete(collection, model: model) }
      }
      Button("max3.cancel", role: .cancel) {}
    } message: { _ in
      Text("max3.collections.deleteDetail")
    }
    .accessibilityIdentifier("ui_max3_collections")
  }

  private var deletingTitle: Text {
    Text("max3.collections.deleteConfirm \(deleting?.name ?? "")")
  }

  private var emptyState: some View {
    ContentUnavailableView {
      Label("max3.collections.empty", systemImage: "rectangle.stack")
    } description: {
      Text("max3.collections.emptyDetail")
    } actions: {
      Button {
        naming = .create
      } label: {
        Label("max3.collections.new", systemImage: "plus")
          .font(.subheadline.weight(.semibold))
          .padding(.horizontal, 6)
      }
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.capsule)
    }
    .padding(.top, 80)
  }
}

/// One card: the mosaic, then the name and the count (text only, no glass).
struct M3CollectionCard: View {
  let collection: CollectionSummary
  @Environment(M3CollectionsStore.self) private var store

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      M3CollectionMosaic(items: store.previews[collection.id] ?? [])
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: collection.name ?? String(localized: "max3.collections.untitled"))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(MaxTokens.Role.text)
          .lineLimit(1)
        if let count = store.count(collection) {
          Text("max3.collections.count \(count)")
            .font(.caption)
            .foregroundStyle(MaxTokens.Role.text2)
        } else {
          Text(verbatim: " ")
            .font(.caption)
        }
      }
      .padding(.horizontal, 2)
    }
    .contentShape(Rectangle())
  }
}

// MARK: - Detail

struct M3CollectionDetailView: View {
  let collection: CollectionSummary

  @Environment(MaxAppModel.self) private var model
  @Environment(M3CollectionsStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @State private var naming: M3CollectionNaming?
  @State private var confirmsDelete = false

  private var current: CollectionSummary {
    store.collections(model).first { $0.id == collection.id } ?? collection
  }

  private var items: [MaxMediaItem] { store.items[collection.id] ?? [] }

  var body: some View {
    ScrollView {
      if store.items[collection.id] == nil {
        ProgressView()
          .controlSize(.large)
          .frame(maxWidth: .infinity)
          .padding(.top, 80)
      } else if items.isEmpty {
        ContentUnavailableView {
          Label("max3.collections.emptyOne", systemImage: "rectangle.stack.badge.plus")
        } description: {
          Text("max3.collections.emptyOneDetail")
        }
        .padding(.top, 60)
      } else {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: horizontalSizeClass == .regular ? 150 : 108), spacing: 3)],
          spacing: 3
        ) {
          ForEach(items) { item in
            Button {
              model.openPlayer(for: item, in: items)
            } label: {
              Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { M3Poster(item: item) }
                .overlay(alignment: .bottomTrailing) {
                  if item.isVideo, let duration = item.duration {
                    Text(verbatim: M3Time.format(duration))
                      .font(.caption2.weight(.semibold).monospacedDigit())
                      .foregroundStyle(.white)
                      .shadow(color: .black.opacity(0.5), radius: 3)
                      .padding(6)
                  }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(M3PressStyle())
            .m3ZoomSource(id: item.id)
            .contextMenu {
              Button(role: .destructive) {
                Task { await store.remove(item, from: current, model: model) }
              } label: {
                Label("max3.collections.removeItem", systemImage: "minus.circle")
              }
            }
            .accessibilityLabel(Text(verbatim: item.displayTitle))
          }
        }
        .padding(.horizontal, 3)
        .padding(.bottom, 24)
      }
    }
    .m3Background()
    .navigationTitle(Text(verbatim: current.name ?? String(localized: "max3.collections.untitled")))
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        Menu {
          Button {
            naming = .rename(current)
          } label: {
            Label("max3.collections.rename", systemImage: "pencil")
          }
          Button(role: .destructive) {
            confirmsDelete = true
          } label: {
            Label("max3.collections.delete", systemImage: "trash")
          }
        } label: {
          Label("max3.more", systemImage: "ellipsis")
        }
      }
    }
    .refreshable { await store.loadItems(current, model: model) }
    .task { await store.loadItems(current, model: model) }
    .m3CollectionNaming($naming, store: store, model: model)
    .confirmationDialog(
      Text("max3.collections.deleteConfirm \(current.name ?? "")"),
      isPresented: $confirmsDelete,
      titleVisibility: .visible
    ) {
      Button("max3.collections.delete", role: .destructive) {
        Task {
          if await store.delete(current, model: model) { dismiss() }
        }
      }
      Button("max3.cancel", role: .cancel) {}
    } message: {
      Text("max3.collections.deleteDetail")
    }
  }
}

// MARK: - Naming (create / rename)

enum M3CollectionNaming: Identifiable, Equatable {
  case create
  case rename(CollectionSummary)

  var id: String {
    switch self {
    case .create: "create"
    case .rename(let collection): "rename-\(collection.id)"
    }
  }
}

private struct M3CollectionNamingModifier: ViewModifier {
  @Binding var naming: M3CollectionNaming?
  let store: M3CollectionsStore
  let model: MaxAppModel
  var onCreated: ((CollectionSummary) -> Void)?

  @State private var name = ""

  func body(content: Content) -> some View {
    content
      .alert(
        title,
        isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })
      ) {
        TextField("max3.collections.namePlaceholder", text: $name)
          .submitLabel(.done)
        Button("max3.cancel", role: .cancel) {}
        Button(m3Key(isCreate, "max3.collections.create", "max3.collections.save")) {
          let request = naming
          let value = name
          Task {
            switch request {
            case .create:
              if let created = await store.create(name: value, model: model) { onCreated?(created) }
            case .rename(let collection):
              await store.rename(collection, to: value, model: model)
            case nil:
              break
            }
          }
        }
        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      .onChange(of: naming) { _, value in
        if case .rename(let collection) = value { name = collection.name ?? "" } else { name = "" }
      }
  }

  private var isCreate: Bool {
    if case .create = naming { return true }
    return false
  }

  private var title: LocalizedStringKey {
    isCreate ? "max3.collections.new" : "max3.collections.rename"
  }
}

extension View {
  func m3CollectionNaming(
    _ naming: Binding<M3CollectionNaming?>,
    store: M3CollectionsStore,
    model: MaxAppModel,
    onCreated: ((CollectionSummary) -> Void)? = nil
  ) -> some View {
    modifier(M3CollectionNamingModifier(naming: naming, store: store, model: model, onCreated: onCreated))
  }
}

// MARK: - Picker (player, Library)

/// Add to Collection: a new collection on top, then every collection with its
/// mosaic. Tapping adds and shows a check; the sheet stays for more.
struct M3CollectionPickerSheet: View {
  let item: MaxMediaItem

  @Environment(MaxAppModel.self) private var model
  @Environment(M3CollectionsStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var naming: M3CollectionNaming?
  @State private var busy: String?

  var body: some View {
    NavigationStack {
      List {
        Section {
          Button {
            naming = .create
          } label: {
            HStack(spacing: 12) {
              Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, height: 44)
                .background(MaxTokens.Role.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
              Text("max3.collections.new")
                .foregroundStyle(MaxTokens.Role.text)
            }
          }
          .buttonStyle(.plain)
        }
        let collections = store.collections(model)
        if !collections.isEmpty {
          Section {
            ForEach(collections) { collection in
              Button {
                add(to: collection)
              } label: {
                HStack(spacing: 12) {
                  M3CollectionMosaic(items: store.previews[collection.id] ?? [], cornerRadius: 10, gap: 1)
                    .frame(width: 44, height: 44)
                  VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: collection.name ?? String(localized: "max3.collections.untitled"))
                      .foregroundStyle(MaxTokens.Role.text)
                      .lineLimit(1)
                    if let count = store.count(collection) {
                      Text("max3.collections.count \(count)")
                        .font(.caption)
                        .foregroundStyle(MaxTokens.Role.text2)
                    }
                  }
                  Spacer(minLength: 8)
                  if busy == collection.id {
                    ProgressView()
                  } else if store.wasAdded(item, to: collection) {
                    Image(systemName: "checkmark.circle.fill")
                      .font(.system(size: 20))
                      .foregroundStyle(Color.accentColor)
                      .transition(.scale.combined(with: .opacity))
                  }
                }
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .disabled(busy != nil || store.wasAdded(item, to: collection))
            }
          } header: {
            Text("max3.library.section.collections")
          }
        }
      }
      .m3GroupedList()
      .navigationTitle(Text("max3.player.addToCollection"))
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
      .task { await store.loadPreviews(model: model) }
      .m3CollectionNaming($naming, store: store, model: model) { created in
        add(to: created)
      }
      .animation(MaxTokens.Motion.snappy, value: store.added)
    }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .accessibilityIdentifier("ui_player_collection_sheet")
  }

  private func add(to collection: CollectionSummary) {
    busy = collection.id
    Task {
      await store.add(item, to: collection, model: model)
      busy = nil
    }
  }
}
