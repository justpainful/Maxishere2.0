import SwiftUI

/// The 1-10 rating dial: ten segments on a 270° arc, coloured by score
/// (low red, mid orange, high green, 9-10 Max yellow). Drag around it or tap a
/// segment; every tick gives a selection haptic. VoiceOver adjusts it with
/// swipe up / down.
struct RatingDial: View {
  @Binding var value: Int?
  var range: ClosedRange<Int> = 1...10
  var size: CGFloat = 240
  var lineWidth: CGFloat = 16
  /// Shown faintly on the track: the other judge's score, after you have rated.
  var ghost: Int? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private let startAngle: Double = 135
  private let sweep: Double = 270
  private var count: Int { range.count }
  private var step: Double { sweep / Double(count) }

  var body: some View {
    ZStack {
      ForEach(Array(range.enumerated()), id: \.element) { index, score in
        segment(index: index)
          .stroke(color(forSegment: score), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
          .animation(reduceMotion ? nil : MaxTokens.Motion.snappy, value: value)
      }
      if let ghost, range.contains(ghost) {
        Circle()
          .fill(MaxTokens.Duo.partner.opacity(0.9))
          .frame(width: lineWidth * 0.7, height: lineWidth * 0.7)
          .position(point(for: ghost, in: size))
      }
      if let value, range.contains(value) {
        Circle()
          .fill(.white)
          .overlay(Circle().strokeBorder(MaxTokens.Rating.color(for: value), lineWidth: 3))
          .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
          .frame(width: lineWidth + 12, height: lineWidth + 12)
          .position(point(for: value, in: size))
          .animation(reduceMotion ? nil : MaxTokens.Motion.snappy, value: value)
      }
      VStack(spacing: 0) {
        Text(value.map { "\($0)" } ?? "–")
          .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(value.map { MaxTokens.Rating.color(for: $0) } ?? MaxTokens.Role.text3)
          .contentTransition(.numericText(value: Double(value ?? 0)))
          .animation(reduceMotion ? nil : MaxTokens.Motion.snappy, value: value)
        Text(verbatim: "/ \(range.upperBound)")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(MaxTokens.Role.text2)
      }
    }
    .frame(width: size, height: size)
    .environment(\.layoutDirection, .leftToRight)
    .contentShape(Circle())
    .gesture(
      DragGesture(minimumDistance: 0)
        .onChanged { drag in
          let score = score(at: drag.location)
          if score != value { value = score }
        }
    )
    .sensoryFeedback(.selection, trigger: value)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("max3.duo.dial.label"))
    .accessibilityValue(Text(value.map { "\($0)" } ?? "–"))
    .accessibilityAdjustableAction { direction in
      let current = value ?? (range.lowerBound - 1)
      switch direction {
      case .increment: value = min(current + 1, range.upperBound)
      case .decrement: value = max(current - 1, range.lowerBound)
      @unknown default: break
      }
    }
    .accessibilityIdentifier("ui_max3_rating_dial")
  }

  private func color(forSegment score: Int) -> Color {
    guard let value, score <= value else { return MaxTokens.Role.segTrack }
    return MaxTokens.Rating.color(for: value)
  }

  private func segment(index: Int) -> Path {
    let gap = 3.0
    let from = startAngle + Double(index) * step + gap / 2
    let to = startAngle + Double(index + 1) * step - gap / 2
    var path = Path()
    let radius = (size - lineWidth) / 2 - 8
    path.addArc(
      center: CGPoint(x: size / 2, y: size / 2),
      radius: radius,
      startAngle: .degrees(from),
      endAngle: .degrees(to),
      clockwise: false
    )
    return path
  }

  private func point(for score: Int, in size: CGFloat) -> CGPoint {
    let index = Double(score - range.lowerBound)
    let angle = (startAngle + (index + 0.5) * step) * .pi / 180
    let radius = (size - lineWidth) / 2 - 8
    return CGPoint(x: size / 2 + cos(angle) * radius, y: size / 2 + sin(angle) * radius)
  }

  private func score(at location: CGPoint) -> Int {
    let dx = location.x - size / 2
    let dy = location.y - size / 2
    var angle = atan2(dy, dx) * 180 / .pi
    if angle < 0 { angle += 360 }
    var relative = angle - startAngle
    if relative < 0 { relative += 360 }
    if relative > sweep {
      // The open gap at the bottom: snap to the nearer end.
      relative = relative > sweep + (360 - sweep) / 2 ? 0 : sweep - 0.001
    }
    let index = Int(relative / step)
    return min(max(range.lowerBound + index, range.lowerBound), range.upperBound)
  }
}

/// A compact score badge: "9" in its rating colour, with a person's tint ring.
struct M3ScoreBadge: View {
  let score: Int?
  var tint: Color = MaxTokens.Duo.me
  var size: CGFloat = 30

  var body: some View {
    Text(score.map { "\($0)" } ?? "–")
      .font(.system(size: size * 0.46, weight: .bold, design: .rounded))
      .monospacedDigit()
      .foregroundStyle(score == nil ? MaxTokens.Role.text3 : .white)
      .frame(width: size, height: size)
      .background(
        Circle().fill(score.map { MaxTokens.Rating.color(for: $0) } ?? MaxTokens.Role.surface2)
      )
      .overlay(Circle().strokeBorder(tint, lineWidth: 2))
  }
}
