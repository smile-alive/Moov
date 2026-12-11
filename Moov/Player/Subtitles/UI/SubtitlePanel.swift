import SwiftUI
import UniformTypeIdentifiers

struct SubtitlePanel: View {
    let model: PlayerModel

    @State private var isImporting = false

    private static let importTypes = SubtitleMatcher.extensions.sorted().compactMap { UTType(filenameExtension: $0) }

    init(model: PlayerModel) {
        self.model = model
    }

    private var subtitles: SubtitleModel { model.subtitles }

    private var ignoresUserStyle: Bool { subtitles.activeTrack?.ignoresUserStyle ?? false }

    var body: some View {
        NavigationStack {
            Form {
                trackSection
                offsetSection
                styleSection
            }
            .navigationTitle("Subtitles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.presentedPanel = nil }
                }
            }
            .sensoryFeedback(.success, trigger: subtitles.importSuccesses)
            .sensoryFeedback(.error, trigger: subtitles.importFailures)
            // model 在复制期间自己打开 security scope。
            .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.importTypes) { result in
                switch result {
                case .success(let url): Task { await subtitles.importSubtitle(from: url) }
                case .failure(let error): subtitles.importPickerFailed(error)
                }
            }
        }
    }

    private var trackSection: some View {
        Section {
            row(String(localized: "Off"), detail: nil, selected: subtitles.activeTrackID == nil) {
                subtitles.select(trackID: nil)
            }
            ForEach(subtitles.tracks) { track in
                row(track.title, detail: track.detail, selected: track.id == subtitles.activeTrackID) {
                    subtitles.select(trackID: track.id)
                }
            }
            Button("Choose Subtitle File…") { isImporting = true }
        } header: {
            Text("Subtitle Tracks")
        } footer: {
            if let error = subtitles.importError {
                Text(error).foregroundStyle(.red)
            }
        }
        // 加载完成前选择存不下来，不让用户做一个不生效的操作。
        .disabled(!subtitles.isSessionLoaded)
    }

    private var offsetSection: some View {
        Section {
            Stepper(
                value: Binding(
                    get: { subtitles.offset },
                    set: { subtitles.setOffset($0) }
                ),
                in: -SubtitleOffset.limit...SubtitleOffset.limit,
                step: SubtitleOffset.step
            ) {
                LabeledContent("Time Offset") {
                    let value = subtitles.offset.formatted(
                        .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
                    Text("\(value) s")
                }
                .monospacedDigit()
            }
            Button("Reset Offset") { subtitles.setOffset(0) }
                .disabled(subtitles.offset == 0)
        } footer: {
            let amount = abs(subtitles.offset).formatted(.number.precision(.fractionLength(1)))
            if subtitles.offset > 0 {
                Text("Subtitles appear \(amount) s later.")
            } else if subtitles.offset < 0 {
                Text("Subtitles appear \(amount) s earlier.")
            } else {
                Text("A positive value makes subtitles appear later.")
            }
        }
        .disabled(!subtitles.isSessionLoaded)
    }

    private var styleSection: some View {
        Section {
            SubtitleStyleControls()
        } header: {
            Text("Style")
        } footer: {
            if ignoresUserStyle {
                Text(
                    "ASS subtitles use the default style and image subtitles use their own. These settings don't apply."
                )
            }
        }
        .disabled(ignoresUserStyle)
    }

    private func row(_ title: String, detail: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    // 外挂字幕的标题是文件名，可能很长。
                    Text(title)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
