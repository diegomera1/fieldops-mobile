import SwiftUI
import UIKit

/// Original synthetic gauge used when running without physical camera hardware.
@MainActor
enum DemoCamera {
  static func render(_ task: Inspection, reading: Int) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let canvas = UIGraphicsImageRenderer(size: CGSize(width: 960, height: 640), format: format)
    return canvas.image { render in
      let ctx = render.cgContext
      let ink = UIColor(red: 0.092, green: 0.16, blue: 0.18, alpha: 1)
      let metal = UIColor(red: 0.47, green: 0.61, blue: 0.6, alpha: 1)
      let paper = UIColor(red: 0.97, green: 0.95, blue: 0.86, alpha: 1)
      let gold = UIColor(red: 0.99, green: 0.72, blue: 0.28, alpha: 1)
      func plate(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ color: UIColor)
      {
        color.setFill()
        UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r).fill()
      }
      func circle(_ x: Double, _ y: Double, _ radius: Double, _ color: UIColor) {
        color.setFill()
        ctx.fillEllipse(
          in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
      }
      func line(
        _ x: Double, _ y: Double, _ x1: Double, _ y1: Double, _ width: Double, _ color: UIColor
      ) {
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.move(to: CGPoint(x: x, y: y))
        ctx.addLine(to: CGPoint(x: x1, y: y1))
        ctx.strokePath()
      }
      func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ color: UIColor) {
        let style: [NSAttributedString.Key: Any] = [
          .font: UIFont.monospacedSystemFont(ofSize: size, weight: .semibold),
          .foregroundColor: color,
        ]
        let value = NSAttributedString(string: s, attributes: style)
        value.draw(at: CGPoint(x: x - value.size().width / 2, y: y))
      }
      plate(0, 0, 960, 640, 0, ink)
      for i in 0..<12 {
        plate(Double(i * 84), 0, 75, 640, 0, metal.withAlphaComponent(0.13))
      }
      ctx.setShadow(
        offset: CGSize(width: 9, height: 10), blur: 18,
        color: UIColor.black.withAlphaComponent(0.4).cgColor)
      plate(38, 32, 884, 568, 37, metal)
      ctx.setShadow(offset: .zero, blur: 0, color: nil)
      plate(52, 45, 856, 542, 27, UIColor(red: 0.23, green: 0.36, blue: 0.36, alpha: 1))
      for x in [85.0, 875.0] {
        for y in [81.0, 551.0] {
          circle(x, y, 16, ink)
          circle(x, y - 2, 13, metal)
          line(x - 6, y + 3, x + 6, y - 7, 3, ink)
        }
      }
      plate(585, 161, 235, 315, 18, ink)
      plate(598, 176, 209, 43, 7, gold)
      text("TEST  /  01", 702, 182, 24, ink)
      text(task.asset, 702, 247, 46, paper)
      for i in 0..<37 {
        let width = Double((i * 13) % 3 + 1)
        plate(620 + Double(i) * 4.5, 341, width, 51, 0, paper)
      }
      text("DEMO ASSET", 702, 419, 20, metal)
      let cx = 340.0
      let cy = 312.0
      circle(cx + 7, cy + 13, 223, ink.withAlphaComponent(0.47))
      circle(cx, cy, 222, ink)
      circle(cx, cy, 209, UIColor.lightGray)
      circle(cx, cy, 201, ink)
      circle(cx, cy, 193, paper)
      let range = max(100.0, Double(task.targetHigh) * 1.35, Double(reading) * 1.2)
      for n in 0...50 {
        let angle = (135 + Double(n) * 5.4) * Double.pi / 180
        let start = n % 5 == 0 ? 148.0 : 163.0
        line(
          cx + start * cos(angle), cy + start * sin(angle), cx + 178 * cos(angle),
          cy + 178 * sin(angle), n % 5 == 0 ? 5 : 2, ink)
        if n % 10 == 0 {
          text(
            String(Int(round(Double(n) * range / 50))), cx + 119 * cos(angle),
            cy + 119 * sin(angle) - 11, 22, ink)
        }
      }
      let angle = (135 + Double(reading) / range * 270) * Double.pi / 180
      let red = UIColor(red: 0.82, green: 0.21, blue: 0.14, alpha: 1)
      line(
        cx - 34 * cos(angle), cy - 34 * sin(angle), cx + 163 * cos(angle), cy + 163 * sin(angle), 8,
        red)
      circle(cx, cy, 21, ink)
      circle(cx, cy, 9, metal)
      plate(255, 418, 170, 49, 9, ink)
      text(String(reading) + " " + task.unit, 340, 426, 25, paper)
      text("SYNTHETIC FIXTURE", 480, 537, 18, paper)
    }
  }

  static func jpeg(_ image: UIImage) throws -> Data {
    guard image.size.width > 0, image.size.height > 0 else {
      throw FieldError.invalid("image_size")
    }
    let factor = min(1, 1024 / max(image.size.width, image.size.height))
    let size = CGSize(
      width: (image.size.width * factor).rounded(), height: (image.size.height * factor).rounded())
    let style = UIGraphicsImageRendererFormat()
    style.opaque = true
    style.scale = 1
    style.preferredRange = .standard
    let clean = UIGraphicsImageRenderer(size: size, format: style).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    for quality in [0.83, 0.67, 0.50, 0.34] {
      if let data = clean.jpegData(compressionQuality: quality),
        let normalized = stripMetadata(data),
        normalized.count <= Photograph.maximum, UIImage(data: normalized) != nil
      {
        return normalized
      }
    }
    throw FieldError.invalid("image_size")
  }

  // Discard application and comment segments, even in an encoded thumbnail.
  private static func stripMetadata(_ data: Data) -> Data? {
    let bytes = [UInt8](data)
    guard bytes.count >= 32, bytes[0] == 255, bytes[1] == 216 else { return nil }
    var out = Data([255, 216])
    var i = 2
    while i + 4 < bytes.count {
      guard bytes[i] == 255 else { return nil }
      let tag = bytes[i + 1]
      if tag == 0xda {
        out.append(contentsOf: bytes[i...])
        return out
      }
      let length = Int(bytes[i + 2]) * 256 + Int(bytes[i + 3])
      guard length > 2, i + 2 + length <= bytes.count else { return nil }
      if !(0xe0...0xef).contains(tag) && tag != 0xfe {
        out.append(contentsOf: bytes[i..<(i + 2 + length)])
      }
      i += 2 + length
    }
    return nil
  }
}

