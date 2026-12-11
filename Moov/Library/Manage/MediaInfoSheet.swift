import AetherEngine
import SwiftUI

/// 片库里查看的片源信息：文件、视频参数、全部音轨和字幕。打开时探测一次文件，不经过播放内核。
struct MediaInfoSheet: View {
    let video: LibraryVideo

    private enum Details {
        case loading
        case failed
        case loaded(SourceProbe, sidecars: [SubtitleMatcher.Match])
    }

    @State private var details = Details.loading
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("File") {
                    Text(verbatim: video.file.url.lastPathComponent)
                        .lineLimit(3)
                        .truncationMode(.middle)
                        .wholePointHeight()
                    if video.size > 0 {
                        LabeledContent("Size", value: video.size.formatted(.byteCount(style: .file)))
                    }
                    if case .loaded(let probe, _) = details, probe.durationSeconds.isFinite, probe.durationSeconds > 0 {
                        LabeledContent("Duration", value: TimeFormat.clock(probe.durationSeconds))
                    }
                }
                switch details {
                case .loading:
                    Section {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                case .failed:
                    Section {
                        Text("Couldn't read this video's details.")
                            .foregroundStyle(.secondary)
                    }
                case .loaded(let probe, let sidecars):
                    loadedSections(probe, sidecars: sidecars)
                }
            }
            .navigationTitle("Media Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task { await load() }
    }

    @ViewBuilder
    private func loadedSections(_ probe: SourceProbe, sidecars: [SubtitleMatcher.Match]) -> some View {
        let videoRows = MediaInfoFormatter.videoRows(
            containerFormat: probe.containerFormat,
            fileExtension: video.file.url.pathExtension,
            codecName: probe.videoCodecName,
            width: Int(probe.videoWidth),
            height: Int(probe.videoHeight),
            videoFormat: probe.videoFormat,
            frameRate: probe.videoFrameRate,
            // 探测不解码，拿不到视频码率。
            bitrate: 0
        )
        if !videoRows.isEmpty {
            Section("Video") {
                ForEach(videoRows) { row in
                    LabeledContent(row.label, value: row.value)
                }
            }
        }
        if !probe.audioTracks.isEmpty {
            Section("Audio") {
                ForEach(probe.audioTracks) { track in
                    trackRow(track.name, detail: MediaInfoFormatter.audioTrackSummary(track))
                }
            }
        }
        if !probe.subtitleTracks.isEmpty || !sidecars.isEmpty {
            Section("Subtitles") {
                ForEach(probe.subtitleTracks) { track in
                    trackRow(
                        track.name,
                        detail: TrackLabel.subtitleDetail(
                            isExternal: false, language: track.language, codec: track.codec))
                }
                ForEach(sidecars, id: \.url) { sidecar in
                    trackRow(
                        sidecar.url.lastPathComponent,
                        detail: TrackLabel.subtitleDetail(
                            isExternal: true, language: SubtitleMatcher.language(forTag: sidecar.tag),
                            codec: sidecar.url.pathExtension))
                }
            }
        }
    }

    private func trackRow(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .lineLimit(2)
                .truncationMode(.middle)
            Text(verbatim: detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .wholePointHeight()
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        let url = video.file.url
        let cancellation = ProbeCancellation()
        do {
            // probe 同步阻塞，取消只能通过它自己的 token 传进去。
            details = try await withTaskCancellationHandler {
                try await OffMain.run {
                    let probe = try AetherEngine.probe(url: url, cancellation: cancellation)
                    // 和播放器同一套匹配和去重，列出的就是打开时会加载的外挂字幕。
                    return Details.loaded(probe, sidecars: (try? SubtitleMatcher.matches(for: url)) ?? [])
                }
            } onCancel: {
                cancellation.cancel()
            }
        } catch {
            if !Task.isCancelled { details = .failed }
        }
    }
}
