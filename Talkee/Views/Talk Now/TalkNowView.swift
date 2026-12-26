//
//  TalkNowView.swift
//  Talkee
//
//  Created by シン・ジャスティン on 2026/05/09.
//

import SwiftData
import SwiftUI
import UIKit

// swiftlint:disable:next type_body_length
struct TalkNowView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(ModelDownloadCoordinator.self) private var downloads
    @Query(sort: \Transcription.createdAt, order: .reverse) private var transcriptions: [Transcription]
    @State private var service = ASRService()
    @State private var showRecordingContent = false
    @State private var speakerDetectionFailed = false
    @State private var showManageModels = false
    @State private var showAttributions = false
    @State private var navigateToTranscription: Transcription?
    @Namespace private var glassNamespace
    @AppStorage("selectedLanguageCode") private var selectedLanguageCode: String = ""

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                if !service.isRecording {
                    idleTranscriptionsContent
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if speakerDetectionFailed {
                                recordingWarning("TalkNow.SpeakerDetection.Failed")
                            }
                            if service.isTranscriptionFailing {
                                recordingWarning("TalkNow.TranscriptionFailed.Retrying")
                            }
                            if service.isSaveFailing {
                                recordingWarning("TalkNow.SaveFailed.Retrying")
                            }
                            if !service.volatileText.isEmpty {
                                volatileBubble(service.volatileText)
                                    .id("volatile")
                            }
                        }
                        .padding(.horizontal)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: service.volatileText) { _, _ in
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("volatile", anchor: .bottom)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if !service.isRecording {
                        languageSelector
                            .transition(.opacity)
                    }
                    recordingSection
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
                .animation(.smooth.speed(2.0), value: service.isRecording)
            }
            .onChange(of: service.isRecording) { _, isRecording in
                if isRecording {
                    Task {
                        try? await Task.sleep(for: .seconds(0.35))
                        guard service.isRecording else { return }
                        withAnimation(.smooth.speed(2.0)) {
                            showRecordingContent = true
                        }
                    }
                } else {
                    withAnimation(.smooth.speed(2.0)) {
                        showRecordingContent = false
                    }
                }
            }
            .navigationTitle("Tab.TalkNow")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !service.isRecording {
                    Menu {
                        Button {
                            showManageModels = true
                        } label: {
                            Label("Manage Models...", systemImage: "cpu")
                        }
                        Divider()
                        Button {
                            openURL(URL(string: "https://github.com/katagaki/Talkee")!)
                        } label: {
                            Label("More.SourceCode", systemImage: "chevron.left.forwardslash.chevron.right")
                        }
                        Button("More.Attributions") {
                            showAttributions = true
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    }
                }
            }
            .navigationDestination(isPresented: $showAttributions) {
                MoreAttributionsView()
            }
            .navigationDestination(item: $navigateToTranscription) {
                TranscriptionDetailView(transcription: $0)
            }
            .sheet(isPresented: $showManageModels) {
                ManageModelsView()
                    .environment(downloads)
            }
            .alert(
                service.lastErrorTitle,
                isPresented: Binding(
                    get: { service.lastErrorMessage != nil },
                    set: { if !$0 { service.lastErrorMessage = nil } }
                ),
                actions: {
                    if service.lastErrorNeedsSettings,
                       let url = URL(string: UIApplication.openSettingsURLString) {
                        Button("TalkNow.Error.OpenSettings") {
                            openURL(url)
                        }
                    }
                    Button("OK", role: .cancel) { }
                },
                message: {
                    Text(service.lastErrorMessage ?? "")
                }
            )
        }
    }

    private let languages = LanguageOption.all

    private var currentLanguageName: String {
        languages.first(where: { $0.code == selectedLanguageCode })?.name ?? "Auto"
    }

    @ViewBuilder
    private var languageSelector: some View {
        Menu {
            ForEach(languages, id: \.code) { lang in
                Button {
                    selectedLanguageCode = lang.code
                } label: {
                    if selectedLanguageCode == lang.code {
                        Label(lang.name, systemImage: "checkmark")
                    } else {
                        Text(lang.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                Text(currentLanguageName)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var idleTranscriptionsContent: some View {
        if transcriptions.isEmpty {
            ContentUnavailableView(
                String(localized: "Transcriptions.Empty"),
                systemImage: "list.bullet.rectangle"
            )
        } else {
            List {
                ForEach(transcriptions) { transcription in
                    NavigationLink {
                        TranscriptionDetailView(transcription: transcription)
                    } label: {
                        transcriptionRow(for: transcription)
                    }
                }
                .onDelete(perform: deleteTranscriptions)
            }
            .listStyle(.insetGrouped)
        }
    }

    private var recordingSection: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if service.isRecording {
                    Group {
                        if showRecordingContent {
                            WaveformView(samples: service.waveformLevels)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .padding(.horizontal, 12)
                    .glassEffect(.regular.tint(.black), in: Capsule())
                    .glassEffectID("panel", in: glassNamespace)
                    .glassEffectTransition(.matchedGeometry)
                }
                micStopButton(in: glassNamespace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .animation(.smooth.speed(2.0), value: service.isRecording)
    }

    private func recordingWarning(_ message: LocalizedStringKey) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    private func volatileBubble(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func micStopButton(in namespace: Namespace.ID) -> some View {
        let buttonGlass: Glass = showRecordingContent
            ? Glass.regular.tint(.red).interactive()
            : Glass.regular.tint(.accentColor).interactive()

        return Button {
            Task { await togglePressed() }
        } label: {
            Group {
                if isLoading {
                    ProgressView()
                        .labelsHidden()
                        .tint(.white)
                        .transition(.opacity)
                } else {
                    Image(systemName: micButtonSymbol)
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .transition(.opacity)
                }
            }
            .frame(width: 84, height: 84)
            .animation(.smooth.speed(2.0), value: isLoading)
            .accessibilityLabel(micButtonLabel)
        }
        .buttonStyle(.plain)
        .glassEffect(buttonGlass, in: Circle())
        .glassEffectID("button", in: namespace)
        .contentShape(Circle())
        .disabled(isLoading)
    }

    private var micButtonSymbol: String {
        if showRecordingContent { return "stop.fill" }
        return downloadHasFailed ? "arrow.clockwise" : "mic.fill"
    }

    private var micButtonLabel: LocalizedStringKey {
        if isLoading { return "TalkNow.Loading" }
        if service.isRecording { return "TalkNow.Stop" }
        return downloadHasFailed ? "Download.Retry" : "TalkNow.Start"
    }

    private var isLoading: Bool {
        !(downloadIsReady || downloadHasFailed) || service.state == .starting || service.state == .stopping
    }

    private var downloadIsReady: Bool {
        if case .ready = downloads.phase { return true }
        return false
    }

    private var downloadHasFailed: Bool {
        if case .failed = downloads.phase { return !downloads.isBatchInProgress }
        return false
    }

    private func togglePressed() async {
        if service.isRecording {
            if let transcription = await service.stop() {
                navigateToTranscription = transcription
            }
        } else if downloadHasFailed {
            await downloads.retry()
        } else if let shared = downloads.sharedModels {
            let diarizer = await downloads.ensureDiarizer()
            speakerDetectionFailed = diarizer == nil && downloads.isDiarizerDownloaded
            let langCode = selectedLanguageCode.isEmpty ? nil : selectedLanguageCode
            await service.start(
                in: modelContext,
                sharedModels: shared,
                diarizerModels: diarizer,
                languageCode: langCode
            )
        }
    }

    private func transcriptionRow(for transcription: Transcription) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(transcription.displayTitle)
                .font(.headline)
            HStack(spacing: 8) {
                Text(transcription.createdAt, style: .relative)
                Text("•")
                Text("Transcriptions.BlockCount \(transcription.blocks.count)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func deleteTranscriptions(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(transcriptions[index])
        }
        try? modelContext.save()
    }
}
