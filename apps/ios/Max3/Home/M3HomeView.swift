import SwiftUI
import UniformTypeIdentifiers

/// Home: "Today" header, then the owner's widget canvas. Edit mode: jiggle,
/// drag to reorder, resize S/M/L, remove, add from the gallery.
struct M3HomeView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(MaxHomeLayoutStore.self) private var layout
  @Environment(IntegrationsStore.self) private var integrations
  @Environment(MaxRouter.self) private var router
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsGallery = false
  @State private var columnWidth: CGFloat = 0

  private var isRegular: Bool { horizontalSizeClass == .regular }

  /// Two columns on iPhone; four on iPad, six once the readable column is
  /// wide enough (landscape, Stage Manager at full size).
  private var columns: Int {
    guard isRegular else { return 2 }
    return columnWidth >= 1100 ? 6 : 4
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        if isRegular {
          // iPad: the title lives in the content column, so it shares the
          // column's leading edge instead of the bar's.
          Text("max3.home.today")
            .font(.largeTitle.weight(.bold))
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 8)
        }
        M3TodayHeader()
        M3WidgetGrid(columns: columns, spacing: MaxTokens.Size.widgetGap * customize.density.scale) {
          ForEach(layout.widgets) { widget in
            widgetCell(widget)
              .layoutValue(key: M3SpanKey.self, value: widget.size.span)
          }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.morph, value: layout.widgets)
        if router.isHomeEditing {
          Button {
            showsGallery = true
          } label: {
            Label("max3.home.addWidget", systemImage: "plus")
              .font(.subheadline.weight(.semibold))
              .frame(maxWidth: .infinity)
              .frame(height: 48)
          }
          .buttonStyle(.bordered)
          .buttonBorderShape(.capsule)
          .transition(.opacity)
        }
      }
      .padding(.horizontal, isRegular ? 24 : 16)
      .padding(.bottom, 32)
      .frame(maxWidth: 1180)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { columnWidth = $0 }
      .frame(maxWidth: .infinity)
    }
    .m3Background()
    .navigationTitle(isRegular ? Text(verbatim: "") : Text("max3.home.today"))
    .navigationBarTitleDisplayMode(isRegular ? .inline : .large)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if router.isHomeEditing {
          Button {
            showsGallery = true
          } label: {
            Label("max3.home.addWidget", systemImage: "plus")
          }
          .accessibilityIdentifier("ui_max3_home_add")
          Button {
            withAnimation(MaxTokens.Motion.snappy) { router.isHomeEditing = false }
          } label: {
            Text("max3.done")
              .fontWeight(.semibold)
          }
          .accessibilityIdentifier("ui_max3_home_done")
        } else {
          M3SearchButton()
          Menu {
            Button {
              withAnimation(MaxTokens.Motion.snappy) { router.isHomeEditing = true }
            } label: {
              Label("max3.home.edit", systemImage: "square.grid.2x2")
            }
            Button {
              showsGallery = true
            } label: {
              Label("max3.home.addWidget", systemImage: "plus.square.on.square")
            }
            Divider()
            Button {
              router.openCustomize()
            } label: {
              Label("max3.settings.appearance", systemImage: "paintpalette")
            }
            Button {
              model.openUpload(destination: .personal)
            } label: {
              Label("max3.home.upload", systemImage: "arrow.up.circle")
            }
          } label: {
            Label("max3.more", systemImage: "ellipsis")
          }
          .accessibilityIdentifier("ui_max3_more")
          M3AvatarButton()
        }
      }
    }
    .refreshable {
      await model.refreshAll()
      await model.server.refreshHome(api: model.apiClient)
      await integrations.refreshAll()
    }
    .task {
      await model.server.refreshHome(api: model.apiClient, force: false)
      await integrations.refreshIfStale()
      if model.libraryStore.catalogItems.isEmpty, model.sessionStore.isAuthenticated {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      if model.ratingStore.ratedEntries.isEmpty { await model.ratingStore.loadLibrary() }
    }
    .sheet(isPresented: $showsGallery) {
      M3WidgetGallery()
    }
  }

  @ViewBuilder
  private func widgetCell(_ widget: MaxWidgetInstance) -> some View {
    let editing = router.isHomeEditing
    M3WidgetView(widget: widget)
      .allowsHitTesting(!editing)
      .modifier(M3Jiggle(isOn: editing && !reduceMotion, seed: widget.id.hashValue))
      .overlay {
        if editing && reduceMotion {
          RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .foregroundStyle(MaxTokens.Role.text3)
        }
      }
      .overlay(alignment: .topLeading) {
        if editing {
          Button {
            withAnimation(MaxTokens.Motion.morph) { layout.remove(widget.id) }
          } label: {
            Image(systemName: "minus")
              .font(.system(size: 12, weight: .heavy))
              .foregroundStyle(MaxTokens.Role.text)
              .frame(width: 26, height: 26)
              .m3Glass(in: Circle())
          }
          .buttonStyle(M3PressStyle(scale: 0.9))
          .offset(x: -8, y: -8)
          .accessibilityLabel(Text("max3.home.removeWidget"))
          .transition(.scale.combined(with: .opacity))
        }
      }
      .overlay(alignment: .bottomTrailing) {
        if editing, widget.kind.sizes.count > 1 {
          Menu {
            ForEach(widget.kind.sizes) { size in
              Button {
                withAnimation(MaxTokens.Motion.morph) { layout.resize(widget.id, to: size) }
              } label: {
                if size == widget.size {
                  Label(size.titleKey, systemImage: "checkmark")
                } else {
                  Text(size.titleKey)
                }
              }
            }
          } label: {
            HStack(spacing: 3) {
              Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 10, weight: .bold))
              Text(verbatim: widget.size.letter)
                .font(.caption2.weight(.bold))
            }
            .foregroundStyle(MaxTokens.Role.text)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .m3Glass(in: Capsule(style: .continuous))
          }
          .offset(x: 6, y: 6)
          .accessibilityLabel(Text("max3.home.resizeWidget"))
          .transition(.scale.combined(with: .opacity))
        }
      }
      .contentShape(.dragPreview, RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous))
      .draggable(widget.id.uuidString) {
        M3WidgetView(widget: widget)
          .frame(width: 160, height: 160)
      }
      .dropDestination(for: String.self) { items, _ in
        guard let raw = items.first, let id = UUID(uuidString: raw) else { return false }
        withAnimation(MaxTokens.Motion.morph) { layout.move(id, before: widget.id) }
        return true
      } isTargeted: { _ in }
      .contextMenu {
        if !editing {
          Button {
            withAnimation(MaxTokens.Motion.snappy) { router.isHomeEditing = true }
          } label: {
            Label("max3.home.edit", systemImage: "square.grid.2x2")
          }
          ForEach(widget.kind.sizes) { size in
            Button {
              withAnimation(MaxTokens.Motion.morph) { layout.resize(widget.id, to: size) }
            } label: {
              Text(size.titleKey)
            }
          }
          Button(role: .destructive) {
            withAnimation(MaxTokens.Motion.morph) { layout.remove(widget.id) }
          } label: {
            Label("max3.home.removeWidget", systemImage: "minus.circle")
          }
        }
      }
  }
}

