//
//  ManageModelsView.swift
//  Talkee
//
//  Created by シン・ジャスティン on 2026/05/09.
//

import SwiftUI

struct ManageModelsView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(ModelDownloadCoordinator.self) private var downloads

    var body: some View {
        NavigationStack {
            List {
                ForEach(ModelOption.userVisible) { option in
                    modelRow(key: option.id, title: option.nameKey, description: option.descriptionKey) {
                        await downloads.downloadItems([option.id])
                    }
                }
                modelRow(
                    key: ModelDownloadCoordinator.diarizerKey,
                    title: "Onboarding.SpeakerDetection.Title",
                    description: "Onboarding.SpeakerDetection.Description"
                ) {
                    await downloads.downloadItems([], includeDiarizer: true)
                }
            }
            .navigationTitle("Settings.Models")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .cancel) {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    @ViewBuilder
    private func modelRow(
        key: String,
        title: String.LocalizationValue,
        description: String.LocalizationValue,
        download: @escaping () async -> Void
    ) -> some View {
        let phase = downloads.batchPhase[key]
        let isActive = phase == .pending || phase == .downloading || phase == .compiling

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: title))
                Text(String(localized: description))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if case .failed(let message) = phase {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            Spacer()
            if downloads.isDownloaded(key) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if isActive {
                ProgressView()
            } else {
                Button("Settings.Models.Download") {
                    Task { await download() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(downloads.isBatchInProgress)
            }
        }
    }
}
