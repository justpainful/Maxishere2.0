import SwiftUI

/// Rate one item with the dial. Blind by default: the partner's score is
/// revealed once you have rated.
struct M3RateSheet: View {
  let item: MaxMediaItem

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(MaxIslandCenter.self) private var island
  @Environment(\.dismiss) private var dismiss
  @State private var value: Int?
  @State private var didLoad = false
  @State private var isSaving = false

  private var meID: String? { model.sessionStore.user?.id }
  private var subjects: [RatingSubject] { model.ratingStore.subjects(for: item.id) }
  private var mine: RatingSubject? { subjects.first { $0.user.id == meID } }
  private var theirs: RatingSubject? { subjects.first { $0.user.id != meID } }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 20) {
          M3Poster(item: item, contentMode: .fit)
            .aspectRatio(item.displayAspect, contentMode: .fit)
            .frame(maxHeight: 200)
            .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 6)

          VStack(spacing: 4) {
            Text(verbatim: item.displayTitle)
              .font(.title3.weight(.semibold))
              .multilineTextAlignment(.center)
            if let uploader = item.uploader.name {
              Text("max3.duo.addedBy \(uploader)")
                .font(.subheadline)
                .foregroundStyle(MaxTokens.Role.text2)
            }
          }

          RatingDial(value: $value, ghost: mine?.score != nil ? theirs?.score : nil)

          partnerRow
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
      .safeAreaInset(edge: .bottom) {
        Button {
          Task { await save() }
        } label: {
          Text(saveKey)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(customize.accentColor)
        .foregroundStyle(customize.accent.onAccent)
        .disabled(value == nil || isSaving || (didLoad && mine == nil))
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
      }
      .navigationTitle(Text("max3.duo.rateTitle"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button {
            dismiss()
          } label: {
            Label("max3.close", systemImage: "xmark")
          }
        }
      }
      .m3Background()
    }
    .task {
      await model.ratingStore.load(fileID: item.id)
      didLoad = true
      if value == nil { value = mine?.score }
    }
  }

  private var saveKey: LocalizedStringKey {
    mine?.score == nil ? "max3.duo.saveRating" : "max3.duo.updateRating"
  }

  @ViewBuilder
  private var partnerRow: some View {
    if let theirs {
      HStack(spacing: 12) {
        M3Avatar(url: theirs.user.avatarUrl, name: theirs.user.displayName, size: 36, ring: MaxTokens.Duo.partner)
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: theirs.user.displayName)
            .font(.subheadline.weight(.semibold))
          if mine?.score == nil {
            Text("max3.duo.blindHint")
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
          } else if theirs.score == nil {
            Text("max3.duo.partnerNotYet")
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
          } else {
            Text("max3.duo.partnerScore")
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
          }
        }
        Spacer(minLength: 8)
        if mine?.score == nil {
          Image(systemName: "eye.slash")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(MaxTokens.Role.text3)
        } else {
          M3ScoreBadge(score: theirs.score, tint: MaxTokens.Duo.partner, size: 36)
        }
      }
      .padding(14)
      .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
    }
  }

  private func save() async {
    guard let value, let meID else { return }
    if mine?.score == value {
      dismiss()
      return
    }
    isSaving = true
    defer { isSaving = false }
    if mine == nil { await model.ratingStore.load(fileID: item.id) }
    await model.ratingStore.commit(fileID: item.id, subjectID: meID, selectedScore: value)
    if model.ratingStore.presentedError == nil {
      model.server.removeFromQueue(item.id)
      island.post(
        MaxIslandActivity(
          id: "rated-\(item.id)-\(value)",
          kind: .partner,
          symbol: "star.fill",
          tint: MaxTokens.Rating.color(for: value),
          compactTitle: String(localized: "max3.island.youRated"),
          compactValue: "\(value)",
          title: String(localized: "max3.island.youRatedDetail \(value)"),
          detail: item.displayTitle,
          mediaID: item.id
        ),
        for: 4
      )
      dismiss()
    }
  }
}
