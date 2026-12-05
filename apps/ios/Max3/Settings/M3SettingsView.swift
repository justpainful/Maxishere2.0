import SwiftUI

/// Every screen pushed inside the Profile & Settings sheet.
enum M3SettingsRoute: Hashable {
  case appearance
  case integrations
  case settings
  case mediaHealth
  case profile
  case transfers
  case channels
  case whatsNew
  case sharedSpaces
  case recentlyDeleted
  case plugins
  case doubleLock
  case storage
  case accounts
  case developer
  case collections
}

extension View {
  /// The Max 3 grouped-list look: role background, no Max 2 atmosphere.
  func m3GroupedList() -> some View {
    listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(MaxTokens.Role.background.ignoresSafeArea())
      .listSectionSpacing(22)
  }
}

/// Settings, Max 3: grouped sections, one setting per row, nothing crowded.
/// Every Max 2 setting now lives here (Storage, Accounts, Developer and the
/// interface rows), so there is no "Classic settings" any more.
struct M3SettingsView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @State private var health: M3MediaHealthState = .idle
  @State private var confirmsDemoReset = false

  private static let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]

  var body: some View {
    @Bindable var preferences = model.preferencesStore
    List {
      Section {
        Picker(selection: $preferences.playbackSpeed) {
          ForEach(Self.speeds, id: \.self) { speed in
            Text(verbatim: speed.formatted() + "\u{00D7}").tag(speed)
          }
        } label: {
          M3Row(symbol: "gauge.with.dots.needle.50percent", tint: .orange, titleKey: "settings.playback_speed")
        }
        Picker(selection: $preferences.controlsHideSeconds) {
          ForEach([2, 3, 5], id: \.self) { seconds in
            Text("max3.settings.seconds \(seconds)").tag(seconds)
          }
        } label: {
          M3Row(symbol: "eye.slash", tint: .gray, titleKey: "max3.settings.hideControls")
        }
        Toggle(isOn: $preferences.flowModeAutoAdvance) {
          M3Row(symbol: "forward.end", tint: .indigo, titleKey: "max3.settings.flowMode")
        }
      } header: {
        Text("max3.settings.section.playback")
      } footer: {
        Text("max3.settings.flowModeFooter")
      }

      Section {
        Picker(selection: $preferences.downloadNetworkPreference) {
          ForEach(DownloadNetworkPreference.allCases) { option in
            Text(option.titleKey).tag(option)
          }
        } label: {
          M3Row(symbol: "antenna.radiowaves.left.and.right", tint: .green, titleKey: "settings.download_network")
        }
        NavigationLink(value: M3SettingsRoute.transfers) {
          M3Row(symbol: "arrow.up.arrow.down", tint: .teal, titleKey: "max3.settings.transfers",
                value: activeTransfers)
        }
        NavigationLink(value: M3SettingsRoute.storage) {
          M3Row(symbol: "internaldrive", tint: .blue, titleKey: "max3.settings.storage",
                value: model.transferStore.usedBytes > 0 ? model.transferStore.usedBytes.byteString : nil)
        }
        .accessibilityIdentifier("ui_max3_storage_row")
      } header: {
        Text("max3.settings.section.downloads")
      }

      Section {
        Toggle(isOn: appLockBinding) {
          M3Row(symbol: "faceid", tint: .green, titleKey: "max3.settings.appLock")
        }
        NavigationLink(value: M3SettingsRoute.doubleLock) {
          M3Row(symbol: model.doubleLockStore.isEnabled ? "lock.shield.fill" : "lock.shield",
                tint: .blue, titleKey: "double_lock.title",
                value: model.doubleLockStore.isEnabled ? String(localized: "max3.settings.on") : String(localized: "max3.settings.off"))
        }
        .accessibilityIdentifier("ui_max3_double_lock_row")
        NavigationLink {
          PrivacyInformationView()
        } label: {
          M3Row(symbol: "hand.raised", tint: .gray, titleKey: "privacy.title")
        }
      } header: {
        Text("max3.settings.section.privacy")
      }

      Section {
        Picker(selection: $preferences.language) {
          ForEach(AppLanguage.allCases) { language in
            Text(language.titleKey).tag(language)
          }
        } label: {
          M3Row(symbol: "globe", tint: .blue, titleKey: "settings.language")
        }
        Picker(selection: $preferences.theme) {
          ForEach(AppTheme.allCases) { theme in
            Text(theme.titleKey).tag(theme)
          }
        } label: {
          M3Row(symbol: "swatchpalette", tint: .purple, titleKey: "max3.settings.classicTheme")
        }
        Toggle(isOn: $preferences.reduceBackgroundMotion) {
          M3Row(symbol: "figure.walk.motion", tint: .teal, titleKey: "settings.reduce_motion")
        }
      } header: {
        Text("max3.settings.section.language")
      } footer: {
        Text("max3.settings.classicThemeFooter")
      }

      Section {
        NavigationLink(value: M3SettingsRoute.accounts) {
          M3Row(symbol: "person.2.crop.square.stack", tint: .indigo, titleKey: "max3.settings.accounts",
                value: model.isDemoMode ? nil : "\(model.accountStore.accounts.count)")
        }
        NavigationLink(value: M3SettingsRoute.plugins) {
          M3Row(symbol: "puzzlepiece.extension", tint: .purple, titleKey: "max3.settings.plugins")
        }
        if showsDeveloper {
          NavigationLink(value: M3SettingsRoute.developer) {
            M3Row(symbol: "hammer", tint: .gray, titleKey: "settings.developer")
          }
        }
      } header: {
        Text("max3.settings.section.account")
      }

      Section {
        NavigationLink(value: M3SettingsRoute.mediaHealth) {
          M3Row(symbol: "stethoscope", tint: .pink, titleKey: "max3.settings.mediaHealth",
                value: health.summary)
        }
        .accessibilityIdentifier("ui_max3_media_health_row")
      } header: {
        Text("max3.settings.section.admin")
      } footer: {
        Text("max3.settings.mediaHealthFooter")
      }

      Section {
        NavigationLink(value: M3SettingsRoute.whatsNew) {
          M3Row(symbol: "sparkles", tint: .yellow, titleKey: "max3.settings.whatsNew")
        }
        M3Row(symbol: "info.circle", tint: .gray, titleKey: "settings.version", value: versionString)
        if model.isDemoMode {
          Button {
            confirmsDemoReset = true
          } label: {
            M3Row(symbol: "arrow.counterclockwise", tint: .orange, titleKey: "settings.demo_reset")
          }
          .buttonStyle(.plain)
        }
      } header: {
        Text("max3.settings.section.about")
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.all"))
    .navigationBarTitleDisplayMode(.inline)
    .task {
      if case .idle = health { health = await M3MediaHealthState.load(api: model.apiClient) }
    }
    .confirmationDialog("settings.demo_reset", isPresented: $confirmsDemoReset, titleVisibility: .visible) {
      Button("settings.demo_reset", role: .destructive) {
        Task { await model.resetDemo() }
      }
      Button("max3.cancel", role: .cancel) {}
    }
  }

  private var showsDeveloper: Bool {
    #if DEBUG
    return true
    #else
    return model.isDemoMode || model.isUITestMode
    #endif
  }

  private var versionString: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "3.0.0"
    let build = info?["CFBundleVersion"] as? String ?? ""
    return "\(version) (\(build))"
  }

  private var activeTransfers: String? {
    let count = model.transferStore.activeRecords.count
    return count > 0 ? "\(count)" : nil
  }

  private var appLockBinding: Binding<Bool> {
    Binding(
      get: { model.preferencesStore.appLockEnabled },
      set: { enabled in
        model.preferencesStore.appLockEnabled = enabled
        if enabled { model.appLockStore.grantForSetup() }
      }
    )
  }
}

