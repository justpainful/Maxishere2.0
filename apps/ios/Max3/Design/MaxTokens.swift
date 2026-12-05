import SwiftUI
import UIKit

/// Max 3 design tokens, hand-mirrored from `packages/design/tokens.json`
/// (Symbolic role colours + the Max layer: accents, duo, rating, springs, widget,
/// island). Every Max 3 screen reads colour, radius and motion from here.
enum MaxTokens {
  // MARK: Role colours (light / dark)

  enum Role {
    static let background = MaxTokens.dynamic(light: 0xF8F8FA, dark: 0x171719)
    static let surface = MaxTokens.dynamic(light: 0xFDFDFD, dark: 0x202023)
    static let surface2 = MaxTokens.dynamic(light: 0xEFEFF1, dark: 0x29292D)
    static let group = MaxTokens.dynamic(light: 0xEFEFF1, dark: 0x29292D)
    static let sidebar = MaxTokens.dynamic(light: 0xF4F4F6, dark: 0x202023)
    static let text = MaxTokens.dynamic(light: 0x1D1D1F, dark: 0xF5F5F7)
    static let text2 = MaxTokens.dynamic(light: 0x6E6E73, dark: 0xAEAEB2)
    static let text3 = MaxTokens.dynamic(light: 0x8E8E93, dark: 0x8E8E93)
    static let hairline = MaxTokens.dynamic(light: 0xE4E4E4, dark: 0x333333)
    static let hairlineStrong = MaxTokens.dynamic(light: 0xCFCFCF, dark: 0x474747)
    static let segTrack = MaxTokens.dynamic(light: 0xE4E4E7, dark: 0x2C2C30)
    static let danger = MaxTokens.dynamic(light: 0xD70015, dark: 0xFF453A)
    static let success = MaxTokens.dynamic(light: 0x2FA66B, dark: 0x45BF82)
    static let warning = MaxTokens.dynamic(light: 0xE0A000, dark: 0xE0A000)
    static let cardBorder = MaxTokens.dynamic(light: 0xE6E6E6, dark: 0x363636)
  }

  // MARK: Max brand

  enum Brand {
    /// Max 3 identity colour (the "Match" mark). Yellow stays as the legacy brand and an accent choice.
    static let lavender = Color(hex: 0xC6A4F8)
    static let yellow = Color(hex: 0xFEC104)
    static let ink = Color(hex: 0x111010)
  }

  // MARK: Duo (the two judges)

  enum Duo {
    static let me = MaxTokens.dynamic(light: 0x007AFF, dark: 0x0A84FF)
    static let partner = MaxTokens.dynamic(light: 0xFF2D55, dark: 0xFF375F)
    static let both = MaxTokens.dynamic(light: 0x7B5CF0, dark: 0xC6A4F8)
  }

  // MARK: Rating colours (1-10)

  enum Rating {
    static let low = Color(hex: 0xFF453A)
    static let mid = Color(hex: 0xFF9F0A)
    static let high = Color(hex: 0x30D158)
    static let top = Color(hex: 0xFEC104)

    /// 1-4 low, 5-6 mid, 7-8 high, 9-10 top.
    static func color(for score: Int?) -> Color {
      guard let score else { return Color.secondary }
      switch score {
      case ...4: return low
      case 5...6: return mid
      case 7...8: return high
      default: return top
      }
    }
  }

  // MARK: Radii

  enum Radius {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 6
    static let md: CGFloat = 8
    static let control: CGFloat = 9
    static let surface: CGFloat = 10
    static let group: CGFloat = 12
    static let card: CGFloat = 16
    static let popover: CGFloat = 16
    static let panel: CGFloat = 18
    static let sheet: CGFloat = 22
    static let widget: CGFloat = 22
    static let island: CGFloat = 28
  }

  // MARK: Sizes

  enum Size {
    static let control: CGFloat = 36
    static let row: CGFloat = 44
    static let widgetGap: CGFloat = 14
    static let islandHeight: CGFloat = 36
  }

  // MARK: Motion (docs/design/MOTION_REFERENCE.md part 2)

  enum Motion {
    static let press = Animation.spring(response: 0.18, dampingFraction: 1)
    static let release = Animation.spring(response: 0.30, dampingFraction: 0.85)
    static let snappy = Animation.snappy(duration: 0.32)
    static let smooth = Animation.smooth(duration: 0.45)
    static let bouncy = Animation.bouncy(duration: 0.5, extraBounce: 0.05)
    static let morph = Animation.spring(response: 0.38, dampingFraction: 0.75)
    static let lens = Animation.spring(response: 0.35, dampingFraction: 0.80)
    static let popover = Animation.spring(response: 0.30, dampingFraction: 0.82)
    static let island = Animation.spring(response: 0.45, dampingFraction: 0.78)
    static let pop = Animation.spring(response: 0.45, dampingFraction: 0.60)
    static let hover = Animation.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.11)
    static let tab = Animation.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.16)
    static let popoverFade = Animation.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.18)
    static let selection = Animation.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.22)
    static let swapIn = Animation.easeOut(duration: 0.16).delay(0.05)

    static func stagger(_ index: Int) -> Animation {
      .easeOut(duration: 0.15).delay(Double(min(index, 5)) * 0.03)
    }
  }

  // MARK: Player

  enum Player {
    static let ambientBlur: CGFloat = 48
    /// Light enough that the backdrop reads as the frame's own light spilling
    /// out (Apple's ambient mode), not as a dark band above and below it.
    static let ambientDim: Double = 0.3
    static let ambientSaturation: Double = 1.25
  }

  // MARK: Helpers

  static func dynamic(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: UIColor { traits in
      UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
    })
  }
}

extension Color {
  init(hex: UInt32, opacity: Double = 1) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: opacity
    )
  }
}

extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255,
      green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
