import SwiftUI

/// Pomodoro-style focus timer with animated ring; rings via local
/// notification even if the app is closed.
struct FocusView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var totalSeconds = 25 * 60
    @State private var remaining = 25 * 60
    @State private var running = false
    @State private var endDate: Date?
    @State private var finishedCount = 0

    private let presets = [(label: "Tập trung 25", minutes: 25),
                           (label: "Nghỉ 5", minutes: 5),
                           (label: "Sâu 50", minutes: 50)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()
                ZStack {
                    ProgressRing(fraction: fraction, size: 240, lineWidth: 16, showLabel: false)
                    VStack(spacing: 6) {
                        StickerImage(sticker: running ? .study : .cat, size: 72)
                            .scaleEffect(running && !reduceMotion ? 1.06 : 1)
                            .animation(.easeInOut(duration: 0.9)
                                .repeatForever(autoreverses: true), value: running)
                        Text(timeText)
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(running ? "Đang tập trung…" : "Sẵn sàng chưa?")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    ForEach(presets, id: \.minutes) { preset in
                        Button(preset.label) { select(minutes: preset.minutes) }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(totalSeconds == preset.minutes * 60
                                        ? Color.accentColor : Color.secondary.opacity(0.15),
                                        in: Capsule())
                            .foregroundStyle(totalSeconds == preset.minutes * 60
                                             ? Color.white : Color.primary)
                    }
                }
                HStack(spacing: 14) {
                    Button {
                        running ? pause() : start()
                    } label: {
                        Label(running ? "Tạm dừng" : "Bắt đầu",
                              systemImage: running ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(ElasticButtonStyle())
                    Button { reset() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.headline)
                            .frame(width: 56, height: 52)
                            .background(Color.secondary.opacity(0.15),
                                        in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(ElasticButtonStyle())
                    .accessibilityLabel("Đặt lại")
                }
                .padding(.horizontal, 24)
                if finishedCount > 0 {
                    Text("🔥 Đã hoàn thành \(finishedCount) phiên hôm nay")
                        .font(.subheadline.weight(.semibold))
                }
                Spacer()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tập trung")
            .sensoryFeedback(.success, trigger: finishedCount)
            .task(id: running) {
                guard running else { return }
                while running, !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    tick()
                }
            }
        }
    }

    private var fraction: Double {
        totalSeconds == 0 ? 0 : 1 - Double(remaining) / Double(totalSeconds)
    }
    private var timeText: String {
        String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }

    private func select(minutes: Int) {
        stopNotification()
        running = false
        totalSeconds = minutes * 60
        remaining = totalSeconds
        endDate = nil
    }
    private func start() {
        if remaining <= 0 { remaining = totalSeconds }
        endDate = Date().addingTimeInterval(TimeInterval(remaining))
        running = true
        NotificationManager.shared.scheduleFocusEnd(
            after: TimeInterval(remaining), label: "Hết giờ tập trung")
    }
    private func pause() {
        running = false
        stopNotification()
    }
    private func reset() {
        running = false
        remaining = totalSeconds
        endDate = nil
        stopNotification()
    }
    private func stopNotification() {
        NotificationManager.shared.cancelFocusEnd()
    }
    private func tick() {
        guard let endDate else { return }
        remaining = max(0, Int(endDate.timeIntervalSinceNow.rounded()))
        if remaining <= 0 {
            running = false
            finishedCount += 1
        }
    }
}
