import SwiftUI
import UIKit

struct InspectionScreen: View {
  @EnvironmentObject private var model: Workspace
  @Environment(\.dismiss) private var dismiss
  let id: String
  @State private var discard = false
  @State private var error: String?

  var body: some View {
    Group {
      if let row = model.cards.first(where: { $0.id == id }) {
        if let pending = row.pending {
          if pending.conflict != nil {
            ConflictView(pending: pending)
          } else {
            ScrollView {
              VStack(alignment: .leading, spacing: 18) {
                JobLabel(row: row)
                ConnectionPill(connection: model.connection)
                if pending.reason != nil {
                  Notice(
                    detail:
                      "This report was rejected. Check the details before deciding whether to discard it and start again."
                  )
                } else {
                  Text("Your report is stored locally. Delivery will resume automatically.").font(
                    .body)
                }
                ReportSummary(
                  title: "Saved report", reading: row.reading, note: row.note, unit: row.task.unit,
                  version: pending.edit.baseRevision,
                  result: row.result, photo: row.digest.flatMap { model.images[$0] })
                if let error { Notice(detail: error) }
                if pending.reason != nil {
                  Button("Discard rejected draft", role: .destructive) { discard = true }
                    .buttonStyle(.bordered)
                } else {
                  Button("Retry now") { Task { await model.refresh() } }.buttonStyle(PrimaryStyle())
                    .disabled(model.busy || model.paused)
                }
              }.padding(18)
            }.confirmationDialog(
              "Discard this rejected draft?", isPresented: $discard, titleVisibility: .visible
            ) {
              Button("Discard draft", role: .destructive) {
                do {
                  try model.discardRejected(pending)
                  dismiss()
                } catch { self.error = Workspace.explain(error) }
              }
              Button("Cancel", role: .cancel) {}
            }
          }
        } else {
          ReportForm(task: row.task)
        }
      } else {
        ContentUnavailableView("Task unavailable", systemImage: "tray")
      }
    }
    .navigationTitle("Inspection").navigationBarTitleDisplayMode(.inline)
    .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
    .background(Color.canvas.ignoresSafeArea())
  }
}

struct ReportForm: View {
  @EnvironmentObject private var model: Workspace
  @Environment(\.dismiss) private var dismiss
  @State private var task: Inspection
  @State private var reading: String
  @State private var note: String
  @State private var finding: Finding
  @State private var photo: Data?
  @State private var capturedReading: Int?
  @State private var testCamera = false
  @State private var camera = false
  @State private var error: String?
  private enum FocusField: Hashable { case reading, note }
  @FocusState private var focus: FocusField?