/// The jiggle of edit mode (off under Reduce Motion: a dashed outline instead).
struct M3Jiggle: ViewModifier {
  let isOn: Bool
  let seed: Int
  @State private var phase = false

  func body(content: Content) -> some View {
    content
      .rotationEffect(.degrees(isOn ? (phase ? 1.1 : -1.1) : 0))
      .onAppear { if isOn { start() } }
      .onChange(of: isOn) { _, on in
        if on { start() } else { phase = false }
      }
  }

  private func start() {
    phase = false
    let duration = 0.12 + Double(abs(seed) % 5) * 0.006
    withAnimation(.easeInOut(duration: duration).repeatForever(autoreverses: true)) {
      phase = true
    }
  }
}

/// "Today": greeting, date, and the partner's latest move.
struct M3TodayHeader: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router

  var body: some View {
    let duo = M3DuoSnapshot(model: model)
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(MaxTokens.Role.text2)
          .textCase(.uppercase)
        Text(greetingKey)
          .font(.title3.weight(.semibold))
      }
      if let latest = duo.partnerLatest, let partner = duo.partner {
        Button {
          router.open(.duo)
        } label: {
          HStack(spacing: 10) {
            M3Avatar(url: partner.avatarUrl, name: partner.displayName, size: 30, ring: MaxTokens.Duo.partner)
              .overlay(alignment: .bottomTrailing) {
                Circle()
                  .fill(MaxTokens.Role.success)
                  .frame(width: 9, height: 9)
                  .overlay(Circle().strokeBorder(MaxTokens.Role.background, lineWidth: 2))
              }
            Text(partnerLine(duo: duo, latest: latest))
              .font(.footnote)
              .foregroundStyle(MaxTokens.Role.text)
              .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
              .font(.caption.weight(.semibold))
              .foregroundStyle(MaxTokens.Role.text3)
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .background(MaxTokens.Role.surface, in: Capsule(style: .continuous))
          .overlay(Capsule(style: .continuous).strokeBorder(MaxTokens.Role.cardBorder.opacity(0.6), lineWidth: 0.5))
        }
        .buttonStyle(M3PressStyle())
      }
    }
    .padding(.top, 2)
  }

  private func partnerLine(duo: M3DuoSnapshot, latest: M3DuoEntry) -> LocalizedStringKey {
    let name = duo.partnerFirstName
    let title = latest.item.displayTitle
    if latest.myScore == nil {
      return "max3.home.partnerRatedBlind \(name) \(title)"
    }
    return "max3.home.partnerRated \(name) \(title) \(latest.partnerScore ?? 0)"
  }

  private var greetingKey: LocalizedStringKey {
    let name = model.sessionStore.user?.displayName.split(separator: " ").first.map(String.init) ?? ""
    let hour = Calendar.current.component(.hour, from: .now)
    switch hour {
    case 5..<12: return "max3.home.goodMorning \(name)"
    case 12..<17: return "max3.home.goodAfternoon \(name)"
    case 17..<22: return "max3.home.goodEvening \(name)"
    default: return "max3.home.goodNight \(name)"
    }
  }
}

