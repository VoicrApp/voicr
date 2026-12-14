import SwiftUI

struct UpdateModal: View {
    @ObservedObject private var updateService = UpdateService.shared
    @State private var checkResult: UpdateService.FreshCheckResult?
    @State private var isLoading = true
    @State private var dontShowAgain = false

    var body: some View {
        VStack(spacing: 20) {
            if isLoading {
                loadingView
            } else if let result = checkResult {
                switch result {
                case .updateAvailable(let info):
                    updateView(info)
                case .upToDate:
                    upToDateView
                case .error:
                    errorView
                }
            }
        }
        .padding(32)
        .frame(width: 400)
        .task {
            let result = await updateService.freshCheck()
            checkResult = result
            isLoading = false
        }
    }

    // MARK: - Loading

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("checking_for_updates")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .frame(height: 200)
    }

    // MARK: - Update Available

    private func updateView(_ update: VersionInfo) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.down.app")
                .font(.system(size: 40))
                .foregroundStyle(.blue)

            Text("update_available")
                .font(.title2)
                .fontWeight(.semibold)

            Text("update_version \(update.versionName)")
                .font(.body)
                .foregroundStyle(.secondary)

            // Changelog
            VStack(alignment: .leading, spacing: 8) {
                Text("whats_new")
                    .font(.headline)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(update.changelog, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•")
                                .foregroundStyle(.secondary)
                            Text(item)
                                .font(.body)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
            )

            Toggle(isOn: $dontShowAgain) {
                Text("dont_show_for_this_version")
                    .font(.caption)
            }
            .toggleStyle(.checkbox)

            HStack(spacing: 12) {
                Button(String(localized: "later")) {
                    if dontShowAgain {
                        updateService.dismissUpdate()
                    }
                    updateService.shouldShowModal = false
                }
                .buttonStyle(.plain)
                .frame(width: 100)

                Button(String(localized: "download_update")) {
                    updateService.openDownloadPage()
                    updateService.shouldShowModal = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - Up to Date

    private var upToDateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 40))
                .foregroundStyle(.green)

            Text("app_up_to_date")
                .font(.title2)
                .fontWeight(.semibold)

            Text("app_up_to_date_description")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(String(localized: "done")) {
                updateService.shouldShowModal = false
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(height: 200)
    }

    // MARK: - Error

    private var errorView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundStyle(.orange)

            Text("update_check_failed")
                .font(.title2)
                .fontWeight(.semibold)

            Text("update_check_failed_description")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(String(localized: "done")) {
                updateService.shouldShowModal = false
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(height: 200)
    }
}
