import SwiftUI

struct LanguagePickerSheet: View {
    let currentCode: String
    let recentLanguageCodes: [String]
    /// The languages the active engine + model actually accept — Apple Speech
    /// offers about ten, a multilingual Whisper model about a hundred. Offering
    /// anything else would let the user pick a language that silently doesn't
    /// apply.
    let availableLanguages: [SupportedLanguage]
    /// Apple Speech exposes a genuinely short, system-dependent subset and
    /// benefits from an explanation. Multilingual Whisper supports nearly the
    /// entire catalog, so a restriction warning there is misleading.
    let showsEngineRestrictionNote: Bool
    let onSelect: (String) -> Void
    let onDismiss: () -> Void

    @State private var searchText = ""

    private var isSearching: Bool {
        !searchText.isEmpty
    }

    private var filteredLanguages: [SupportedLanguage] {
        LanguageFilterHelper.filter(languages: availableLanguages, query: searchText)
    }

    private var recentLanguages: [SupportedLanguage] {
        recentLanguageCodes
            .filter { $0 != currentCode }
            .compactMap { code in availableLanguages.first { $0.code == code } }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(String(localized: "language"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            // Search
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13))
                TextField("Search...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.08))
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            Divider()

            // Language list
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Recent languages section (hidden during search)
                    if !isSearching && !recentLanguages.isEmpty {
                        sectionHeader(String(localized: "recent_languages"))

                        ForEach(recentLanguages) { lang in
                            languageRow(lang)
                                .id("recent-\(lang.code)")

                            if lang.id != recentLanguages.last?.id {
                                Divider()
                                    .padding(.leading, 20)
                            }
                        }

                        sectionHeader(String(localized: "all_languages"))
                    }

                    // All languages
                    ForEach(filteredLanguages) { lang in
                        languageRow(lang)

                        if lang.id != filteredLanguages.last?.id {
                            Divider()
                                .padding(.leading, 20)
                        }
                    }
                }
            }

            if showsEngineRestrictionNote {
                Divider()
                engineNote
            }
        }
        .frame(width: 320, height: 420)
    }

    /// Why the list is shorter than usual.
    private var engineNote: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text("language_limited_by_engine")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: - Components

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func languageRow(_ lang: SupportedLanguage) -> some View {
        Button {
            onSelect(lang.code)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.nativeName)
                        .font(.system(size: 14, weight: lang.code == currentCode ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(lang.name)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if lang.code == currentCode {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