struct HardwareCamera: UIViewControllerRepresentable {
  let done: (UIImage?) -> Void
  func makeCoordinator() -> Delegate { Delegate(done: done) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let camera = UIImagePickerController()
    camera.sourceType = .camera
    camera.cameraCaptureMode = .photo
    camera.delegate = context.coordinator
    return camera
  }
  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
  @MainActor
  final class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let done: (UIImage?) -> Void
    init(done: @escaping (UIImage?) -> Void) { self.done = done }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      done(info[.originalImage] as? UIImage)
    }
  }
}

struct TestCameraView: View {
  @Environment(\.dismiss) private var dismiss
  let image: UIImage
  let save: (Data) -> Void
  @State private var captured: Data?
  @State private var error: String?
  var body: some View {
    VStack(spacing: 22) {
      HStack {
        Button {
          dismiss()
        } label: {
          Text("Cancel").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.accessibilityIdentifier("camera.cancel")
        Spacer()
        Label("Test camera", systemImage: "camera.fill").font(.headline)
      }.foregroundStyle(.white)
      Spacer()
      Image(uiImage: image).resizable().scaledToFit()
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.22)))
        .accessibilityLabel("Synthetic equipment gauge")
      Text(captured == nil ? "Generated test scene" : "Photo ready for inspection")
        .font(.headline)
      Text("Local fixture · No camera or photo library access")
        .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8))
      if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
      Spacer()
      if let captured {
        HStack {
          Button {
            self.captured = nil
          } label: {
            Text("Retake").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
          }.foregroundStyle(.white)
          Spacer()
          Button("Use photo") {
            save(captured)
            dismiss()
          }
          .buttonStyle(.borderedProminent).tint(Color.mint).foregroundStyle(.black)
          .accessibilityIdentifier("camera.use")
        }.controlSize(.large)
      } else {
        Button {
          do { captured = try DemoCamera.jpeg(image) } catch {
            self.error = Workspace.explain(error)
          }
        } label: {
          Circle().foregroundStyle(.white).frame(width: 65, height: 65)
            .padding(5).overlay(Circle().stroke(.white, lineWidth: 2.5))
        }
        .accessibilityLabel("Capture test image").accessibilityIdentifier("camera.capture")
      }
    }.padding(24).background(Color(red: 0.04, green: 0.09, blue: 0.10).ignoresSafeArea())
      .foregroundStyle(.white)
  }
}
