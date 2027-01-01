import SwiftUI

@main
struct FieldOpsApp: App {
  @StateObject private var workspace = Workspace()
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      Group {
        if workspace.account != nil {
          TabView(selection: $workspace.selectedTab) {
            RouteView().tabItem { Label("Route", systemImage: "list.bullet.rectangle") }.tag(0)
            OutboxView().tabItem { Label("Outbox", systemImage: "tray") }.badge(
              workspace.outbox.count
            ).tag(1)
            AccountView().tabItem { Label("Account", systemImage: "person.crop.circle") }.tag(2)
          }
        } else if workspace.ready {
          WelcomeView()
        } else {
          ZStack {
            Color.canvas.ignoresSafeArea()
            ProgressView("Opening local route…")
          }
        }
      }
      .tint(Color.action)
      .environmentObject(workspace)
      .task { await workspace.start() }
      .onChange(of: phase) { _, value in workspace.scene(active: value == .active) }
    }
  }
}

struct WelcomeView: View {
  private func initials(_ name: String) -> String {
    let letters: [Character] = name.split(separator: " ").compactMap { word in word.first }
    return String(letters.prefix(2))
  }
  @EnvironmentObject private var model: Workspace
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        HStack {
          Emblem(side: 46)
          Text("FieldOps").font(.title2.bold())
          Spacer()
          Text("Local demo").font(.caption.weight(.medium)).foregroundStyle(Color.detailInk)
        }
        VStack(alignment: .leading, spacing: 11) {
          Text("Inspection route").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
          Text(
            "Sign in with a fictional profile. Save findings and photos even when the service is offline."
          )
          .font(.body).foregroundStyle(Color.detailInk)
        }.padding(.top, 16)
        if let message = model.message { Notice(detail: message) }
        if model.invitations.isEmpty {
          if model.busy {
            ProgressView("Loading inspectors…")
          } else {
            Button("Retry local connection") { Task { await model.fetchInvitations() } }
              .buttonStyle(PrimaryStyle())
          }
        } else {
          Text("Select a profile").smallHeading().foregroundStyle(Color.detailInk)
          ForEach(model.invitations) { entry in
            Button {
              Task { await model.signIn(entry) }
            } label: {
              HStack(spacing: 13) {
                Text(initials(entry.profile.name))
                  .font(.headline).foregroundStyle(Color.pine)
                  .frame(width: 47, height: 47).background(Color.lime, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                  Text(entry.profile.name).font(.headline)
                  Text(entry.profile.title + " · " + entry.profile.team).font(.subheadline)
                    .foregroundStyle(Color.detailInk)
                }.frame(maxWidth: .infinity, alignment: .leading)
                if model.signingIn == entry.id {
                  ProgressView()
                } else {
                  Image(systemName: "arrow.right").foregroundStyle(Color.action)
                }
              }.paper()
            }.buttonStyle(.plain)
              .accessibilityLabel("Sign in as " + entry.profile.name + ", " + entry.profile.team)
              .accessibilityIdentifier("signIn." + entry.id)
              .disabled(model.busy)
          }
        }
        Label(
          "Synthetic tasks only. Your session stays on this device.", systemImage: "lock.shield"
        )
        .foregroundStyle(Color.detailInk).font(.footnote).padding(.vertical, 5)
      }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 35)
    }.background(Color.canvas.ignoresSafeArea())
  }
}
