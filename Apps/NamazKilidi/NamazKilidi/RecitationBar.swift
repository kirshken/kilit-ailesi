import KilitCore
import KilitDesign
import SwiftUI

/// Dinleme şeridi: kapalıyken açık olan sureyi önerir, çalarken süre ve düğmeleri gösterir.
struct RecitationBar: View {
    /// Ekrandaki sure; `nil` ise şerit yalnızca ses açıkken görünür.
    var surah: Int?
    @EnvironmentObject private var player: RecitationPlayer
    /// Kaydırırken gösterilen saniye.
    @State private var dragged: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let current = player.surah {
                active(current)
            } else if let surah {
                offer(surah)
            }
            if let error = player.error {
                Text(error).font(.sky(15, .semibold)).padding(.bottom, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 22)
        .foregroundStyle(Sky.ink)
        .background(Sky.amber)
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func offer(_ surah: Int) -> some View {
        HStack(spacing: Spacing.s) {
            Button { player.play(surah) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill")
                    Text(L("Dinle: \(Surahs.names[surah - 1])")).font(.sky(17, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            storage(surah)
        }
    }

    private func active(_ surah: Int) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(Surahs.names[surah - 1]).font(.sky(18, .heavy, relativeTo: .headline)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: Spacing.s)
                HStack(spacing: 4) {
                    icon("gobackward.15", L("15 saniye geri")) { player.seek(to: player.time - 15) }
                    if player.isWaiting {
                        // Beklerken de durdurulabilir.
                        Button { player.pause() } label: { ProgressView().tint(Sky.ink).frame(width: 48, height: 48) }
                            .accessibilityLabel(L("Durdur"))
                    } else {
                        icon(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? L("Durdur") : L("Dinle")) {
                            player.isPlaying ? player.pause() : player.resume()
                        }
                    }
                    icon("goforward.15", L("15 saniye ileri")) { player.seek(to: player.time + 15) }
                }
                .environment(\.layoutDirection, .leftToRight)
                storage(surah)
                icon("xmark", L("Dinlemeyi kapat")) { player.close() }
            }
            HStack(spacing: 10) {
                Text(Self.clock(dragged ?? player.time))
                Slider(value: Binding(get: { dragged ?? min(player.time, max(1, player.duration)) }, set: { dragged = $0 }),
                       in: 0...max(1, player.duration)) { editing in
                    if !editing, let target = dragged { player.seek(to: target); dragged = nil }
                }
                .tint(Sky.ink)
                .disabled(player.duration == 0)
                .accessibilityLabel(L("Dinleme yeri"))
                .accessibilityValue(Self.clock(player.time))
                Text(Self.clock(player.duration))
            }
            .font(.sky(14, .semibold).monospacedDigit())
            .environment(\.layoutDirection, .leftToRight)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder private func storage(_ surah: Int) -> some View {
        if player.downloading == surah {
            ProgressView().tint(Sky.ink).frame(width: 48, height: 48).accessibilityLabel(L("İndiriliyor…"))
        } else if player.downloaded.contains(surah) {
            Menu {
                Button(L("İndirilen sesi sil"), role: .destructive) { player.remove(surah) }
            } label: {
                Image(systemName: "checkmark.circle.fill").frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .accessibilityLabel(L("İndirildi, internetsiz çalar"))
        } else {
            icon("arrow.down.circle", L("İnternetsiz dinlemek için indir")) { Task { await player.download(surah) } }
                .disabled(player.downloading != nil)
        }
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.bold)).frame(width: 44, height: 48).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Ayarlar: indirilen seslerin yeri ve tümünü silme. Ses inmemişse görünmez.
struct RecitationSettingsSection: View {
    @EnvironmentObject private var player: RecitationPlayer

    var body: some View {
        if !player.downloaded.isEmpty {
            Section(L("İndirilen sesler")) {
                Text(ByteCountFormatter.string(fromByteCount: player.downloadedBytes, countStyle: .file))
                Button(L("İndirilen sesleri sil"), role: .destructive) { player.removeAll() }
            }
        }
    }
}
