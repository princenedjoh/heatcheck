import SwiftUI

struct GuideView: View {
    @Environment(Monitor.self) private var m
    @State private var query = ""

    var body: some View {
        @Bindable var m = m
        HSplitView {
            List(selection: $m.guideTopic) {
                ForEach(categories, id: \.self) { c in
                    SwiftUI.Section(c) {
                        ForEach(filtered.filter { $0.category == c }) { t in
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title)
                                    Text(t.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                .padding(.vertical, 3)
                            } icon: {
                                Image(systemName: t.symbol)
                            }
                            .tag(t.id)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 360)
            .searchable(text: $query, placement: .toolbar, prompt: "Search the guide")

            Group {
                if let t = m.guideTopic.flatMap(GuideTopic.find) {
                    TopicDetail(topic: t)
                } else {
                    ContentUnavailableView("Pick a topic", systemImage: "book",
                                           description: Text("Plain-language explanations of everything Heatcheck shows."))
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Guide")
        .onAppear { if m.guideTopic == nil { m.guideTopic = GuideTopic.all.first?.id } }
    }

    private var filtered: [GuideTopic] {
        guard !query.isEmpty else { return GuideTopic.all }
        return GuideTopic.all.filter {
            ($0.title + " " + $0.summary + " " + $0.body.joined(separator: " ")).localizedCaseInsensitiveContains(query)
        }
    }
    private var categories: [String] {
        var seen: [String] = []
        for t in filtered where !seen.contains(t.category) { seen.append(t.category) }
        return seen
    }
}

private struct TopicDetail: View {
    let topic: GuideTopic
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: topic.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 56, height: 56)
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 6) {
                    Text(topic.category).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text(topic.title).font(.largeTitle.weight(.bold))
                }
                Text(topic.summary).font(.title3).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                ForEach(topic.body, id: \.self) { p in
                    Text(.init(p)).font(.body).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(32)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(topic.id)
    }
}
