import SwiftUI
import SwiftData
import VoicrTranscription

/// Step 6 — which language you dictate in.
///
/// The list is whatever the chosen engine actually accepts: ~100 for a
/// multilingual Whisper model, ~10 for Apple Speech. Above `searchThreshold`
/// languages a search field appears, because scanning 100 chips is not a way to
/// find Ukrainian.
///
/// The step doesn't render at all for an English-only model — `OnboardingModel`
/// skips it, since a picker with one option is a decision nobody has to make.
struct LanguageStep: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject private var engineSettings = EngineSettings.shared
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]

    /// Above this many languages, offer search rather than a wall of chips.
    private static let searchThreshold = 20
    /// How many chips to show before the "and N more" footnote.
    private static let popularLimit = 12

    @State private var query = ""

    private var available: [SupportedLanguage] {
        engineSettings.selectableLanguages()
    }

    private var showsSearch: Bool {
        available.count > Self.searchThreshold
    }

    private var selectedCode: String {
        engineSettings.effectiveLanguage(selected: settings.first?.language ?? "en")
    }

    /// Chips to render: search results when searching, otherwise a shortlist.
    private var visible: [SupportedLanguage] {
        guard showsSearch else { return available }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(available.prefix(Self.popularLimit))
        }
        return LanguageFilterHelper.filter(languages: available, query: trimmed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                titleKey: "onboarding_language_title",
                subtitleKey: engineSettings.engine == .appleSpeech
                    ? "onboarding_language_subtitle_apple"
                    : "onboarding_language_subtitle"
            )

            Color.clear.frame(height: 30)

            if showsSearch {
                searchField
                Color.clear.frame(height: 18)
            }

            OnboardingSectionLabel(
                key: showsSearch && query.isEmpty
                    ? "onboarding_language_popular"
                    : "onboarding_language_supported"
            )

            Color.clear.frame(height: 15)

            ScrollView {
                chipGrid
                    .padding(.trailing, 2)
            }
            .frame(maxHeight: 170)

            Color.clear.frame(height: 12)

            OnboardingFootnote(text: footnote)

            Spacer(minLength: 0)

            OnboardingFooter(
                onBack: { model.goBack() },
                primaryTitleKey: "onboarding_continue",
                onPrimary: { model.advance() }
            )
        }
        .task {
            await engineSettings.refreshLanguageAvailability()
        }
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            TextField(
                String(localized: "onboarding_language_search \(available.count)"),
                text: $query
            )
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
    }

    // MARK: - Chips

    private var chipGrid: some View {
        // Chips are variable width, so a flexible grid rather than fixed columns.
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 92, maximum: 160), spacing: 10, alignment: .leading)],
            alignment: .leading,
            spacing: 10
        ) {
            ForEach(visible) { language in
                chip(language)
            }
        }
    }

    private func chip(_ language: SupportedLanguage) -> some View {
        let isSelected = language.code == selectedCode
        return Button {
            select(language.code)
        } label: {
            Text(verbatim: language.nativeName)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                            lineWidth: isSelected ? 1.5 : 1
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footnote: String {
        if showsSearch {
            if query.isEmpty {
                return String(
                    localized: "onboarding_language_footnote_search \(visible.count) \(available.count)"
                )
            }
            return String(localized: "onboarding_language_footnote_results \(visible.count)")
        }
        return String(localized: "onboarding_language_footnote_engine \(available.count)")
    }

    private func select(_ code: String) {
        let appSettings = AppSettings.resolve(in: modelContext)
        appSettings.updateLanguage(code)
        do {
            try modelContext.save()
        } catch {
            Log.settings.error("LanguageStep.select: failed to save - \(error)")
        }
        let rules = (try? modelContext.fetch(FetchDescriptor<Rule>())) ?? []
        SettingsManager.shared.sync(settings: appSettings, rules: rules)
        Task { await engineSettings.prepareActiveEngine() }
    }
}
