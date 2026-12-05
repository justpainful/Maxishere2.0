import SwiftUI

// Double Lock, Max 3: a calm lock screen with a round keypad, and a settings
// page that sets it up, changes the PIN or turns it off through the same
// keypad. PINs are 4 to 12 digits (DoubleLockStore validates).

// MARK: - Keypad

/// Entered digits as dots: at least four places, one more per digit after.
struct M3PinDots: View {
  let count: Int
  var shake = 0

  var body: some View {
    HStack(spacing: 14) {
      ForEach(0..<max(4, min(count, 12)), id: \.self) { index in
        Circle()
          .fill(index < count ? MaxTokens.Role.text : Color.clear)
          .overlay(Circle().strokeBorder(MaxTokens.Role.text.opacity(0.55), lineWidth: 1.2))
          .frame(width: 13, height: 13)
          .animation(MaxTokens.Motion.snappy, value: count)
      }
    }
    .frame(height: 20)
    .keyframeAnimator(initialValue: CGFloat(0), trigger: shake) { content, offset in
      content.offset(x: offset)
    } keyframes: { _ in
      KeyframeTrack {
        LinearKeyframe(-10, duration: 0.06)
        LinearKeyframe(10, duration: 0.08)
        LinearKeyframe(-7, duration: 0.08)
        LinearKeyframe(5, duration: 0.07)
        SpringKeyframe(0, duration: 0.2)
      }
    }
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("max3.lock.entered \(count)"))
    .accessibilityIdentifier("double-lock.pin")
  }
}

/// The round keypad: 1-9, then [extra] 0 [delete]. Digits stay left to right
/// in both languages, like the system passcode screen.
struct M3PinPad: View {
  @Binding var pin: String
  var maxLength = 12
  var extra: (symbol: String, label: LocalizedStringKey, action: () -> Void)? = nil
  var onChange: () -> Void = {}

  private let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

  var body: some View {
    VStack(spacing: 16) {
      ForEach(rows, id: \.self) { row in
        HStack(spacing: 26) {
          ForEach(row, id: \.self) { digit in key(digit) }
        }
      }
      HStack(spacing: 26) {
        if let extra {
          Button(action: extra.action) {
            Image(systemName: extra.symbol)
              .font(.system(size: 26, weight: .regular))
              .frame(width: 76, height: 76)
              .contentShape(Circle())
          }
          .buttonStyle(M3PressStyle(scale: 0.92))
          .foregroundStyle(MaxTokens.Role.text)
          .accessibilityLabel(Text(extra.label))
        } else {
          Color.clear.frame(width: 76, height: 76)
        }
        key("0")
        Button {
          guard !pin.isEmpty else { return }
          pin.removeLast()
          onChange()
        } label: {
          Image(systemName: "delete.backward")
            .font(.system(size: 22, weight: .regular))
            .frame(width: 76, height: 76)
            .contentShape(Circle())
        }
        .buttonStyle(M3PressStyle(scale: 0.92))
        .foregroundStyle(MaxTokens.Role.text)
        .opacity(pin.isEmpty ? 0.3 : 1)
        .disabled(pin.isEmpty)
        .accessibilityLabel(Text("max3.lock.delete"))
      }
    }
    .environment(\.layoutDirection, .leftToRight)
    .sensoryFeedback(.selection, trigger: pin.count)
  }

  private func key(_ digit: String) -> some View {
    Button {
      guard pin.count < maxLength else { return }
      pin.append(digit)
      onChange()
    } label: {
      Text(verbatim: digit)
        .font(.system(size: 32, weight: .regular, design: .rounded))
        .foregroundStyle(MaxTokens.Role.text)
        .frame(width: 76, height: 76)
        .background(MaxTokens.Role.surface2, in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(M3PressStyle(scale: 0.92))
    .accessibilityIdentifier("double-lock.key.\(digit)")
  }
}

extension DoubleLockStore {
  var biometrySymbol: String {
    switch biometry {
    case .faceID: "faceid"
    case .touchID: "touchid"
    case .none: "lock"
    }
  }
}

// MARK: - Gate

/// The lock screen. `preview` (demo screenshots) shows it without a lock.
struct M3DoubleLockGate: View {
  var preview = false

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.dismiss) private var dismiss
  @State private var pin = ""
  @State private var shake = 0

  private var store: DoubleLockStore { model.doubleLockStore }

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 24)
      VStack(spacing: 14) {
        Image(systemName: "lock.fill")
          .font(.system(size: 26, weight: .semibold))
          .foregroundStyle(customize.accent.onAccent)
          .frame(width: 64, height: 64)
          .background(customize.accentColor, in: Circle())
          .symbolEffect(.bounce, value: shake)
        VStack(spacing: 6) {
          Text("double_lock.locked.title")
            .font(.title2.weight(.semibold))
            .foregroundStyle(MaxTokens.Role.text)
          Text("max3.lock.enterPIN")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
            .multilineTextAlignment(.center)
        }
        M3PinDots(count: pin.count, shake: shake)
          .padding(.top, 10)
        Text(verbatim: store.failure?.message ?? " ")
          .font(.footnote)
          .foregroundStyle(MaxTokens.Role.danger)
          .frame(height: 18)
      }
      .padding(.horizontal, 32)

