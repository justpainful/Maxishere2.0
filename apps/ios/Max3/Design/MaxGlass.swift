import SwiftUI

// MARK: - Glass (chrome only)

/// Liquid Glass for chrome, honouring Customize > Glass (clear / regular /
/// tinted / solid) and Reduce Transparency.
struct M3GlassModifier<S: Shape>: ViewModifier {
  let shape: S
  var interactive: Bool = false
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  @ViewBuilder
  func body(content: Content) -> some View {
    if reduceTransparency || customize.glass == .solid {
      content
        .background(MaxTokens.Role.surface, in: shape)
        .overlay(shape.stroke(MaxTokens.Role.hairline, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
    } else {
      content.glassEffect(glass, in: shape)
    }
  }

  private var glass: Glass {
    var base: Glass
    switch customize.glass {
    case .clear: base = .clear
    case .regular, .solid: base = .regular
    case .tinted: base = .regular.tint(customize.accentColor.opacity(0.22))
    }
    return interactive ? base.interactive() : base
  }
}

extension View {
  func m3Glass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
    modifier(M3GlassModifier(shape: shape, interactive: interactive))
  }

  func m3GlassCapsule(interactive: Bool = false) -> some View {
    modifier(M3GlassModifier(shape: Capsule(style: .continuous), interactive: interactive))
  }
}

// MARK: - Press

/// Press is immediate and small (0.97, under 100 ms); the release springs back.
struct M3PressStyle: ButtonStyle {
  var scale: CGFloat = 0.97

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? scale : 1)
      .animation(configuration.isPressed ? MaxTokens.Motion.press : MaxTokens.Motion.release,
                 value: configuration.isPressed)
  }
}

// MARK: - Cards and groups

/// Solid content card (glass is for chrome only).
struct M3Card<Content: View>: View {
  var radius: CGFloat = MaxTokens.Radius.card
  var padding: CGFloat = 14
  @ViewBuilder var content: Content

  var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(MaxTokens.Role.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(MaxTokens.Role.cardBorder.opacity(0.6), lineWidth: 0.5)
      )
  }
}

/// Section headers are text only: small, semibold, secondary.
struct M3SectionHeader: View {
  let titleKey: LocalizedStringKey
  var trailing: LocalizedStringKey? = nil
  var action: (() -> Void)? = nil

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(titleKey)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(MaxTokens.Role.text2)
        .textCase(nil)
      Spacer(minLength: 8)
      if let trailing, let action {
        Button(trailing, action: action)
          .font(.subheadline.weight(.medium))
          .buttonStyle(.borderless)
      }
    }
    .padding(.horizontal, 4)
  }
}

// MARK: - Segmented control with a sliding lens

/// Choices are a track with one sliding lens (never resting between two).
struct M3SegmentedLens<Value: Hashable>: View {
  let options: [Value]
  @Binding var selection: Value
  let title: (Value) -> LocalizedStringKey
  var symbol: ((Value) -> String)? = nil

  @Namespace private var lensSpace
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 0) {
      ForEach(options, id: \.self) { option in
        let isOn = option == selection
        Button {
          guard option != selection else { return }
          withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.lens) {
            selection = option
          }
        } label: {
          HStack(spacing: 5) {
            if let symbol {
              Image(systemName: symbol(option))
                .font(.footnote.weight(.semibold))
            }
            Text(title(option))
              .font(.footnote.weight(.semibold))
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
          .foregroundStyle(isOn ? MaxTokens.Role.text : MaxTokens.Role.text2)
          .frame(maxWidth: .infinity)
          .frame(height: 30)
          .background {
            if isOn {
              Capsule(style: .continuous)
                .fill(MaxTokens.dynamic(light: 0xFDFDFD, dark: 0x4A4A4A))
                .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                .matchedGeometryEffect(id: "lens", in: lensSpace)
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
      }
    }
    .padding(3)
    .background(MaxTokens.Role.segTrack, in: Capsule(style: .continuous))
    .sensoryFeedback(.selection, trigger: selection)
  }
}

// MARK: - Capsule group of related icon buttons

struct M3CapsuleButton: Identifiable {
  let id: String
  let symbol: String
  let labelKey: LocalizedStringKey
  var isOn: Bool = false
  var tint: Color? = nil
  let action: () -> Void
}

/// Related buttons share ONE glass capsule with thin separators.
struct M3CapsuleGroup: View {
  let buttons: [M3CapsuleButton]
  var height: CGFloat = 40

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(buttons.enumerated()), id: \.element.id) { index, button in
        if index > 0 {
          Rectangle()
            .fill(MaxTokens.Role.hairlineStrong.opacity(0.6))
            .frame(width: 0.5, height: height * 0.45)
        }
        Button(action: button.action) {
          Image(systemName: button.symbol)
            .font(.system(size: 17, weight: .medium))
            .symbolVariant(button.isOn ? .fill : .none)
            .foregroundStyle(button.isOn ? (button.tint ?? Color.accentColor) : MaxTokens.Role.text)
            .frame(width: height + 4, height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(M3PressStyle(scale: 0.9))
        .accessibilityLabel(Text(button.labelKey))
      }
    }
    .padding(.horizontal, 4)
    .m3GlassCapsule(interactive: true)
  }
}

// MARK: - Avatar

struct M3Avatar: View {
  let url: URL?
  let name: String
  var size: CGFloat = 32
  var ring: Color? = nil

  var body: some View {
    ZStack {
      Circle().fill(gradient)
      Text(initials)
        .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
      if let url {
        MaxAsyncImage(url: url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.clear
        }
        .clipShape(Circle())
      }
    }
    .frame(width: size, height: size)
    .overlay {
      if let ring {
        Circle().strokeBorder(ring, lineWidth: max(1.5, size * 0.06))
      }
    }
    .accessibilityHidden(true)
  }

  private var initials: String {
    let parts = name.split(separator: " ").prefix(2)
    let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
    return letters.isEmpty ? "?" : letters.uppercased()
  }

  private var gradient: LinearGradient {
    let hue = Double(abs(name.hashValueStable) % 360) / 360
    return LinearGradient(
      colors: [Color(hue: hue, saturation: 0.55, brightness: 0.85),
               Color(hue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.65)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }
}

extension String {
  /// A hash that is stable across launches (String.hashValue is seeded per process).
  var hashValueStable: Int {
    var hash: UInt64 = 5381
    for byte in utf8 { hash = (hash &* 33) &+ UInt64(byte) }
    return Int(truncatingIfNeeded: hash & 0x7FFF_FFFF)
  }
}
