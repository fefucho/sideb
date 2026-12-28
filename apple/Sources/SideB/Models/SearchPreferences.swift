import Foundation
import Observation
import SideBCore

@MainActor @Observable
final class SearchPreferences {
    static let shared = SearchPreferences(defaults: HomeAppearance.preferences)
    static let showVideosKey = "sideb.search.showVideos.v1"
    private let defaults: UserDefaults
    static let categoryViewKey = "sideb.search.categoryView.v1"
    var showVideos: Bool {
        didSet { defaults.set(showVideos, forKey: Self.showVideosKey) }
    }
    /// Results grouped by category (PLAN-036). Off shows the provider's own mixed list.
    var categoryView: Bool {
        didSet { defaults.set(categoryView, forKey: Self.categoryViewKey) }
    }
    init(defaults: UserDefaults) {
        self.defaults = defaults
        showVideos = defaults.object(forKey: Self.showVideosKey) as? Bool ?? true
        categoryView = defaults.object(forKey: Self.categoryViewKey) as? Bool ?? true
    }

    static func includes(_ entry: SearchSuggestionEntryRecord, showVideos: Bool) -> Bool {
        showVideos || (entry.card?.kind != "video" && entry.song?.isVideo != true)
    }

    /// Filter occurrences before rendering, preserving the exact payload and remapping roles.
    /// Rows without a readable title are dropped too: they cannot be chosen (FIX-392).
    static func section(_ section: SearchSectionRecord, showVideos: Bool) -> SearchSectionRecord? {
        guard !showVideos || section.items.contains(where: { !SearchRelevance.hasVisibleTitle($0.title) }) else { return section }
        let payloads = ProviderSearchProjection.songsByItemIndex(in: section)
        let kept = section.items.indices.filter { index in
            let card = section.items[index]
            guard SearchRelevance.hasVisibleTitle(payloads[index]?.title ?? card.title) else { return false }
            return showVideos || (card.kind != "video" && payloads[index]?.isVideo != true)
        }
        guard kept.count != section.items.count else { return section }
        guard !kept.isEmpty else { return nil }
        var result = section
        result.items = kept.map { section.items[$0] }
        result.songs = kept.compactMap { payloads[$0] }
        let indices = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($0.element, UInt32($0.offset)) })
        result.primaryItemIndex = section.primaryItemIndex.flatMap { indices[Int($0)] }
        result.relatedItemIndices = section.relatedItemIndices.compactMap { indices[Int($0)] }
        // Provider actions can target media removed here.
        if !showVideos || result.primaryItemIndex == nil { result.actions = [] }
        return result
    }
}
