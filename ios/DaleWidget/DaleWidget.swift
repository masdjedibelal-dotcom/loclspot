import WidgetKit
import SwiftUI

// dale-Widget: zeigt, was gerade in deiner Nähe los ist.
// Daten schreibt die App über home_widget in die App Group.

private let appGroup = "group.com.masdjedi.locl"
private let berry = Color(red: 200/255, green: 70/255, blue: 110/255)
private let berryLight = Color(red: 247/255, green: 227/255, blue: 234/255)

struct Spot {
  let name: String
  let meta: String
  let live: Bool
}

struct DaleEntry: TimelineEntry {
  let date: Date
  let headline: String
  let spots: [Spot]
}

struct DaleProvider: TimelineProvider {
  func read() -> DaleEntry {
    let d = UserDefaults(suiteName: appGroup)
    var spots: [Spot] = []
    for k in 1...3 {
      let name = d?.string(forKey: "top\(k)") ?? ""
      if name.isEmpty { continue }
      spots.append(Spot(name: name, meta: d?.string(forKey: "top\(k)_meta") ?? "", live: d?.bool(forKey: "top\(k)_live") ?? false))
    }
    return DaleEntry(
      date: Date(),
      headline: d?.string(forKey: "headline") ?? "Schau, was um dich los ist",
      spots: spots
    )
  }

  func placeholder(in context: Context) -> DaleEntry {
    DaleEntry(date: Date(), headline: "3 Freunde gerade unterwegs", spots: [
      Spot(name: "Café am Eck", meta: "4 da · 2 Momente", live: true),
      Spot(name: "Isarufer", meta: "6 da", live: true),
      Spot(name: "Bar Centrale", meta: "Bar · 400 m", live: false),
    ])
  }

  func getSnapshot(in context: Context, completion: @escaping (DaleEntry) -> Void) {
    completion(context.isPreview ? placeholder(in: context) : read())
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DaleEntry>) -> Void) {
    let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
    completion(Timeline(entries: [read()], policy: .after(next)))
  }
}

struct Wordmark: View {
  var body: some View {
    HStack(spacing: 3) {
      Image(systemName: "mappin.circle.fill").foregroundStyle(berry)
      Text("dale.").font(.system(size: 15, weight: .heavy, design: .rounded))
    }
  }
}

struct SpotRow: View {
  let spot: Spot
  var body: some View {
    HStack(alignment: .center, spacing: 8) {
      Circle().fill(spot.live ? berry : Color.secondary.opacity(0.35)).frame(width: 8, height: 8)
      VStack(alignment: .leading, spacing: 0) {
        Text(spot.name).font(.system(size: 13, weight: .heavy, design: .rounded)).lineLimit(1)
        if !spot.meta.isEmpty {
          Text(spot.meta).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
        }
      }
    }
  }
}

struct DaleWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: DaleEntry

  var headline: some View {
    Text(entry.headline)
      .font(.system(size: family == .systemSmall ? 16 : 18, weight: .heavy, design: .rounded))
      .lineLimit(3)
  }

  var body: some View {
    Group {
      if family == .systemSmall {
        VStack(alignment: .leading, spacing: 6) {
          Wordmark()
          Spacer(minLength: 0)
          headline
          if let first = entry.spots.first { SpotRow(spot: first) }
        }
      } else {
        HStack(alignment: .top, spacing: 14) {
          VStack(alignment: .leading, spacing: 6) {
            Wordmark()
            Spacer(minLength: 0)
            headline
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(entry.spots.enumerated()), id: \.offset) { _, s in SpotRow(spot: s) }
            if entry.spots.isEmpty {
              Text("Öffne dale, um Orte in deiner Nähe zu sehen.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
          }
          .padding(10)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(RoundedRectangle(cornerRadius: 16).fill(berryLight))
        }
      }
    }
    .widgetURL(URL(string: "dale://home"))
    .daleWidgetBackground()
  }
}

extension View {
  /// Ab iOS 17 verlangt WidgetKit einen Container-Hintergrund, davor reicht
  /// ein normaler Hintergrund mit Innenabstand.
  @ViewBuilder func daleWidgetBackground() -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { Color(.systemBackground) }
    } else {
      padding().background(Color(.systemBackground))
    }
  }
}

@main
struct DaleWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DaleWidget", provider: DaleProvider()) { entry in
      DaleWidgetView(entry: entry)
    }
    .configurationDisplayName("dale")
    .description("Was gerade in deiner Nähe los ist.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
