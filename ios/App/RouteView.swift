import SwiftUI

struct RouteView: View {
  @EnvironmentObject private var model: Workspace
  @State private var filter = 0
  // A larger text preference must never switch the title to a smaller font style.
  // The viewport chooses the header layout. Dynamic Type scales the chosen style.
  private let preferredHeight: CGFloat = 690
  var filtered: [Card] {
    model.cards.filter { card in
      switch filter {
      case 1: card.result == .scheduled
      case 2: card.result != .scheduled
      default: true
      }
    }
  }
  var body: some View {
    NavigationStack {
      GeometryReader { bounds in
        routeList(compact: bounds.size.height < preferredHeight)
      }
      .navigationDestination(for: String.self) { id in InspectionScreen(id: id) }
      .toolbar(.hidden, for: .navigationBar)
      .background(Color.canvas.ignoresSafeArea())
    }
  }

  private func routeList(compact: Bool) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: compact ? 8 : 12) {
        HStack {
          Emblem()
          Text("FieldOps").font(.title3.bold())
          Spacer()
          ConnectionPill(connection: model.connection)
        }
        routeSummary(compact: compact)
        if let note = model.message { Notice(detail: note) }
        if !model.outbox.isEmpty {
          Button {
            model.selectedTab = 1
          } label: {
            HStack {
              Image(systemName: model.conflicts.isEmpty ? "tray" : "arrow.triangle.branch")
              Text(
                model.conflicts.isEmpty
                  ? "\(model.outbox.count) saved on this device"
                  : "Compare changes before syncing"
              )
              .font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
              Spacer()
              Image(systemName: "chevron.right")
            }.padding(14)
              .foregroundStyle(model.conflicts.isEmpty ? Color.action : Color.caution)
              .background(
                (model.conflicts.isEmpty ? Color.action : Color.caution).opacity(0.09),
                in: RoundedRectangle(cornerRadius: 14))
          }.accessibilityIdentifier("route.outbox")
        }
        HStack {
          Text("Inspections").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Spacer()
          Button {
            Task { await model.refresh() }
          } label: {
            Image(systemName: "arrow.clockwise").font(.headline).frame(width: 44, height: 44)
          }.disabled(model.busy || model.paused).accessibilityLabel("Sync now")
            .accessibilityIdentifier("route.sync")
        }
        Picker("Inspection filter", selection: $filter) {
          Text("All").tag(0)
          Text("Open").tag(1)
          Text("Reported").tag(2)
        }.pickerStyle(.segmented)
        VStack(spacing: compact ? 8 : 10) {
          ForEach(filtered) { row in
            NavigationLink(value: row.id) { JobLabel(row: row, compact: compact) }
              .buttonStyle(.plain).accessibilityIdentifier("task." + row.id)
          }
        }
        if filtered.isEmpty {
          if model.busy {
            ProgressView("Loading route…")
          } else {
            ContentUnavailableView(
              "No matching inspections", systemImage: "checklist",
              description: Text("Select another filter or refresh your local route."))
          }
        }
      }.padding(.horizontal, 18).padding(.top, compact ? 6 : 10).padding(.bottom, 20)
    }
    // End the scroll viewport above the floating tabs on compact displays.
    .clipped()
    .padding(.bottom, 8)
    .refreshable { await model.refresh() }
  }
  private func routeSummary(compact: Bool) -> some View {
    VStack(alignment: .leading, spacing: compact ? 6 : 12) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Image(systemName: "mappin.and.ellipse").accessibilityHidden(true)
        Text("Simulated equipment and readings")
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("route.disclosure")
      }
      .font(.footnote.weight(.semibold))
      .foregroundStyle(Color.lime)
      Text(model.account?.team ?? "Inspections")
        .font(compact ? .title2.bold() : .largeTitle.bold())
        .foregroundStyle(.white).accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("route.name")
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("\(model.completed) of \(model.cards.count) reported").font(
            .subheadline.weight(.semibold))
          Spacer()
          Text(model.account?.name ?? "").font(.subheadline)
        }
        .foregroundStyle(.white)
        HStack(spacing: 5) {
          ForEach(model.cards) { row in
            Capsule().fill(row.result == .scheduled ? Color.white.opacity(0.24) : Color.lime).frame(
              height: 6)
          }
        }.accessibilityHidden(true)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
      .padding(compact ? 12 : 18)
      .background(alignment: .trailing) {
        ZStack {
          Color.pine
          GeometryReader { proxy in
            ForEach(0...5, id: \.self) { n in
              Circle().stroke(.white.opacity(0.08), lineWidth: 1.2)
                .frame(width: CGFloat(84 + n * 31), height: CGFloat(84 + n * 31))
                .position(x: proxy.size.width - 26, y: 23)
            }
          }.accessibilityHidden(true)
        }.clipShape(RoundedRectangle(cornerRadius: 23))
      }
  }
}

