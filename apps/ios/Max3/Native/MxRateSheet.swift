import SwiftUI

/// Rating, the heart of Max: score it for yourself or for your partner from the
/// same place. Every score has its own colour and word; a 10 is a celebration.
struct MxRateSheet: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxIslandCenter.self) private var island
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  let item: MaxMediaItem
  var startsWithPartner = false
  var demoScore: Int? = nil

  @State private var subjectID: String?
  @State private var values: [String: Int] = [:]
  @State private var didLoad = false
  @State private var isSaving = false
  @State private var celebration = 0

  private var meID: String? { model.sessionStore.user?.id }
  private var subjects: [RatingSubject] { model.ratingStore.subjects(for: item.id) }
  private var current: RatingSubject? { subjects.first { $0.user.id == subjectID } }
  private var isPartner: Bool { subjectID != nil && subjectID != meID }
  private var value: Int? { subjectID.flatMap { values[$0] } }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        header
          .padding(.horizontal, 20)
          .padding(.top, 4)

        if subjects.filter(\.canEdit).count > 1 {
          Picker("mx.rate.who", selection: $subjectID) {
            ForEach(subjects.filter(\.canEdit)) { subject in
              Group {
                if subject.user.id == meID {
                  Text("mx.rate.forMe")
                } else {
                  Text("mx.rate.forPartner \(Mx.firstName(subject.user.displayName))")
                }
              }
              .tag(Optional(subject.user.id))
            }
          }
          .pickerStyle(.segmented)
          .padding(.horizontal, 20)
          .padding(.top, 18)
          .accessibilityIdentifier("ui_mx_rate_who")
        }

        Spacer(minLength: 12)
        bigScore
        Spacer(minLength: 12)

        MxScoreBar(value: Binding(
          get: { value },
          set: { newValue in
            guard let subjectID, let newValue else { return }
            values[subjectID] = newValue
          }
        ))
        .padding(.horizontal, 20)

        otherScore
          .frame(minHeight: 44)
          .padding(.top, 10)

        Button {
          Task { await save() }
        } label: {
          Group {
            if isSaving {
              ProgressView()
            } else if isPartner {
              Text("mx.rate.saveFor \(Mx.firstName(current?.user.displayName))")
            } else {
              Text("mx.rate.save")
            }
          }
          .font(.headline)
          .frame(maxWidth: .infinity)
          .foregroundStyle(Mx.ink)
        }
        .buttonStyle(.glassProminent)
        .tint(value == nil ? Color.secondary : MxScore.color(value))
        .controlSize(.large)
        .disabled(value == nil || isSaving)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .accessibilityIdentifier("ui_mx_rate_save")
      }
      .overlay {
        if celebration > 0, !reduceMotion {
          MxConfetti(trigger: celebration)
            .allowsHitTesting(false)
            .ignoresSafeArea()
        }
      }
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button {
            dismiss()
          } label: {
            Label("mx.action.close", systemImage: "xmark")
          }
        }
      }
      .navigationBarTitleDisplayMode(.inline)
    }
    .presentationDetents([.large])
    .presentationBackground(.regularMaterial)
    .sensoryFeedback(.success, trigger: celebration)
    .sensoryFeedback(.selection, trigger: value)
    .task { await load() }
    .onChange(of: value) { old, new in
      if new == 10, old != 10 { celebration += 1 }
    }
  }

  // MARK: Parts

  private var header: some View {
    HStack(spacing: 14) {
      MxPoster(item: item, aspect: 1, cornerRadius: 10)
        .frame(width: 58)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: item.displayTitle)
          .font(.headline)
          .lineLimit(2)
        Text(verbatim: item.mxDetail)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
    }
  }

  private var bigScore: some View {
    VStack(spacing: 6) {
      ZStack {
        if value == 10 {
          MxRainbowNumber(text: "10", trigger: celebration)
        } else {
          Text(verbatim: value.map(String.init) ?? "–")
            .font(.system(size: 132, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(value == nil ? AnyShapeStyle(HierarchicalShapeStyle.tertiary) : MxScore.style(value))
            .contentTransition(.numericText(value: Double(value ?? 0)))
        }
      }
      .frame(height: 150)
      .animation(.snappy(duration: 0.22), value: value)

      Label {
        Text(MxScore.word(value))
      } icon: {
        Image(systemName: MxScore.symbol(value))
          .symbolVariant(value == nil ? .none : .fill)
          .symbolEffect(.bounce, value: value)
      }
      .font(.title3.weight(.semibold))
      .foregroundStyle(value == nil ? AnyShapeStyle(HierarchicalShapeStyle.secondary) : MxScore.style(value))
      .contentTransition(.interpolate)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("ui_mx_rate_value")
  }

  /// The other person's score: shown once you have rated (no peeking first).
  @ViewBuilder
  private var otherScore: some View {
    let other = subjects.first { $0.user.id != subjectID }
    if let other, let theirs = other.score {
      let mine = current?.score
      HStack(spacing: 8) {
        MxAvatar(name: other.user.displayName, url: other.user.avatarUrl, size: 26,
                 tint: other.user.id == meID ? Mx.lavender : Mx.partner)
        if mine != nil || isPartner {
          Text("mx.rate.theyGave \(Mx.firstName(other.user.displayName))")
            .font(.subheadline)
            .foregroundStyle(.secondary)
          MxScorePill(score: theirs)
        } else {
          Text("mx.rate.hidden \(Mx.firstName(other.user.displayName))")
            .font(.subheadline)
            .foregroundStyle(.secondary)
          Image(systemName: "lock.fill")
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .glassEffect(.regular, in: Capsule())
    }
  }

  // MARK: Data

  private func load() async {
    guard !didLoad else { return }
    didLoad = true
    if subjects.isEmpty { await model.ratingStore.load(fileID: item.id) }
    var seeded: [String: Int] = [:]
    for subject in subjects {
      if let score = subject.score { seeded[subject.user.id] = score }
    }
    values = seeded
    let partner = subjects.first { $0.user.id != meID && $0.canEdit }
    subjectID = (startsWithPartner ? partner?.user.id : nil) ?? meID ?? subjects.first?.user.id
    if let demoScore, let subjectID {
      try? await Task.sleep(for: .milliseconds(500))
      values[subjectID] = demoScore
    }
  }

  private func save() async {
    guard let subjectID, let value else { return }
    if current?.score == value {
      dismiss()
      return
    }
    isSaving = true
    defer { isSaving = false }
    await model.ratingStore.commit(fileID: item.id, subjectID: subjectID, selectedScore: value)
    guard model.ratingStore.presentedError == nil else { return }
    model.server.removeFromQueue(item.id)
    let name = Mx.firstName(current?.user.displayName)
    island.post(
      MaxIslandActivity(
        id: "rated-\(item.id)-\(subjectID)-\(value)",
        kind: .partner,
        symbol: value == 10 ? "crown.fill" : "star.fill",
        tint: MxScore.color(value),
        compactTitle: isPartner ? name : String(localized: "max3.island.youRated"),
        compactValue: "\(value)",
        title: isPartner ? String(localized: "mx.rate.savedFor \(name) \(value)") : String(localized: "max3.island.youRatedDetail \(value)"),
        detail: item.displayTitle,
        mediaID: item.id
      ),
      for: 4
    )
    if value == 10 { try? await Task.sleep(for: .milliseconds(900)) }
    dismiss()
  }
}

/// Ten segments in a row: tap one, or drag across to scrub. Filled up to the
/// value in that score's colour (all colours for a 10).
struct MxScoreBar: View {
  @Binding var value: Int?

  var body: some View {
    GeometryReader { proxy in
      let spacing: CGFloat = 6
      let width = (proxy.size.width - spacing * 9) / 10
      HStack(spacing: spacing) {
        ForEach(1...10, id: \.self) { score in
          let filled = (value ?? 0) >= score
          VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
              .fill(filled ? fill(for: score) : AnyShapeStyle(HierarchicalShapeStyle.quaternary))
              .frame(height: score == value ? 52 : 40)
              .overlay {
                if score == value {
                  RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.6), lineWidth: 1.5)
                }
              }
            Text(verbatim: "\(score)")
              .font(.caption.weight(score == value ? .bold : .medium).monospacedDigit())
              .foregroundStyle(score == value ? .primary : .secondary)
          }
          .frame(width: width, height: 76, alignment: .bottom)
          .contentShape(Rectangle())
        }
      }
      .animation(.spring(response: 0.28, dampingFraction: 0.72), value: value)
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { drag in
            let step = width + spacing
            let index = Int((drag.location.x / step).rounded(.down)) + 1
            let clamped = min(max(index, 1), 10)
            if clamped != value { value = clamped }
          }
      )
    }
    .frame(height: 76)
    // A number line reads left to right in every language.
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement()
    .accessibilityLabel(Text("mx.rate.score"))
    .accessibilityValue(Text(verbatim: value.map(String.init) ?? "–"))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: value = min((value ?? 0) + 1, 10)
      case .decrement: value = max((value ?? 2) - 1, 1)
      @unknown default: break
      }
    }
    .accessibilityIdentifier("ui_mx_rate_bar")
  }

  private func fill(for score: Int) -> AnyShapeStyle {
    if value == 10 {
      let color = Mx.rainbow[(score - 1) % (Mx.rainbow.count - 1)]
      return AnyShapeStyle(color.gradient)
    }
    return AnyShapeStyle(MxScore.color(value).gradient.opacity(0.55 + 0.45 * Double(score) / Double(max(value ?? 1, 1))))
  }
}