/// Add widgets: Max's own and the integrations, each previewed live.
struct M3WidgetGallery: View {
  @Environment(MaxHomeLayoutStore.self) private var layout
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.dismiss) private var dismiss
  @State private var sizes: [MaxWidgetKind: MaxWidgetSize] = [:]

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          section(titleKey: "max3.gallery.max", kinds: MaxWidgetKind.allCases.filter { !$0.isIntegration })
          section(titleKey: "max3.gallery.integrations", kinds: MaxWidgetKind.allCases.filter(\.isIntegration))
          Button(role: .destructive) {
            layout.reset()
            dismiss()
          } label: {
            Text("max3.gallery.resetLayout")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderless)
          .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
      }
      .m3Background()
      .navigationTitle(Text("max3.gallery.title"))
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
    }
  }

  private func section(titleKey: LocalizedStringKey, kinds: [MaxWidgetKind]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      M3SectionHeader(titleKey: titleKey)
      ForEach(kinds) { kind in
        let size = sizes[kind] ?? kind.sizes.first ?? .small
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 10) {
            Image(systemName: kind.symbol)
              .font(.system(size: 17, weight: .semibold))
              .foregroundStyle(customize.accentColor)
              .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
              Text(kind.titleKey).font(.subheadline.weight(.semibold))
              Text(kind.subtitleKey).font(.caption).foregroundStyle(MaxTokens.Role.text2)
            }
            Spacer(minLength: 8)
            Button {
              layout.add(kind, size: size)
              dismiss()
            } label: {
              Label("max3.gallery.add", systemImage: "plus")
                .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("ui_max3_gallery_add_\(kind.rawValue)")
          }
          if kind.sizes.count > 1 {
            Picker(selection: Binding(get: { size }, set: { sizes[kind] = $0 })) {
              ForEach(kind.sizes) { option in
                Text(option.titleKey).tag(option)
              }
            } label: {
              Text("max3.gallery.size")
            }
            .pickerStyle(.segmented)
          }
          M3WidgetView(widget: MaxWidgetInstance(kind: kind, size: size))
            .frame(width: size == .small ? 160 : 330, height: size == .large ? 330 : 160)
            .allowsHitTesting(false)
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
      }
    }
  }
}