      Spacer(minLength: 20)

      M3PinPad(
        pin: $pin,
        extra: biometricKey,
        onChange: { if store.failure != nil { store.clearFailure() } }
      )

      Button {
        unlock()
      } label: {
        Group {
          if store.isAuthenticating {
            ProgressView().tint(customize.accent.onAccent)
          } else {
            Text("double_lock.unlock")
          }
        }
        .font(.headline)
        .foregroundStyle(customize.accent.onAccent)
        .frame(width: 228, height: 50)
        .background(customize.accentColor, in: Capsule())
      }
      .buttonStyle(M3PressStyle())
      .disabled(pin.count < 4 || store.isAuthenticating)
      .opacity(pin.count < 4 ? 0.4 : 1)
      .padding(.top, 26)
      .accessibilityIdentifier("double-lock.unlock")

      Spacer(minLength: 28)
    }
    // Keeps the keypad close to the prompt on tall iPad screens.
    .frame(maxWidth: 460, maxHeight: 820)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(MaxTokens.Role.background.ignoresSafeArea())
    .overlay(alignment: .topTrailing) {
      if preview {
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark")
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 40, height: 40)
        }
        .foregroundStyle(MaxTokens.Role.text)
        .m3GlassCapsule(interactive: true)
        .padding(16)
        .accessibilityLabel(Text("max3.close"))
      }
    }
    .onAppear {
      if preview { pin = "12" }
    }
    .accessibilityIdentifier("double-lock.gate")
  }

  private var biometricKey: (symbol: String, label: LocalizedStringKey, action: () -> Void)? {
    guard store.biometricsEnabled || preview, store.biometry != .none || preview else { return nil }
    return (
      symbol: store.biometry == .touchID ? "touchid" : "faceid",
      label: "double_lock.unlock_biometrics",
      action: {
        guard !preview else { return }
        Task {
          _ = await store.unlockWithBiometrics(reason: String(localized: "double_lock.biometric_reason"))
        }
      }
    )
  }

  private func unlock() {
    guard !preview else {
      pin = ""
      return
    }
    let entered = pin
    Task {
      if await store.unlock(pin: entered) {
        pin = ""
      } else {
        pin = ""
        shake += 1
      }
    }
  }
}

// MARK: - Settings

/// Double Lock settings: one calm card that says what it does, then the
/// controls. Setting up, changing and turning off use the keypad sheet.
struct M3DoubleLockSettingsView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @State private var flow: M3PinFlow?

  private var store: DoubleLockStore { model.doubleLockStore }

  var body: some View {
    List {
      Section {
        VStack(spacing: 12) {
          Image(systemName: store.isEnabled ? "lock.shield.fill" : "lock.shield")
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(store.isEnabled ? MaxTokens.Role.success : customize.accentColor)
            .frame(width: 64, height: 64)
            .background((store.isEnabled ? MaxTokens.Role.success : customize.accentColor).opacity(0.14), in: Circle())
          VStack(spacing: 4) {
            Text(m3Key(store.isEnabled, "max3.lock.onTitle", "max3.lock.offTitle"))
              .font(.headline)
            Text("max3.lock.explain")
              .font(.subheadline)
              .foregroundStyle(MaxTokens.Role.text2)
              .multilineTextAlignment(.center)
              .fixedSize(horizontal: false, vertical: true)
          }
          if !store.isEnabled {
            Button {
              flow = .setup
            } label: {
              Text("max3.lock.setUp")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(customize.accent.onAccent)
                .padding(.horizontal, 22)
                .frame(height: 40)
                .background(customize.accentColor, in: Capsule())
            }
            .buttonStyle(M3PressStyle())
            .padding(.top, 2)
            .accessibilityIdentifier("ui_max3_lock_setup")
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
      }

      if store.isEnabled {
        Section {
          Picker(selection: timeoutBinding) {
            ForEach(DoubleLockTimeout.allCases) { timeout in
              Text(Self.timeoutKey(timeout)).tag(timeout)
            }
          } label: {
            M3Row(symbol: "timer", tint: .orange, titleKey: "double_lock.timeout")
          }
          Toggle(isOn: biometricsBinding) {
            M3Row(symbol: store.biometrySymbol, tint: .green, titleKey: "double_lock.biometrics")
          }
          .disabled(store.biometry == .none)
        }

        Section {
          Button {
            store.lock()
          } label: {
            M3Row(symbol: "lock.fill", tint: .blue, titleKey: "double_lock.lock_now")
          }
          .buttonStyle(.plain)
          Button {
            flow = .change
          } label: {
            M3Row(symbol: "key", tint: .gray, titleKey: "double_lock.change_pin")
          }
          .buttonStyle(.plain)
        }

        Section {
          Button {
            flow = .disable
          } label: {
            M3Row(symbol: "lock.open", tint: .red, titleKey: "double_lock.disable")
          }
          .buttonStyle(.plain)
        }
      }
    }
    .m3GroupedList()
    .navigationTitle(Text("double_lock.title"))
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $flow) { flow in
      M3PinFlowSheet(flow: flow)
    }
    .accessibilityIdentifier("ui_double_lock_settings")
  }

  static func timeoutKey(_ timeout: DoubleLockTimeout) -> LocalizedStringKey {
    switch timeout {
    case .immediately: "double_lock.timeout.0"
    case .oneMinute: "double_lock.timeout.60"
    case .fiveMinutes: "double_lock.timeout.300"
    case .fifteenMinutes: "double_lock.timeout.900"
    case .oneHour: "double_lock.timeout.3600"
    }
  }

  private var timeoutBinding: Binding<DoubleLockTimeout> {
    Binding(get: { store.lockTimeout }, set: { store.lockTimeout = $0 })
  }

  private var biometricsBinding: Binding<Bool> {
    Binding(get: { store.biometricsEnabled }, set: { store.setBiometricsEnabled($0) })
  }
}

