import AetherEngine
import SwiftUI

struct AudioTrackPanel: View {
    private enum Destination: Hashable { case mediaInfo }

    let model: PlayerModel

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.audioTracks) { track in
                        TrackRow(
                            title: TrackLabel.audioTitle(track, in: model.audioTracks),
                            detail: MediaInfoFormatter.audioTrackSummary(track),
                            selected: track.id == model.activeAudioTrackID
                        ) {
                            model.selectAudioTrack(id: track.id)
                        }
                    }
                }
                if !model.mediaInfo.isEmpty {
                    Section {
                        NavigationLink("Media Info", value: Destination.mediaInfo)
                    }
                }
            }
            .navigationTitle("Audio")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Destination.self) { _ in
                MediaInfoList(model: model)
            }
            .overlay {
                if model.audioTracks.isEmpty {
                    if model.phase == .idle || model.phase == .loading {
                        ProgressView()
                    } else {
                        ContentUnavailableView("No Audio Tracks", systemImage: "waveform")
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { model.presentedPanel = nil }
                }
            }
        }
    }
}
