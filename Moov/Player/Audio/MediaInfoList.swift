import SwiftUI

/// 只读的片源信息，放在音轨 sheet 的下一级，不出现在播放页上。
struct MediaInfoList: View {
    let model: PlayerModel

    private var audioRows: [MediaInfoRow] {
        guard let track = model.audioTracks.first(where: { $0.id == model.activeAudioTrackID }) else { return [] }
        return MediaInfoFormatter.audioRows(
            codecName: track.codec, channels: track.channels, sampleRate: track.sampleRate, bitrate: track.bitrate
        )
    }

    var body: some View {
        List {
            section("Video", rows: model.mediaInfo)
            section("Current Audio Track", rows: audioRows)
        }
        .navigationTitle("Media Info")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, rows: [MediaInfoRow]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { row in
                    LabeledContent(row.label, value: row.value)
                }
            }
        }
    }
}
