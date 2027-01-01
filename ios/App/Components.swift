import SwiftUI

extension Color {
  static let detailInk = Color(
    uiColor: UIColor { theme in
      theme.userInterfaceStyle == .dark
        ? UIColor(red: 0.76, green: 0.83, blue: 0.81, alpha: 1)
        : UIColor(red: 0.285, green: 0.355, blue: 0.345, alpha: 1)
    })
  static let pine = Color(red: 0.035, green: 0.225, blue: 0.198)
  static let lime = Color(red: 0.79, green: 0.95, blue: 0.59)
  static let action = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.40, green: 0.88, blue: 0.68, alpha: 1)
        : UIColor(red: 0, green: 0.37, blue: 0.29, alpha: 1)
    })
  static let caution = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.79, blue: 0.52, alpha: 1)
        : UIColor(red: 0.58, green: 0.275, blue: 0.028, alpha: 1)
    })
  static let canvas = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.055, green: 0.085, blue: 0.084, alpha: 1)
        : UIColor(red: 0.953, green: 0.963, blue: 0.943, alpha: 1)
    })
  static let sheet = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.102, green: 0.15, blue: 0.145, alpha: 1) : UIColor.white
    })
}

extension View {
  func paper(_ gap: CGFloat = 17) -> some View {
    self.padding(gap)
      .background(Color.sheet, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(
          Color.primary.opacity(0.065), lineWidth: 1))
  }
  func smallHeading() -> some View {
    self.font(.caption.weight(.semibold)).tracking(1).textCase(.uppercase)
  }
}

struct PrimaryStyle: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.headline).frame(maxWidth: .infinity, minHeight: 27)
      .padding(.vertical, 14).padding(.horizontal, 12).foregroundStyle(.white)
      .background(Color.pine, in: RoundedRectangle(cornerRadius: 15))
      .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.3), lineWidth: 1))
      .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.52)
  }
}

struct Emblem: View {
  var side: CGFloat = 40
  var body: some View {
    ZStack {
      Image(systemName: "viewfinder").resizable().scaledToFit().fontWeight(.semibold)
      Image(systemName: "checkmark").resizable().scaledToFit().fontWeight(.bold).padding(
        side * 0.14)
    }
    .padding(side * 0.18).frame(width: side, height: side).foregroundStyle(Color.lime)
    .background(Color.pine, in: RoundedRectangle(cornerRadius: side * 0.29))
    .accessibilityHidden(true)
  }
}

struct ConnectionPill: View {
  let connection: Connection
  var body: some View {
    let active = connection == .online || connection == .syncing
    HStack(spacing: 6) {
      Image(
        systemName: connection == .online
          ? "checkmark.icloud.fill"
          : connection == .syncing ? "arrow.triangle.2.circlepath" : "icloud.slash")
      Text(connection.label)
    }
    .font(.caption.weight(.semibold)).padding(.vertical, 7).padding(.horizontal, 11)
    .foregroundStyle(active ? Color.action : Color.caution)
    .background((active ? Color.action : Color.caution).opacity(0.10), in: Capsule())
    .accessibilityElement(children: .combine).accessibilityIdentifier("status")
  }
}
struct Notice: View {
  let detail: String
  var body: some View {
    Label(detail, systemImage: "exclamationmark.circle").font(.subheadline.weight(.medium))
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(13).foregroundStyle(Color.caution)
      .background(Color.caution.opacity(0.095), in: RoundedRectangle(cornerRadius: 14))
  }
}

struct StatusLine: View {
  let row: Card
  var label: String {
    if row.conflicted { return "Compare changes" }
    if row.pending?.reason != nil { return "Review report" }
    if row.pending != nil { return "Waiting to sync" }
    return row.result.label
  }
  var symbol: String {
    if row.conflicted || row.pending?.reason != nil { return "arrow.triangle.branch" }
    if row.pending != nil { return "arrow.up.circle" }
    if row.result == .checked { return "checkmark.circle.fill" }
    if row.result == .attention { return "exclamationmark.triangle" }
    return "circle"
  }
  var tint: Color {
    if row.conflicted || row.pending?.reason != nil || row.result == .attention { return .caution }
    if row.result == .scheduled { return .detailInk }
    return .action
  }
  var body: some View {
    Label(label, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(tint)
  }
}

struct Equipment: View {
  let asset: String
  var icon: String {
    switch asset.first {
    case "P": "gauge.with.dots.needle.50percent"
    case "H": "humidity.fill"
    case "F": "fanblades.fill"
    case "A": "wind"
    default: "shippingbox.fill"
    }
  }
  var body: some View {
    Image(systemName: icon).font(.title2.weight(.medium))
      .frame(width: 47, height: 47)
      .foregroundStyle(Color.action).background(
        Color.action.opacity(0.09), in: RoundedRectangle(cornerRadius: 14)
      )
      .accessibilityHidden(true)
  }
}

struct JobLabel: View {
  let row: Card
  var compact = false

  @Environment(\.dynamicTypeSize) private var typeSize

  private var details: AnyLayout {
    if compact && typeSize <= .large {
      return AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }
    return AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
  }

  var body: some View {
    HStack(spacing: compact ? 8 : 14) {
      if !compact { Equipment(asset: row.task.asset) }
      VStack(alignment: .leading, spacing: compact ? 4 : 5) {
        Text(row.task.title).font(.headline)
        // Keep the same accessible elements when larger text moves the status below the location.
        details {
          Text(row.task.asset + " · " + row.task.location)
            .font(.subheadline).foregroundStyle(Color.detailInk)
            .frame(maxWidth: .infinity, alignment: .leading)
          StatusLine(row: row)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(
        Color.detailInk)
    }.paper(compact ? 10 : 12)
      .contentShape(Rectangle())
      .accessibilityElement(children: .combine)
  }
}

struct PhotoThumb: View {
  let data: Data
  var body: some View {
    if let image = UIImage(data: data) {
      Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel("Attached inspection evidence")
        .accessibilityIdentifier("photo.preview")
    }
  }
}