enum M3PinFlow: String, Identifiable {
  case setup, change, disable
  var id: String { rawValue }
}

/// One keypad, several steps: current PIN (change / turn off), new PIN,
/// confirm it. Biometrics are offered at the end of setup.
struct M3PinFlowSheet: View {
  let flow: M3PinFlow

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.dismiss) private var dismiss

  private enum Step { case current, new, confirm }

  @State private var step: Step = .new
  @State private var pin = ""
  @State private var current = ""
  @State private var newPIN = ""
  @State private var message: LocalizedStringKey?
  @State private var shake = 0
  @State private var useBiometrics = true

  private var store: DoubleLockStore { model.doubleLockStore }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        Spacer(minLength: 12)
        VStack(spacing: 8) {
          Text(title)
            .font(.title3.weight(.semibold))
          Text(message ?? "max3.lock.pinRule")
            .font(.footnote)
            .foregroundStyle(message == nil ? MaxTokens.Role.text2 : MaxTokens.Role.danger)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        M3PinDots(count: pin.count, shake: shake)
          .padding(.top, 18)
        Spacer(minLength: 18)
        M3PinPad(pin: $pin, onChange: { message = nil })
        if flow == .setup, step == .confirm, store.biometry != .none {
          Toggle(isOn: $useBiometrics) {
            Label("double_lock.biometrics", systemImage: store.biometrySymbol)
          }
          .padding(.horizontal, 40)
          .padding(.top, 18)
        }
        Button {
          next()
        } label: {
          Text(m3Key(step == .confirm || flow == .disable, "max3.lock.done", "max3.lock.next"))
            .font(.headline)
            .foregroundStyle(customize.accent.onAccent)
            .frame(width: 228, height: 50)
            .background(customize.accentColor, in: Capsule())
        }
        .buttonStyle(M3PressStyle())
        .disabled(pin.count < 4 || store.isAuthenticating)
        .opacity(pin.count < 4 ? 0.4 : 1)
        .padding(.top, 22)
        Spacer(minLength: 20)
      }
      .frame(maxWidth: .infinity)
      .background(MaxTokens.Role.background.ignoresSafeArea())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("max3.cancel") { dismiss() }
        }
      }
    }
    .onAppear { step = flow == .setup ? .new : .current }
    .presentationDetents([.large])
  }

  private var title: LocalizedStringKey {
    switch step {
    case .current: "double_lock.current_pin"
    case .new: "double_lock.new_pin"
    case .confirm: "double_lock.confirm_pin"
    }
  }

  private func next() {
    let entered = pin
    pin = ""
    switch step {
    case .current:
      current = entered
      if flow == .disable {
        Task {
          if await store.disable(pin: entered) { dismiss() } else { fail("double_lock.error.invalid_pin") }
        }
      } else {
        step = .new
      }
    case .new:
      newPIN = entered
      step = .confirm
    case .confirm:
      guard entered == newPIN else {
        step = .new
        fail("double_lock.pin_mismatch")
        return
      }
      Task {
        let ok: Bool
        if flow == .setup {
          ok = await store.configure(pin: entered, enableBiometrics: useBiometrics && store.biometry != .none)
        } else {
          ok = await store.changePIN(currentPIN: current, newPIN: entered)
        }
        if ok {
          dismiss()
        } else {
          step = flow == .setup ? .new : .current
          fail("double_lock.error.invalid_pin")
        }
      }
    }
  }

  private func fail(_ key: LocalizedStringKey) {
    message = key
    shake += 1
  }
}