// MARK: - Media Health (staff only, counts only)

enum M3MediaHealthState {
  case idle
  case loaded(MaxMediaHealthReport)
  case unavailable

  var summary: String? {
    switch self {
    case .loaded(let report): report.affected == 0 ? "0" : "\(report.affected)"
    default: nil
    }
  }

  static func load(api: any MaxService) async -> M3MediaHealthState {
    do {
      return .loaded(try await api.mediaHealth())
    } catch {
      return .unavailable
    }
  }
}

/// GET /admin/media-health: how many items have each problem, and a Repair
/// button (POST …/repair). Never a name, a key or an id: counts only.
struct M3MediaHealthView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @State private var state: M3MediaHealthState = .idle
  @State private var isRepairing = false
  @State private var queued: Int?
  @State private var repairFailed = false

  var body: some View {
    List {
      switch state {
      case .idle:
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
          .padding(.vertical, 24)
        }
      case .unavailable:
        Section {
          VStack(spacing: 10) {
            Image(systemName: "stethoscope")
              .font(.system(size: 34, weight: .light))
              .foregroundStyle(MaxTokens.Role.text3)
            Text("max3.health.unavailable")
              .font(.headline)
            Text("max3.health.unavailableDetail")
              .font(.subheadline)
              .foregroundStyle(MaxTokens.Role.text2)
              .multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 24)
        }
      case .loaded(let report):
        loaded(report)
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("max3.settings.mediaHealth"))
    .navigationBarTitleDisplayMode(.inline)
    .refreshable { await reload() }
    .task { if case .idle = state { await reload() } }
    .accessibilityIdentifier("ui_max3_media_health")
  }

  @ViewBuilder
  private func loaded(_ report: MaxMediaHealthReport) -> some View {
    Section {
      HStack(spacing: 16) {
        ZStack {
          Circle()
            .stroke(MaxTokens.Role.hairline, lineWidth: 8)
          Circle()
            .trim(from: 0, to: healthyFraction(report))
            .stroke(report.affected == 0 ? MaxTokens.Role.success : MaxTokens.Rating.mid,
                    style: StrokeStyle(lineWidth: 8, lineCap: .round))
            .rotationEffect(.degrees(-90))
          Image(systemName: report.affected == 0 ? "checkmark" : "wrench.and.screwdriver")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(report.affected == 0 ? MaxTokens.Role.success : MaxTokens.Rating.mid)
        }
        .frame(width: 62, height: 62)
        VStack(alignment: .leading, spacing: 3) {
          Text(m3Key(report.affected == 0, "max3.health.allGood", "max3.health.needsAttention \(report.affected)"))
            .font(.headline)
          Text("max3.health.checked \(report.total)")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
          if let date = M3Dates.parse(report.checkedAt) {
            Text(date, format: .relative(presentation: .named))
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text3)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(.vertical, 6)
    }

    let problems = report.counts.filter { $0.value > 0 }.sorted { $0.value > $1.value }
    if !problems.isEmpty {
      Section {
        ForEach(problems, id: \.key) { problem in
          HStack(spacing: 12) {
            Image(systemName: M3HealthProblem.symbol(problem.key))
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(.white)
              .frame(width: 29, height: 29)
              .background(M3HealthProblem.tint(problem.key).gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
              Text(M3HealthProblem.title(problem.key))
              if !report.repairable.contains(problem.key) {
                Text("max3.health.notRepairable")
                  .font(.caption)
                  .foregroundStyle(MaxTokens.Role.text3)
              }
            }
            Spacer(minLength: 8)
            Text(verbatim: "\(problem.value)")
              .font(.body.monospacedDigit())
              .foregroundStyle(MaxTokens.Role.text2)
          }
        }
      } header: {
        Text("max3.health.problems")
      }

      Section {
        Button {
          Task { await repair() }
        } label: {
          HStack {
            Spacer()
            if isRepairing {
              ProgressView()
            } else {
              Label("max3.health.repair", systemImage: "wrench.adjustable")
                .font(.headline)
            }
            Spacer()
          }
          .frame(height: 30)
        }
        .disabled(isRepairing || repairableCount(report) == 0)
        .accessibilityIdentifier("ui_max3_media_health_repair")
      } footer: {
        if let queued {
          Text("max3.health.queued \(queued)")
        } else if repairFailed {
          Text("max3.health.repairFailed")
        } else {
          Text("max3.health.repairFooter")
        }
      }
    }
  }

  private func healthyFraction(_ report: MaxMediaHealthReport) -> CGFloat {
    guard report.total > 0 else { return 1 }
    return CGFloat(report.total - report.affected) / CGFloat(report.total)
  }

  private func repairableCount(_ report: MaxMediaHealthReport) -> Int {
    report.counts.filter { report.repairable.contains($0.key) }.reduce(0) { $0 + $1.value }
  }

  private func reload() async {
    state = await M3MediaHealthState.load(api: model.apiClient)
  }

  private func repair() async {
    isRepairing = true
    repairFailed = false
    defer { isRepairing = false }
    do {
      let result = try await model.apiClient.repairMediaHealth(problems: nil)
      queued = result.totalQueued
      try? await Task.sleep(for: .seconds(2))
      await reload()
    } catch {
      repairFailed = true
    }
  }
}

enum M3HealthProblem {
  static func title(_ key: String) -> LocalizedStringKey {
    switch key {
    case "missingPoster": "max3.health.problem.missingPoster"
    case "unknownDuration": "max3.health.problem.unknownDuration"
    case "failedProcessing": "max3.health.problem.failedProcessing"
    case "probeFailed": "max3.health.problem.probeFailed"
    case "stuckProcessing": "max3.health.problem.stuckProcessing"
    case "unplayableFormat": "max3.health.problem.unplayableFormat"
    case "failedJobs": "max3.health.problem.failedJobs"
    case "stuckJobs": "max3.health.problem.stuckJobs"
    case "missingObject": "max3.health.problem.missingObject"
    default: "max3.health.problem.other"
    }
  }

  static func symbol(_ key: String) -> String {
    switch key {
    case "missingPoster": "photo.badge.exclamationmark"
    case "unknownDuration": "clock.badge.questionmark"
    case "failedProcessing", "probeFailed": "exclamationmark.triangle"
    case "stuckProcessing", "stuckJobs": "hourglass"
    case "unplayableFormat": "play.slash"
    case "failedJobs": "arrow.triangle.2.circlepath"
    case "missingObject": "questionmark.folder"
    default: "wrench"
    }
  }

  static func tint(_ key: String) -> Color {
    switch key {
    case "missingPoster": .purple
    case "unknownDuration": .orange
    case "failedProcessing", "probeFailed", "unplayableFormat": .red
    case "stuckProcessing", "stuckJobs": .yellow
    case "failedJobs": .blue
    default: .gray
    }
  }
}
