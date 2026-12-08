import SwiftUI

struct FixListView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        let items = m.checklist
        let done = items.filter { $0.state == .done }.count
        Page("Fix List", subtitle: "Cheapest first. Each item checks itself on this Mac where macOS allows it.") {
            Card {
                HStack(spacing: 18) {
                    ZStack {
                        Ring(fraction: Double(done) / Double(max(items.count, 1)), color: .green, lineWidth: 8)
                        Text("\(done)/\(items.count)").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                    }
                    .frame(width: 70, height: 70)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(done == items.count ? "Everything's done" : "\(items.count - done) left").font(.title2.weight(.semibold))
                        Text("Items marked \"Needs a repair shop\" can only be fixed by opening the Mac. Do the free ones first: they reduce heat and sudden shut-offs until then.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            VStack(spacing: 10) {
                ForEach(items) { FixRow(item: $0) }
            }
        }
    }
}

private struct FixRow: View {
    @Environment(Monitor.self) private var m
    let item: CheckItem
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: item.state.symbol)
                    .font(.title2)
                    .foregroundStyle(color)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(item.title).font(.headline)
                            .strikethrough(item.state == .done, color: .secondary)
                        Text(item.cost)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(.quaternary, in: .capsule)
                            .foregroundStyle(.secondary)
                    }
                    Text(item.detail).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                actionButton
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(expanded ? "Hide how" : "Show how")
            }
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    Label(item.how, systemImage: "hand.point.right").fixedSize(horizontal: false, vertical: true)
                    if let e = item.evidence {
                        Label(e, systemImage: "checkmark.seal").font(.callout).foregroundStyle(.secondary)
                    }
                    if let t = item.topic { LearnMore(topic: t) }
                }
                .padding(.leading, 40)
                .padding(.top, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(16)
        .background(.quinary.opacity(0.55), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
        .clipShape(.rect(cornerRadius: 12))
    }

    private var color: Color {
        switch item.state {
        case .done: .green
        case .needsRepair: .orange
        case .todo, .unknown: .secondary
        }
    }

    @ViewBuilder private var actionButton: some View {
        switch item.action {
        case .settings(let pane, let title):
            if item.state != .done { Button(title) { Open.settings(pane) } }
        case .measure(let path):
            if m.measuring.contains(path) { ProgressView().controlSize(.small) }
            else { Button(m.folderSizes[path] == nil ? "Measure" : "Measure again") { m.measure(path) } }
        case .confirm:
            Toggle("I've done this", isOn: Binding(
                get: { m.confirmed.contains(item.id) },
                set: { on in if on { m.confirmed.insert(item.id) } else { m.confirmed.remove(item.id) } }))
            .toggleStyle(.checkbox)
        case .none:
            EmptyView()
        }
    }
}