  init(task: Inspection) {
    _task = State(initialValue: task)
    _reading = State(initialValue: task.reading.map(String.init) ?? "")
    _note = State(initialValue: task.note)
    _finding = State(initialValue: task.result == .attention ? .attention : .checked)
  }
  var image: Data? {
    photo ?? (task.reading == Int(reading) ? task.digest.flatMap { model.images[$0] } : nil)
  }
  var mismatched: Bool { photo != nil && capturedReading != Int(reading) }
  var outside: Bool { Int(reading).map { !task.interval.contains($0) } ?? false }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 13) {
          Equipment(asset: task.asset)
          VStack(alignment: .leading, spacing: 5) {
            Text(task.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(task.asset + " · " + task.location).font(.subheadline).foregroundStyle(
              Color.detailInk)
          }
          Spacer()
        }
        HStack {
          Text("Team version \(task.revision)").font(.footnote.weight(.semibold)).foregroundStyle(
            Color.detailInk)
          Spacer()
          ConnectionPill(connection: model.connection)
        }
        Text(task.instruction).font(.subheadline)
        entry
        evidence
        if let error { Notice(detail: error) }
        Button {
          save()
        } label: {
          Label("Save on device", systemImage: "tray.and.arrow.down.fill")
        }.buttonStyle(PrimaryStyle())
          .accessibilityIdentifier("report.save")
          .disabled(mismatched)
        Text("Saved to this profile first. Sync runs when the service is available.").font(
          .footnote
        ).foregroundStyle(Color.detailInk)
          .frame(maxWidth: .infinity)
      }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 40)
    }
    .scrollDismissesKeyboard(.interactively)
    .fullScreenCover(isPresented: $testCamera) {
      TestCameraView(image: DemoCamera.render(task, reading: Int(reading) ?? 0)) { bytes in
        photo = bytes
        capturedReading = Int(reading)
        error = nil
      }
    }
    .fullScreenCover(isPresented: $camera) {
      HardwareCamera { image in
        camera = false
        if let image {
          do {
            photo = try DemoCamera.jpeg(image)
            capturedReading = Int(reading)
            error = nil
          } catch { self.error = Workspace.explain(error) }
        }
      }.ignoresSafeArea()
    }
  }
  private var entry: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Reading").font(.headline)
        Spacer()
        Button {
          focus = nil
          reading = String((task.targetLow + task.targetHigh) / 2)
          finding = .checked
          note = "Gauge clear. Test reading verified."
          error = nil
        } label: {
          Text("Use sample").font(.subheadline.weight(.semibold))
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.accessibilityIdentifier("report.sample")
      }
      HStack {
        TextField("0", text: $reading).font(.title2.monospacedDigit().weight(.semibold))
          .focused($focus, equals: .reading).keyboardType(.numberPad).accessibilityLabel(
            "Reading in " + task.unit
          )
          .frame(minHeight: 44)
          .accessibilityIdentifier("report.reading")
          .onChange(of: reading) { _, next in
            let valid = String(next.filter { $0.isASCII && $0.isNumber }.prefix(3))
            if valid != next { reading = valid }
            if let n = Int(valid), !task.interval.contains(n) { finding = .attention }
          }
        Spacer()
        Text(task.unit).font(.headline).foregroundStyle(Color.detailInk)
        if focus == .reading {
          Button {
            focus = nil
          } label: {
            Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 44)
              .contentShape(Rectangle())
          }.accessibilityLabel("Finish reading").accessibilityIdentifier("report.finish")
        }
      }
      .padding(.leading, 12).padding(.trailing, focus == .reading ? 4 : 12).padding(.vertical, 4)
      .background(Color.canvas, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12).stroke(
          focus == .reading ? Color.action : .clear, lineWidth: 2))
      Text("Sample range \(task.targetLow)–\(task.targetHigh) \(task.unit)")
        .font(.caption).foregroundStyle(outside ? Color.caution : Color.detailInk)
      Picker("Finding", selection: $finding) {
        Text("Checked").tag(Finding.checked)
        Text("Attention").tag(Finding.attention)
      }.pickerStyle(.segmented)
      if outside {
        Text("Outside the test range. Mark for attention.").font(.footnote).foregroundStyle(
          Color.caution)
      }
      HStack {
        Text("Notes").font(.headline)
        Spacer()
        if focus == .note {
          Button {
            focus = nil
          } label: {
            Text("Done").font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
          }.accessibilityIdentifier("report.finishNote")
        }
      }.padding(.top, 3)
      TextField("Describe the inspection", text: $note, axis: .vertical)
        .lineLimit(2...5).focused($focus, equals: .note)
        .accessibilityLabel("Inspection notes").accessibilityIdentifier("report.note")
        .padding(12).background(Color.canvas, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
          RoundedRectangle(cornerRadius: 12).stroke(
            focus == .note ? Color.action : .clear, lineWidth: 2))
    }.paper()
  }

  private var evidence: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Text("Photo evidence").font(.headline)
        Spacer()
        if photo != nil {
          Button {
            photo = nil
            capturedReading = nil
          } label: {
            Text("Remove").font(.subheadline).frame(minWidth: 44, minHeight: 44).contentShape(
              Rectangle())
          }.accessibilityIdentifier("report.remove")
        }
      }
      if mismatched {
        Notice(
          detail: "The reading changed after capture. Retake or remove the photo before saving."
        )
        .accessibilityIdentifier("photo.mismatch")
      }
      if let image {
        PhotoThumb(data: image)
        Text(photo == nil ? "Previously synced photo" : "Saved with this report after you confirm")
          .font(.caption).foregroundStyle(Color.detailInk)
      } else if task.digest != nil && task.reading != Int(reading) {
        Text(
          "The previous photo belongs to a different reading. Capture a new one to attach evidence."
        )
        .font(.footnote).foregroundStyle(Color.detailInk)
      } else if task.digest != nil {
        Text("The original photo is still on the server.").font(.footnote).foregroundStyle(
          Color.detailInk)
      }
      Button {
        focus = nil
        guard let value = Int(reading), (0...999).contains(value) else {
          error = "Enter a reading or use the supplied sample first."
          return
        }
        testCamera = true
      } label: {
        Label(image == nil ? "Add test photo" : "Retake test photo", systemImage: "camera.fill")
          .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 34)
      }.buttonStyle(.bordered).accessibilityIdentifier("report.photo")
      #if !targetEnvironment(simulator)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          Button("Use camera for an authorized test") { camera = true }.font(
            .footnote.weight(.semibold)
          ).padding(.vertical, 8)
        }
      #endif
    }.paper()
  }
  private func save() {
    focus = nil
    guard !mismatched else { return }
    guard let number = Int(reading), (0...999).contains(number) else {
      error = "Enter a reading from 0 to 999."
      return
    }
    do {
      try model.save(task, result: finding, reading: number, note: note, image: photo)
      dismiss()
    } catch { self.error = Workspace.explain(error) }
  }
}