/// "10" in every colour, the gradient turning slowly, with a bounce on arrival.
struct MxRainbowNumber: View {
  let text: String
  let trigger: Int

  var body: some View {
    TimelineView(.animation) { timeline in
      let angle = timeline.date.timeIntervalSinceReferenceDate * 90
      Text(verbatim: text)
        .font(.system(size: 132, weight: .black, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(
          AngularGradient(colors: Mx.rainbow, center: .center, angle: .degrees(angle))
        )
        .shadow(color: Mx.rainbow[Int(angle / 45) % (Mx.rainbow.count - 1)].opacity(0.55), radius: 24)
    }
    .keyframeAnimator(initialValue: 1.0, trigger: trigger) { content, scale in
      content.scaleEffect(scale)
    } keyframes: { _ in
      CubicKeyframe(0.6, duration: 0.01)
      SpringKeyframe(1.28, duration: 0.22, spring: .snappy)
      SpringKeyframe(1.0, duration: 0.6, spring: .bouncy)
    }
  }
}

/// The 10 celebration: a ring of light and a burst of confetti in every colour.
struct MxConfetti: View {
  let trigger: Int
  @State private var start = Date()

  private struct Particle {
    let angle: Double
    let speed: Double
    let spin: Double
    let size: CGSize
    let color: Color
    let delay: Double
    let round: Bool
  }

  private static let particles: [Particle] = {
    var generator = SeededGenerator(seed: 10)
    return (0..<120).map { index in
      Particle(
        angle: Double.random(in: -Double.pi ... 0, using: &generator) + Double.random(in: -0.25...0.25, using: &generator),
        speed: Double.random(in: 380...920, using: &generator),
        spin: Double.random(in: -9...9, using: &generator),
        size: CGSize(width: Double.random(in: 6...11, using: &generator), height: Double.random(in: 9...16, using: &generator)),
        color: Mx.rainbow[index % (Mx.rainbow.count - 1)],
        delay: Double.random(in: 0...0.12, using: &generator),
        round: index % 4 == 0
      )
    }
  }()

  var body: some View {
    TimelineView(.animation) { timeline in
      Canvas { context, size in
        let elapsed = timeline.date.timeIntervalSince(start)
        guard elapsed < 3 else { return }
        let origin = CGPoint(x: size.width / 2, y: size.height * 0.36)

        // The ring: one rainbow circle opening out and fading.
        let ringT = min(elapsed / 0.7, 1)
        if ringT < 1 {
          let radius = 30 + ringT * size.width * 0.75
          let rect = CGRect(x: origin.x - radius, y: origin.y - radius, width: radius * 2, height: radius * 2)
          context.opacity = 1 - ringT
          context.stroke(
            Path(ellipseIn: rect),
            with: .conicGradient(Gradient(colors: Mx.rainbow), center: origin),
            lineWidth: 10 * (1 - ringT) + 1
          )
          context.opacity = 1
        }

        for particle in Self.particles {
          let t = elapsed - particle.delay
          guard t > 0 else { continue }
          let gravity = 1100.0
          let drag = 1 / (1 + t * 0.9)
          let x = origin.x + cos(particle.angle) * particle.speed * t * drag
          let y = origin.y + sin(particle.angle) * particle.speed * t * drag + 0.5 * gravity * t * t
          let fade = max(0, min(1, (2.6 - t) / 0.8))
          guard fade > 0, y < size.height + 40 else { continue }
          var piece = context
          piece.opacity = fade
          piece.translateBy(x: x, y: y)
          piece.rotate(by: .radians(particle.spin * t))
          let rect = CGRect(x: -particle.size.width / 2, y: -particle.size.height / 2,
                            width: particle.size.width, height: particle.size.height)
          let path = particle.round ? Path(ellipseIn: rect.insetBy(dx: 0, dy: (rect.height - rect.width) / 2)) : Path(roundedRect: rect, cornerRadius: 2)
          piece.fill(path, with: .color(particle.color))
        }
      }
    }
    .onChange(of: trigger, initial: true) { _, _ in start = Date() }
    .accessibilityHidden(true)
  }
}

/// A tiny deterministic generator so the burst looks the same every time.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64
  init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
