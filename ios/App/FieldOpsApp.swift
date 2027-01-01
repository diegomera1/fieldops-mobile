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
          Text("Select a profile")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.detailInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
          ForEach(model.invitations) { entry in
            InvitationButton(invitation: entry)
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

// Keep the async action and the card in separate SwiftUI type-checking scopes.
private struct InvitationButton: View {
  let invitation: Invitation
  @EnvironmentObject private var model: Workspace

  private var signInLabel: String {
    "Sign in as \(invitation.profile.name), \(invitation.profile.team)"
  }

  private func signIn() {
    Task { await model.signIn(invitation) }
  }

  var body: some View {
    Button(action: signIn) {
      ProfileCard(profile: invitation.profile, isSigningIn: model.signingIn == invitation.id)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(verbatim: signInLabel))
    .accessibilityIdentifier("signIn.\(invitation.id)")
    .disabled(model.busy)
  }
}

private struct ProfileCard: View {
  let profile: Profile
  let isSigningIn: Bool

  private var initials: String {
    let words = profile.name.split(separator: " ")
    return String(words.prefix(2).compactMap { $0.first })
  }

  private var descriptionLine: String { "\(profile.title) · \(profile.team)" }

  var body: some View {
    HStack(spacing: 13) {
      Text(verbatim: initials)
        .font(.headline).foregroundStyle(Color.pine)
        .frame(width: 47, height: 47).background(Color.lime, in: Circle())
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: profile.name).font(.headline)
        Text(verbatim: descriptionLine).font(.subheadline)
          .foregroundStyle(Color.detailInk)
      }.frame(maxWidth: .infinity, alignment: .leading)
      if isSigningIn {
        ProgressView()
      } else {
        Image(systemName: "arrow.right").foregroundStyle(Color.action)
      }
    }.paper()
  }
}
