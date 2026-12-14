import Foundation

/// Pure filter/group logic extracted from HistoryView and NotesView for testability
enum FilterHelpers {

    /// Filter items by search text using case-insensitive contains
    static func filter<T>(_ items: [T], searchText: String, contentKeyPath: KeyPath<T, String>) -> [T] {
        if searchText.isEmpty {
            return items
        }
        return items.filter {
            $0[keyPath: contentKeyPath].localizedCaseInsensitiveContains(searchText)
        }
    }

    /// Group items by DateGroup based on a date key path
    static func group<T>(_ items: [T], dateKeyPath: KeyPath<T, Date>) -> [DateGroup: [T]] {
        Dictionary(grouping: items) { item in
            DateGroup.from(date: item[keyPath: dateKeyPath])
        }
    }
}
