import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("accentTheme") private var accentRaw = AccentTheme.blue.rawValue
    @AppStorage("appearance") private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage("defaultSound") private var defaultSoundRaw = AlarmSound.chime.rawValue
    @AppStorage("funnyMode") private var funnyMode = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        StickerImage(sticker: .cat, size: 64)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Lịch & Nhắc việc")
                                .font(.headline)
                            Text("🔥 Chuỗi \(store.streakDays) ngày · đã xong \(store.totalDone) việc")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    HStack(spacing: 14) {
                        ForEach(AccentTheme.allCases) { theme in
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                    accentRaw = theme.rawValue
                                }
                            } label: {
                                Circle()
                                    .fill(theme.color)
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        if accentRaw == theme.rawValue {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .scaleEffect(accentRaw == theme.rawValue ? 1.15 : 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(theme.label)
                        }
                    }
                    .padding(.vertical, 4)
                    Picker("Giao diện", selection: $appearanceRaw) {
                        ForEach(AppearanceMode.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                } header: {
                    Text("Màu sắc")
                }
                Section {
                    Picker("Chuông mặc định", selection: $defaultSoundRaw) {
                        ForEach(AlarmSound.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    HStack {
                        Text("Thông báo")
                        Spacer()
                        Text(store.notificationsDenied ? "Đang tắt" : "Đang bật")
                            .foregroundStyle(store.notificationsDenied ? .red : .green)
                            .fontWeight(.semibold)
                    }
                    if store.notificationsDenied {
                        Button("Mở Cài đặt") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                } header: {
                    Text("Báo thức")
                } footer: {
                    Text("App tự kêu đúng giờ kể cả khi đóng. Bản ký miễn phí cần gia hạn mỗi 7 ngày bằng AltStore trên máy tính.")
                }
                Section {
                    Toggle(isOn: $funnyMode) {
                        Label("Chế độ hài bựa", systemImage: "face.smiling")
                    }
                    .onChange(of: funnyMode) { _, _ in
                        // Refresh notification action labels to match.
                        NotificationManager.shared.setUp()
                    }
                    if funnyMode {
                        Text("Mèo sẽ cà khịa nhẹ nhàng khắp app 🐱")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Vui vẻ")
                } footer: {
                    Text("Bật: câu chữ hài hước, mèo phản ứng khi xong việc. Tắt: chữ nghiêm túc, gọn gàng.")
                }
                Section {
                    NavigationLink {
                        StickerGalleryView()
                    } label: {
                        HStack(spacing: 12) {
                            StickerAnimatedImage(sticker: .catShocked, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Kho meme mèo")
                                    .font(.body.weight(.medium))
                                Text("\(Sticker.gifStickers.count) GIF động + \(Sticker.allCases.count) sticker mèo/chuông")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Link(destination: URL(string: "https://giphy.com/search/cat")!) {
                        Label("Xem thêm meme mèo trên GIPHY", systemImage: "safari")
                    }
                } header: {
                    Text("Sticker")
                } footer: {
                    Text("GIF và sticker trong app là bộ vẽ riêng, đã ghép sẵn vào app, hiện động trên báo thức và thông báo. Liên kết GIPHY mở trong Safari.")
                }
            }
            .navigationTitle("Cài đặt")
        }
    }
}