struct ReportSummary: View {
  let title: String
  let reading: Int?
  let note: String
  let unit: String
  let version: Int
  let result: Finding
  let photo: Data?
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Text(title).font(.headline)
        Spacer()
        Text("v\(version)").font(.caption.monospaced()).foregroundStyle(Color.detailInk)
      }
      HStack {
        Text((reading.map(String.init) ?? "—") + " " + unit).font(.title2.bold())
        Spacer()
        Text(result.label).font(.subheadline.weight(.medium)).foregroundStyle(
          result == .attention ? Color.caution : Color.action)
      }
      Text(note.isEmpty ? "No note" : note).font(.body).fixedSize(horizontal: false, vertical: true)
      if let photo {
        PhotoThumb(data: photo).frame(maxHeight: 150).frame(maxWidth: .infinity)
      }
    }.frame(maxWidth: .infinity, alignment: .leading).paper()
  }
}

struct ConflictView: View {
  @EnvironmentObject private var model: Workspace
  @Environment(\.dismiss) private var dismiss
  let pending: Pending
  @State private var shown: Pending?
  @State private var choice: Resolution = .applyMine
  @State private var confirm = false
  @State private var error: String?
  var body: some View {
    ScrollView {
      if let server = pending.conflict {
        VStack(alignment: .leading, spacing: 15) {
          Label("Compare reports", systemImage: "arrow.triangle.branch")
            .font(.title2.bold()).accessibilityAddTraits(.isHeader).accessibilityIdentifier(
              "compare.title")
          Text(
            "\(server.author ?? "A teammate") saved a newer report for \(server.asset). Choose which version to keep."
          ).font(.subheadline)
          ReportSummary(
            title: "Your saved report", reading: pending.edit.reading, note: pending.edit.note,
            unit: server.unit, version: pending.edit.baseRevision, result: pending.edit.result,
            photo: pending.edit.photo?.base64)
          ReportSummary(
            title: "Team report", reading: server.reading, note: server.note,
            unit: server.unit, version: server.revision, result: server.result,
            photo: server.digest.flatMap { model.images[$0] })
          if let error { Notice(detail: error) }
          Button("Apply my report") { ask(.applyMine) }.buttonStyle(PrimaryStyle())
            .accessibilityIdentifier("compare.mine")
          Button("Keep team report") { ask(.useServer) }.buttonStyle(.bordered).controlSize(.large)
            .frame(maxWidth: .infinity).accessibilityIdentifier("compare.theirs")
          Text(
            "Your choice applies only to the version shown. If another edit arrives, review again."
          ).font(.footnote).foregroundStyle(Color.detailInk)
        }.padding(18)
      }
    }.confirmationDialog("Confirm your choice", isPresented: $confirm, titleVisibility: .visible) {
      Button(
        choice == .applyMine ? "Apply as a new revision" : "Discard my local report",
        role: choice == .applyMine ? nil : .destructive
      ) { resolve() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        choice == .applyMine
          ? "Your reading and note will replace the displayed team report. An attached photo replaces the previous one."
          : "Only this pending draft and its unsent photo will be discarded.")
    }
  }
  private func ask(_ resolution: Resolution) {
    choice = resolution
    shown = pending
    confirm = true
  }
  private func resolve() {
    guard let shown else { return }
    do {
      try model.resolve(shown, choice: choice)
      dismiss()
    } catch { self.error = Workspace.explain(error) }
  }
}
