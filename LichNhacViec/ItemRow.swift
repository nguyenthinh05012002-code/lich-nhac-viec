import SwiftUI

struct ItemRow: View {
    @EnvironmentObject private var store: Store
    let item: ReminderItem

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    store.toggleDone(item)
                }
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .symbolEffect(.bounce, value: item.isDone)
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(item.isDone ? Color.green : Color.secondary.opacity(0.5))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: item.isDone)

            StickerImage(sticker: item.urgent ? .catUrgent : item.sticker, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.body.weight(item.urgent ? .bold : .medium))
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary
                                         : (item.urgent ? Color.red : .primary))
                    if item.urgent && !item.isDone {
                        Text("🚨 KHẨN CẤP")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.red, in: Capsule())
                    }
                    if item.isImportant {
                        Image(systemName: "flag.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if item.repeatRule != .none {
                        Image(systemName: "repeat")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if !item.note.isEmpty {
                    Text(item.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text("\(DateFmt.short(item.dueDate)) · \(LunarCalendar.from(item.dueDate).text)")
                    .font(.caption.weight(item.isOverdue ? .bold : .regular))
                    .foregroundStyle(item.isOverdue ? Color.red : Color.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 6)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.primary.opacity(0.05), lineWidth: 1))
    }
}

/// Staggered spring entrance, GSAP-style but native SwiftUI.
/// Honours Reduce Motion: content appears immediately, no travel.
struct EntranceModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .scaleEffect(shown || reduceMotion ? 1 : 0.98)
            .onAppear {
                guard !reduceMotion else { shown = true; return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82)
                    .delay(min(Double(index), 12) * 0.055)) {
                    shown = true
                }
            }
    }
}

extension View {
    func entrance(_ index: Int = 0) -> some View {
        modifier(EntranceModifier(index: index))
    }
}

/// Elastic press feedback for primary buttons.
struct ElasticButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
            .animation(.spring(response: 0.32, dampingFraction: 0.55),
                       value: configuration.isPressed)
    }
}
