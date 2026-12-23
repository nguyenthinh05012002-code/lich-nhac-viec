import SwiftUI
import AVFoundation
import UIKit

/// Lively in-app alarm screen: ringing bell with radiating rings, pulsing
/// black card, looping alarm sound and a haptic pattern until the user
/// taps "Đã xong" or snoozes.
struct AlarmView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let item: ReminderItem

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringing = false
    @State private var appeared = false
    @State private var pulse = false
    @State private var player: AVAudioPlayer?
    @State private var hapticTimer: Timer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                bell
                VStack(spacing: 10) {
                    Text(DateFmt.time(item.dueDate))
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(item.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("\(DateFmt.full(item.dueDate)) · \(LunarCalendar.from(item.dueDate).text)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 32)
                Spacer()
                VStack(spacing: 14) {
                    Button {
                        finish(done: true)
                    } label: {
                        Text("Đã xong")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.green, in: RoundedRectangle(cornerRadius: 18))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(ElasticButtonStyle())
                    HStack(spacing: 12) {
                        ForEach([5, 10, 30], id: \.self) { minutes in
                            Button {
                                snooze(minutes)
                            } label: {
                                Text("\(minutes) phút")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(Color.white.opacity(0.14),
                                                in: RoundedRectangle(cornerRadius: 16))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(ElasticButtonStyle())
                        }
                    }
                    Text("Báo lại sau")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
            .scaleEffect(reduceMotion ? 1.0 : (pulse ? 1.012 : 1.0))
            .scaleEffect(appeared || reduceMotion ? 1.0 : 0.92)
            .opacity(appeared || reduceMotion ? 1.0 : 0.0)
        }
        .onAppear(perform: start)
        .onDisappear(perform: stop)
    }

    private var bell: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .stroke(Color.orange.opacity(0.35), lineWidth: 2)
                    .frame(width: 120, height: 120)
                    .scaleEffect(ringing ? 1.9 : 1.0)
                    .opacity(ringing ? 0 : 0.8)
                    .animation(
                        .easeOut(duration: 1.6)
                            .repeatForever(autoreverses: false)
                            .delay(Double(i) * 0.5),
                        value: ringing)
            }
            Circle()
                .fill(Color.orange)
                .frame(width: 104, height: 104)
                .shadow(color: .orange.opacity(0.55), radius: 28, y: 8)
            Image(systemName: "bell.fill")
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(.white)
                .rotationEffect(.degrees(ringing ? 14 : -14), anchor: .top)
                .animation(
                    .easeInOut(duration: 0.16).repeatForever(autoreverses: true),
                    value: ringing)
        }
        .frame(height: 220)
    }

    private func start() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) {
            appeared = true
        }
        if !reduceMotion {
            ringing = true
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        startSound()
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
        hapticTimer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { _ in
            let impact = UIImpactFeedbackGenerator(style: .heavy)
            impact.impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                impact.impactOccurred(intensity: 0.7)
            }
        }
    }

    private func stop() {
        player?.stop()
        player = nil
        hapticTimer?.invalidate()
        hapticTimer = nil
    }

    private func startSound() {
        guard let file = item.sound.fileName else { return }
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.play()
    }

    private func finish(done: Bool) {
        stop()
        if done { store.markDone(id: item.id) }
        dismiss()
    }

    private func snooze(_ minutes: Int) {
        stop()
        NotificationManager.shared.snooze(
            itemID: item.id,
            title: item.isImportant ? "Quan trọng: \(item.title)" : item.title,
            body: "Hẹn lúc \(DateFmt.time(item.dueDate)) · \(LunarCalendar.from(item.dueDate).text)",
            sound: item.sound,
            minutes: minutes)
        dismiss()
    }
}
