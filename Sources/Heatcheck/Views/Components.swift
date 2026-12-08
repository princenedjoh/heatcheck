import SwiftUI

enum Level {
    case good, warning, critical, neutral
    var color: Color {
        switch self { case .good: .green; case .warning: .orange; case .critical: .red; case .neutral: .secondary }
    }
    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        case .neutral: "minus.circle"
        }
    }
}

// MARK: - Layout

/// Scrolling page with a large title, like System Settings detail panes.
struct Page<Content: View>: View {
    let title: String
    let subtitle: String?
    let navTitle: String
    @ViewBuilder var content: Content

    init(_ title: String, subtitle: String? = nil, navTitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.subtitle = subtitle; self.navTitle = navTitle ?? title; self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.largeTitle.weight(.bold))
                    if let subtitle { Text(subtitle).font(.title3).foregroundStyle(.secondary) }
                }
                .padding(.bottom, 4)
                content
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(navTitle)
    }
}

struct Card<Content: View, Accessory: View>: View {
    let title: String?
    let symbol: String?
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    init(_ title: String? = nil, symbol: String? = nil,
         @ViewBuilder accessory: () -> Accessory = { EmptyView() },
         @ViewBuilder content: () -> Content) {
        self.title = title; self.symbol = symbol; self.accessory = accessory(); self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || !(Accessory.self == EmptyView.self) {
                HStack(alignment: .firstTextBaseline) {
                    if let title {
                        Label {
                            Text(title).font(.headline)
                        } icon: {
                            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
                        }
                    }
                    Spacer(minLength: 8)
                    accessory
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary.opacity(0.55), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
    }
}

struct StatusPill: View {
    let text: String
    let level: Level
    var body: some View {
        Label(text, systemImage: level.symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(level.color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(level.color.opacity(0.12), in: .capsule)
    }
}

/// Big number with unit and caption.
struct Metric: View {
    let value: String
    var unit: String? = nil
    let caption: String
    var level: Level = .neutral

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(level == .neutral ? .primary : level.color)
                    .contentTransition(.numericText())
                if let unit { Text(unit).font(.title3).foregroundStyle(.secondary) }
            }
            Text(caption).font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct LearnMore: View {
    @Environment(Monitor.self) private var monitor
    let topic: String
    var label: String? = nil

    var body: some View {
        Button {
            monitor.show(topic)
        } label: {
            Label(label ?? GuideTopic.find(topic)?.title ?? "Learn more", systemImage: "info.circle")
        }
        .buttonStyle(.link)
        .font(.callout)
    }
}

/// Arc gauge (270°) used for fans and CPU speed.
struct Ring: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(.quaternary, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle().trim(from: 0, to: 0.75 * max(0.001, min(fraction, 1)))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .animation(.smooth(duration: 0.6), value: fraction)
        }
        .rotationEffect(.degrees(135))
    }
}

/// Horizontal bar with markers, e.g. 60 W negotiated of an 87 W charger on a 96 W machine.
struct ScaleBar: View {
    struct Marker: Identifiable { let id = UUID(); let value: Double; let label: String }
    let value: Double
    let max: Double
    let color: Color
    var markers: [Marker] = []

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(.quaternary).frame(height: 10)
                Capsule().fill(color.gradient)
                    .frame(width: Swift.max(10, w * Swift.min(value / max, 1)), height: 10)
                    .animation(.smooth, value: value)
                ForEach(markers) { m in
                    let x = w * Swift.min(m.value / max, 1)
                    Rectangle().fill(.secondary).frame(width: 1.5, height: 16)
                        .position(x: x, y: 5)
                    Text(m.label).font(.caption).foregroundStyle(.secondary).fixedSize()
                        .position(x: x, y: 24)
                }
            }
        }
        .frame(height: 40)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var level: Level = .neutral
    var body: some View {
        LabeledContent {
            Text(value).monospacedDigit().foregroundStyle(level == .neutral ? .primary : level.color)
        } label: {
            Text(label).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

extension Double {
    var rpm: String { formatted(.number.precision(.fractionLength(0)).grouping(.automatic)) }
    var oneDecimal: String { formatted(.number.precision(.fractionLength(1))) }
    var whole: String { formatted(.number.precision(.fractionLength(0))) }
}

func temperatureLevel(_ c: Double) -> Level {
    c >= 90 ? .critical : c >= 75 ? .warning : .good
}
