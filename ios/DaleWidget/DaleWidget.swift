import WidgetKit
import SwiftUI

// dale-Widget: zeigt, was gerade in deiner Nähe los ist.
// Daten schreibt die App über home_widget in die App Group.

private let appGroup = "group.com.masdjedi.locl"
private let berry = Color(red: 200/255, green: 70/255, blue: 110/255)
private let berryLight = Color(red: 247/255, green: 227/255, blue: 234/255)

struct DaleEntry: TimelineEntry {
  let date: Date
  let hotName: String
  let hotMeta: String
  let hotHeat: Int
  let live: Int
  let meetups: Int
  let streak: Int
  let moments: Int
}

struct DaleProvider: TimelineProvider {
  func read() -> DaleEntry {
    let d = UserDefaults(suiteName: appGroup)
    return DaleEntry(
      date: Date(),
      hotName: d?.string(forKey: "hot_name") ?? "Entdecke deine Stadt",
      hotMeta: d?.string(forKey: "hot_meta") ?? "",
      hotHeat: d?.integer(forKey: "hot_heat") ?? 0,
      live: d?.integer(forKey: "live") ?? 0,
      meetups: d?.integer(forKey: "meetups") ?? 0,
      streak: d?.integer(forKey: "streak") ?? 0,
      moments: d?.integer(forKey: "moments") ?? 0
    )
  }

  func placeholder(in context: Context) -> DaleEntry {
    DaleEntry(date: Date(), hotName: "Café am Eck", hotMeta: "Kaffee · 300 m", hotHeat: 6, live: 12, meetups: 3, streak: 4, moments: 8)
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

struct Stat: View {
  let value: String
  let label: String
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(value).font(.system(size: 20, weight: .heavy, design: .rounded))
      Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
    }
  }
}

struct DaleWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: DaleEntry

  var hot: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(entry.hotHeat > 0 ? "🔥 Gerade angesagt" : "✨ Tipp für dich")
        .font(.system(size: 11, weight: .bold)).foregroundStyle(berry)
      Text(entry.hotName).font(.system(size: 17, weight: .heavy, design: .rounded)).lineLimit(2)
      if !entry.hotMeta.isEmpty {
        Text(entry.hotMeta).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
      }
    }
  }

  var body: some View {
    Group {
      if family == .systemSmall {
        VStack(alignment: .leading, spacing: 6) {
          Wordmark()
          Spacer(minLength: 0)
          hot
          Text("\(entry.live) unterwegs").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
        }
      } else {
        HStack(alignment: .top, spacing: 14) {
          VStack(alignment: .leading, spacing: 6) {
            Wordmark()
            Spacer(minLength: 0)
            hot
          }
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 8) {
            Stat(value: "\(entry.live)", label: "gerade unterwegs")
            Stat(value: "\(entry.meetups)", label: "suchen Begleitung")
            Stat(value: entry.streak > 0 ? "🔥\(entry.streak)" : "\(entry.moments)", label: entry.streak > 0 ? "Tage Streak" : "Momente heute")
          }
          .padding(10)
          .background(RoundedRectangle(cornerRadius: 16).fill(berryLight))
        }
      }
    }
    .widgetURL(URL(string: "dale://home"))
    .containerBackground(for: .widget) { Color(.systemBackground) }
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
