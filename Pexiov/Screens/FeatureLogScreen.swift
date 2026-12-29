import SwiftUI
import UIKit
import PexiovCore

/// 功能日志录制页：本地记录操作轨迹，崩溃重启自动恢复，可把日志文件分享给开发者。
@MainActor
struct FeatureLogScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var recorder = FeatureLogRecorder.shared
    @State private var scrollOffset: CGFloat = 0
    @State private var confirmClear = false
    @State private var combinedURL: URL?

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    statusCard
                    entriesCard
                    filesCard
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.logFeatureLogRecording,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)

            if confirmClear {
                OverlayDialog(title: L10n.logClearAllLogs2, summary: L10n.logDeletedLogsCannotBeRecovered) {
                    HStack(spacing: 12) {
                        FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                            confirmClear = false
                        }
                        FlatTextButton(text: L10n.commonClear, primary: true, fullWidth: true) {
                            confirmClear = false
                            recorder.clearAll()
                            combinedURL = nil
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: confirmClear)
        .onAppear { recorder.refreshFiles() }
    }

    private var statusCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(recorder.recording ? colors.error : colors.onSurfaceVariant.opacity(0.4))
                        .frame(width: 9, height: 9)
                    Text(recorder.recording ? L10n.logRecordingFeatureLog : L10n.logNotRecording)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                }
                Text(L10n.logLogsStayOnThisDevice)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    FlatTextButton(
                        text: recorder.recording ? L10n.logStopRecording : L10n.logStartRecording,
                        primary: true,
                        fullWidth: true
                    ) {
                        Haptics.shared.impact(.light)
                        recorder.toggle()
                    }
                    if recorder.recording, let url = recorder.currentURL {
                        ShareLink(item: url) {
                            Text(L10n.logShareCurrent)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(colors.primary)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(Capsule().fill(colors.primary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var entriesCard: some View {
        SettingsGroup(title: L10n.logRecentActivity) {
            if recorder.entries.isEmpty {
                BasicRow(title: L10n.logNoLogEntriesYet, summary: L10n.logAfterStartingPageVisitsSearches)
                    .preferenceClip(.single)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(recorder.entries.suffix(80).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
            }
        }
    }

    private var filesCard: some View {
        SettingsGroup(title: L10n.logLogFiles) {
            if recorder.files.isEmpty {
                BasicRow(title: L10n.logNoLogFilesYet)
                    .preferenceClip(.single)
            } else {
                ForEach(Array(recorder.files.enumerated()), id: \.element.id) { index, file in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            Text("\(AppFormat.dateTime(file.modified)) · \(formatBytes(file.size))")
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        Spacer(minLength: 0)
                        ShareLink(item: file.url) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(colors.primary)
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .preferenceClip(position(index: index, count: recorder.files.count + 1))
                }
                Button {
                    Task { @MainActor in
                        combinedURL = await recorder.combinedLogURL()
                    }
                } label: {
                    HStack {
                        Image(systemName: "archivebox")
                        Text(L10n.logGenerateAndShareAllLogs)
                        Spacer()
                        if combinedURL != nil {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(colors.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .preferenceClip(.last)
                if let combinedURL {
                    ShareLink(item: combinedURL) {
                        Text(L10n.logShareAllLogFiles)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(colors.primary)
                    }
                }
            }
            Button {
                confirmClear = true
            } label: {
                Text(L10n.logClearAllLogs)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(colors.error)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .disabled(recorder.files.isEmpty && !recorder.recording)
        }
    }

    private func position(index: Int, count: Int) -> RowPosition {
        if count <= 1 { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }

    private func formatBytes(_ bytes: Int64) -> String {
        if bytes >= 1024 * 1024 { return String(format: "%.1f MB", Double(bytes) / 1024 / 1024) }
        if bytes >= 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return "\(bytes) B"
    }
}
