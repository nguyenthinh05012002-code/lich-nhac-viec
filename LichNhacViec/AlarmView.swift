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
    @State private var flash = false
    @State private var shake = false
    @State private var player: AVAudioPlayer?
    @State private var hapticTimer: Timer?
    @State private var funnyLine = ""

    var body: some View {
        ZStack {
            (item.urgent && flash && !reduceMotion
                ? Color(red: 0.45, green: 0.05, blue: 0.05)
                : Color(red: 0.10, green: 0.08, blue: 0.07))
                .ignoresSafeArea()
            if item.urgent {
                RoundedRectangle(cornerRadius: 36)
                    .stroke(Color.red.opacity(flash ? 1 : 0.35),
                            lineWidth: flash ? 8 : 3)
                    .padding(10)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 28) {
                Spacer()
                if item.urgent {
                    Text("🚨 KHẨN CẤP 🚨")
                        .font(.title.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Color.red, in: Capsule())
                        .scaleEffect(flash && !reduceMotion ? 1.08 : 1)
                }
                bell
                VStack(spacing: 10) {
                    Text(DateFmt.time(item.dueDate))
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(item.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if !funnyLine.isEmpty {
                        Text(funnyLine)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                    }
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
                        Text(item.urgent ? "🚨 ĐÃ XONG" : "Đã xong")
                            .font(item.urgent ? .title3.weight(.heavy) : .headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, item.urgent ? 22 : 16)
                            .background(item.urgent ? Color.red : Color.green,
                                        in: RoundedRectangle(cornerRadius: 18))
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
                    Text(FunnyCopy.snoozeCaption)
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
                    .stroke((item.urgent ? Color.red : Color.orange).opacity(0.35), lineWidth: 2)
                    .frame(width: 150, height: 150)
                    .scaleEffect(ringing ? 1.8 : 1.0)
                    .opacity(ringing ? 0 : 0.7)
                    .animation(
                        .easeOut(duration: 1.6)
                            .repeatForever(autoreverses: false)
                            .delay(Double(i) * 0.5),
                        value: ringing)
            }
            // Animated GIF mascot (falls back to the static sticker)
            Group {
                if let customURL = CustomGIFStore.url(for: item.customGIFName) {
                    AnimatedGIFView(fileURL: customURL)
                        .frame(width: item.urgent ? 230 : 200,
                               height: item.urgent ? 230 : 200)
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                } else {
                    StickerAnimatedImage(
                        sticker: item.urgent ? .catUrgent
                            : (item.sticker == .happy ? .excited : item.sticker),
                        size: item.urgent ? 230 : 190)
                }
            }
                .shadow(color: (item.urgent ? Color.red : Color.orange).opacity(0.45),
                        radius: 24)
                .offset(x: item.urgent && shake && !reduceMotion ? -7 : 7)
                .rotationEffect(.degrees(item.urgent && shake && !reduceMotion ? -3 : 3))
        }
        .frame(height: 230)
    }

    private func start() {
        funnyLine = FunnyCopy.alarmLine(urgent: item.urgent)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) {
            appeared = true
        }
        if !reduceMotion {
            ringing = true
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
            if item.urgent {
                withAnimation(.easeInOut(duration: 0.38).repeatForever(autoreverses: true)) {
                    flash = true
                }
                withAnimation(.easeInOut(duration: 0.09).repeatForever(autoreverses: true)) {
                    shake = true
                }
            }
        }
        startSound()
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
        hapticTimer = Timer.scheduledTimer(withTimeInterval: item.urgent ? 0.8 : 1.6, repeats: true) { _ in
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
        let effectiveSound: AlarmSound = item.urgent ? .siren : item.sound
        guard let file = effectiveSound.fileName else { return }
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
        if done {
            NotificationManager.shared.cancelUrgentRepeats(itemID: item.id)
            store.markDone(id: item.id)
        }
        dismiss()
    }

    private func snooze(_ minutes: Int) {
        stop()
        NotificationManager.shared.snooze(
            itemID: item.id,
            title: item.isImportant ? "Quan trọng: \(item.title)" : item.title,
            body: "Hẹn lúc \(DateFmt.time(item.dueDate)) · \(LunarCalendar.from(item.dueDate).text)",
            sound: item.sound,
            minutes: minutes,
            urgent: item.urgent,
            customGIFName: item.customGIFName)
        dismiss()
    }
}


/// Cute bell mascot drawn with SwiftUI shapes: happy face, rosy cheeks and
/// twinkling sparkles, so the alarm feels like a little GIF.
struct BellMascot: View {
    let ringing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            sparkle(x: -92, y: -52, size: 22, color: .orange, delay: 0)
            sparkle(x: 94, y: -30, size: 17, color: .red, delay: 0.25)
            sparkle(x: 84, y: 42, size: 13, color: .yellow, delay: 0.5)

            // clapper
            Circle()
                .fill(Color(red: 0.95, green: 0.55, blue: 0.08))
                .frame(width: 34, height: 34)
                .offset(y: 78)
            // body dome
            Ellipse()
                .fill(Color(red: 1.0, green: 0.69, blue: 0.13))
                .frame(width: 132, height: 146)
                .offset(y: -6)
            // flared skirt
            Path { path in
                path.move(to: CGPoint(x: -66, y: 34))
                path.addLine(to: CGPoint(x: 66, y: 34))
                path.addLine(to: CGPoint(x: 86, y: 78))
                path.addLine(to: CGPoint(x: -86, y: 78))
                path.closeSubpath()
            }
            .fill(Color(red: 1.0, green: 0.69, blue: 0.13))
            .frame(width: 172, height: 112)
            .offset(y: 22)
            // bottom rim
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(red: 0.95, green: 0.55, blue: 0.08))
                .frame(width: 172, height: 18)
                .offset(y: 72)
            // glossy highlight
            Ellipse()
                .fill(Color.white.opacity(0.35))
                .frame(width: 34, height: 58)
                .offset(x: -30, y: -34)
            // knob
            Circle()
                .fill(Color(red: 0.95, green: 0.55, blue: 0.08))
                .frame(width: 30, height: 30)
                .offset(y: -86)
            // happy closed eyes
            eye.offset(x: -30, y: 2)
            eye.offset(x: 30, y: 2)
            // smile
            Path { path in
                path.addArc(center: CGPoint(x: 0, y: 8), radius: 17,
                            startAngle: .degrees(20), endAngle: .degrees(160),
                            clockwise: false)
            }
            .stroke(Color(red: 0.23, green: 0.16, blue: 0.13),
                    style: StrokeStyle(lineWidth: 6, lineCap: .round))
            .frame(width: 60, height: 40)
            .offset(y: 14)
            // rosy cheeks
            Ellipse()
                .fill(Color(red: 1.0, green: 0.59, blue: 0.55).opacity(0.85))
                .frame(width: 28, height: 17)
                .offset(x: -48, y: 26)
            Ellipse()
                .fill(Color(red: 1.0, green: 0.59, blue: 0.55).opacity(0.85))
                .frame(width: 28, height: 17)
                .offset(x: 48, y: 26)
        }
        .frame(width: 220, height: 210)
        .shadow(color: .orange.opacity(0.45), radius: 26, y: 10)
    }

    private var eye: some View {
        Path { path in
            path.addArc(center: .zero, radius: 11,
                        startAngle: .degrees(190), endAngle: .degrees(350),
                        clockwise: false)
        }
        .stroke(Color(red: 0.23, green: 0.16, blue: 0.13),
                style: StrokeStyle(lineWidth: 6, lineCap: .round))
        .frame(width: 30, height: 22)
    }

    private func sparkle(x: CGFloat, y: CGFloat, size: CGFloat,
                         color: Color, delay: Double) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(color)
            .scaleEffect(ringing && !reduceMotion ? 1.25 : 0.7)
            .opacity(ringing ? 1 : 0.35)
            .offset(x: x, y: y)
            .animation(
                .easeInOut(duration: 0.45)
                    .repeatForever(autoreverses: true)
                    .delay(delay),
                value: ringing)
    }
}
