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
                        Button {
                            model.selectAudioTrack(id: track.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.name)
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .truncationMode(.middle)
                                    Text(MediaInfoFormatter.audioTrackSummary(track))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if track.id == model.activeAudioTrackID {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .accessibilityAddTraits(track.id == model.activeAudioTrackID ? .isSelected : [])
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