struct OutboxView: View {
  @EnvironmentObject private var model: Workspace
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 17) {
          HStack {
            ConnectionPill(connection: model.connection)
            Spacer()
            Button {
              Task { await model.refresh() }
            } label: {
              Label("Sync now", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered).disabled(model.busy || model.paused).accessibilityIdentifier(
              "outbox.sync")
          }
          if let message = model.message { Notice(detail: message) }
          if model.outbox.isEmpty {
            VStack(spacing: 13) {
              Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(
                Color.action
              ).accessibilityHidden(true)
              Text("No pending reports").font(.title3.bold()).accessibilityIdentifier(
                "outbox.empty")
              Text("Saved changes will appear here until the server accepts them.").font(.body)
                .foregroundStyle(Color.detailInk).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).paper(24)
          } else {
            Text("Saved on this device").smallHeading().foregroundStyle(Color.detailInk)
            ForEach(model.outbox) { row in
              NavigationLink(value: row.id) {
                VStack(alignment: .leading, spacing: 13) {
                  HStack {
                    VStack(alignment: .leading, spacing: 4) {
                      Text(row.task.title).font(.headline)
                      StatusLine(row: row)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.detailInk)
                  }
                  Text(row.note).font(.body)
                  HStack {
                    Text("\(row.reading ?? 0) \(row.task.unit)").font(.headline)
                    Spacer()
                    if row.digest != nil {
                      Label("Photo saved", systemImage: "photo").font(.footnote).foregroundStyle(
                        Color.action)
                    }
                  }
                  Text(
                    row.conflicted
                      ? "Your saved report differs from the team’s latest revision."
                      : "Version \(row.pending?.edit.baseRevision ?? 1) · \(row.pending?.attempts ?? 0) delivery attempts"
                  )
                  .font(.footnote).foregroundStyle(Color.detailInk)
                }.frame(maxWidth: .infinity, alignment: .leading).paper()
              }.buttonStyle(.plain).accessibilityIdentifier("pending." + row.id)
            }
          }
          Label(
            "One change per task can wait for a response. The app retries when the service returns while FieldOps is open.",
            systemImage: "lock.shield"
          )
          .font(.footnote).foregroundStyle(Color.detailInk)
        }.padding(18)
      }.background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Outbox")
        .navigationDestination(for: String.self) { id in InspectionScreen(id: id) }
        .refreshable { await model.refresh() }
    }
  }
}

struct AccountView: View {
  @EnvironmentObject private var model: Workspace
  @State private var confirm = false
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          if let person = model.account {
            VStack(alignment: .leading, spacing: 5) {
              Text(person.name).font(.title2.bold())
              Text(person.title + " · " + person.team).foregroundStyle(Color.detailInk)
              Text("Fictional profile").foregroundStyle(Color.action).font(
                .footnote.weight(.semibold))
            }.frame(maxWidth: .infinity, alignment: .leading).paper()
          }
          VStack(alignment: .leading, spacing: 13) {
            ConnectionPill(connection: model.connection)
            if let sync = model.lastSync {
              HStack {
                Text("Last successful sync")
                Spacer()
                Text(sync, style: .time)
              }.font(.subheadline)
            }
            Toggle(
              "Pause sync",
              isOn: Binding(
                get: { model.paused }, set: { newValue in Task { await model.pause(newValue) } })
            )
            .disabled(model.busy).accessibilityIdentifier("account.pause")
            Text(
              "Use this switch to practice offline work. On resume, FieldOps checks the team’s latest revisions."
            )
            .font(.footnote).foregroundStyle(Color.detailInk)
          }.paper()
          VStack(alignment: .leading, spacing: 10) {
            Label("About this demo", systemImage: "info.circle").font(.headline)
            Text(
              "Only use the supplied test data. The simulator generates an image of a test gauge. No camera, payment service or external account is needed."
            )
            Text(
              "The session is stored in Keychain. Each profile has a separate local database. Signing out keeps its saved reports on this device."
            )
          }.foregroundStyle(Color.detailInk).font(.subheadline).paper()
          Button("Sign out") { confirm = true }.buttonStyle(PrimaryStyle()).disabled(model.busy)
            .accessibilityIdentifier("account.signOut")
        }.padding(18)
      }.navigationTitle("Account").background(Color.canvas.ignoresSafeArea())
        .confirmationDialog(
          "Sign out of this profile?", isPresented: $confirm, titleVisibility: .visible
        ) {
          Button("Sign out", role: .destructive) { Task { await model.signOut() } }
          Button("Cancel", role: .cancel) {}
        } message: {
          Text(
            "Saved work remains available to this profile. An offline session expires on the local server."
          )
        }
    }
  }
}
