import Foundation

/// Syncs Customize (and the Home layout) through GET/PUT /api/v2/me/preferences.
/// Local UserDefaults stay the source of truth on the device; when the server
/// does not offer the endpoint yet (404 / 501, demo world) nothing happens.
/// A stale revision (409) re-reads the server document, keeps the local
/// values on top, and retries once.
@MainActor
final class MaxPreferencesSync {
  private var revision = 0
  private var available = false
  private var isApplying = false
  private var pushTask: Task<Void, Never>?
  private var lastPushed: String?

  func pull(api: any MaxService, customize: MaxCustomizeStore, layout: MaxHomeLayoutStore) async {
    do {
      let document = try await api.preferencesDocument()
      available = true
      revision = document.revision
      guard document.revision > 0 else { return }
      isApplying = true
      customize.apply(document.preferences)
      layout.apply(document.preferences)
      isApplying = false
      lastPushed = Self.signature(customize: customize, layout: layout)
    } catch {
      available = false
    }
  }

  func schedulePush(api: any MaxService, customize: MaxCustomizeStore, layout: MaxHomeLayoutStore) {
    guard available, !isApplying else { return }
    let signature = Self.signature(customize: customize, layout: layout)
    guard signature != lastPushed else { return }
    pushTask?.cancel()
    pushTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1.5))
      guard !Task.isCancelled, let self else { return }
      await self.push(api: api, customize: customize, layout: layout, retry: true)
    }
  }

  private func push(api: any MaxService, customize: MaxCustomizeStore, layout: MaxHomeLayoutStore, retry: Bool) async {
    var document = customize.syncDocument
    document.merge(layout.syncDocument) { _, new in new }
    do {
      let saved = try await api.savePreferencesDocument(document, revision: revision)
      revision = saved.revision
      lastPushed = Self.signature(customize: customize, layout: layout)
    } catch MaxAPIError.server(let status, _) where status == 409 && retry {
      if let current = try? await api.preferencesDocument() {
        revision = current.revision
        await push(api: api, customize: customize, layout: layout, retry: false)
      }
    } catch {
      // Stays local; the next change tries again.
    }
  }

  static func signature(customize: MaxCustomizeStore, layout: MaxHomeLayoutStore) -> String {
    var document = customize.syncDocument
    document.merge(layout.syncDocument) { _, new in new }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return (try? encoder.encode(document)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
  }
}

extension MaxCustomizeStore {
  var syncDocument: [String: JSONValue] {
    [
      "accent": .string(accent.rawValue),
      "appearance": .string(appearance.rawValue),
      "glass": .string(glass.rawValue),
      "density": .string(density.rawValue),
      "textSize": .string(textSize.rawValue),
      "motion": .string(motion.rawValue),
      "placeOrder": .array(tabOrder.map { JSONValue.string($0.rawValue) }),
      "hiddenPlaces": .array(hiddenTabs.map(\.rawValue).sorted().map { JSONValue.string($0) }),
    ]
  }

  func apply(_ document: [String: JSONValue]) {
    if case .string(let value)? = document["accent"], let parsed = MaxAccent(rawValue: value) { accent = parsed }
    if case .string(let value)? = document["appearance"], let parsed = MaxAppearance(rawValue: value) { appearance = parsed }
    if case .string(let value)? = document["glass"], let parsed = MaxGlassIntensity(rawValue: value) { glass = parsed }
    if case .string(let value)? = document["density"], let parsed = MaxDensity(rawValue: value) { density = parsed }
    if case .string(let value)? = document["textSize"], let parsed = MaxTextSize(rawValue: value) { textSize = parsed }
    if case .string(let value)? = document["motion"], let parsed = MaxMotionPreference(rawValue: value) { motion = parsed }
    if case .array(let values)? = document["placeOrder"] {
      let places = values.compactMap { value -> MaxPlace? in
        if case .string(let raw) = value { return MaxPlace(rawValue: raw) }
        return nil
      }
      if !places.isEmpty {
        var order: [MaxPlace] = []
        for place in places + MaxPlace.defaultOrder where !order.contains(place) { order.append(place) }
        tabOrder = order
      }
    }
    if case .array(let values)? = document["hiddenPlaces"] {
      hiddenTabs = Set(values.compactMap { value -> MaxPlace? in
        if case .string(let raw) = value { return MaxPlace(rawValue: raw) }
        return nil
      })
    }
  }
}

extension MaxHomeLayoutStore {
  var syncDocument: [String: JSONValue] {
    [
      "homeWidgets": .array(widgets.map { widget -> JSONValue in
        .object(["kind": .string(widget.kind.rawValue), "size": .string(widget.size.rawValue)])
      }),
    ]
  }

  func apply(_ document: [String: JSONValue]) {
    guard case .array(let values)? = document["homeWidgets"] else { return }
    let parsed = values.compactMap { value -> MaxWidgetInstance? in
      guard case .object(let object) = value,
            case .string(let kindRaw)? = object["kind"], let kind = MaxWidgetKind(rawValue: kindRaw),
            case .string(let sizeRaw)? = object["size"], let size = MaxWidgetSize(rawValue: sizeRaw) else {
        return nil
      }
      return MaxWidgetInstance(kind: kind, size: size)
    }
    if !parsed.isEmpty { widgets = parsed }
  }
}
