import AppKit
import Defaults
import Fuse
import Foundation

class Search {
  enum Mode: String, CaseIterable, Identifiable, CustomStringConvertible, Defaults.Serializable {
    case exact
    case fuzzy
    case regexp
    case mixed

    var id: Self { self }

    var description: String {
      switch self {
      case .exact:
        return NSLocalizedString("Exact", tableName: "GeneralSettings", comment: "")
      case .fuzzy:
        return NSLocalizedString("Fuzzy", tableName: "GeneralSettings", comment: "")
      case .regexp:
        return NSLocalizedString("Regex", tableName: "GeneralSettings", comment: "")
      case .mixed:
        return NSLocalizedString("Mixed", tableName: "GeneralSettings", comment: "")
      }
    }
  }

  struct SearchResult: Equatable {
    var score: Double?
    var object: Searchable
    var ranges: [Range<String.Index>] = []
  }

  private struct SearchField {
    let value: String
    let highlightsTitle: Bool
  }

  private struct ParsedQuery {
    var text = ""
    var filters: [Filter] = []
  }

  private enum Filter {
    case app(String)
    case type(Set<String>)
    case exactDate(Date)
    case beforeDate(Date)
    case afterDate(Date)
    case pinned
  }

  typealias Searchable = HistoryItemDecorator

  private let fuse = Fuse(threshold: 0.7) // threshold found by trial-and-error
  private let fuzzySearchLimit = 5_000
  private let calendar = Calendar.current

  func search(string: String, within: [Searchable]) -> [SearchResult] {
    guard !string.isEmpty else {
      return within.map { SearchResult(object: $0) }
    }

    let parsedQuery = parse(string)
    let filteredItems = within.filter { item in
      parsedQuery.filters.allSatisfy { filter in
        matches(filter, item: item)
      }
    }

    guard !parsedQuery.text.isEmpty else {
      return filteredItems.map { SearchResult(object: $0) }
    }

    switch Defaults[.searchMode] {
    case .mixed:
      return mixedSearch(string: parsedQuery.text, within: filteredItems)
    case .regexp:
      return simpleSearch(string: parsedQuery.text, within: filteredItems, options: .regularExpression)
    case .fuzzy:
      return fuzzySearch(string: parsedQuery.text, within: filteredItems)
    default:
      return simpleSearch(string: parsedQuery.text, within: filteredItems, options: .caseInsensitive)
    }
  }

  private func fuzzySearch(string: String, within: [Searchable]) -> [SearchResult] {
    let pattern = fuse.createPattern(from: string)
    let searchResults: [SearchResult] = within.compactMap { item in
      fuzzySearch(for: pattern, in: searchFields(for: item), of: item)
    }
    let sortedResults = searchResults.sorted(by: { ($0.score ?? 0) < ($1.score ?? 0) })
    return sortedResults
  }

  private func fuzzySearch(
    for pattern: Fuse.Pattern?,
    in fields: [SearchField],
    of item: Searchable
  ) -> SearchResult? {
    var bestResult: SearchResult?

    for field in fields {
      var searchString = field.value
      if searchString.count > fuzzySearchLimit {
        // shortcut to avoid slow search
        let stopIndex = searchString.index(searchString.startIndex, offsetBy: fuzzySearchLimit)
        searchString = "\(searchString[...stopIndex])"
      }

      guard let fuzzyResult = fuse.search(pattern, in: searchString) else {
        continue
      }

      let ranges: [Range<String.Index>] = field.highlightsTitle ? fuzzyResult.ranges.map {
        let startIndex = searchString.startIndex
        let lowerBound = searchString.index(startIndex, offsetBy: $0.lowerBound)
        let upperBound = searchString.index(startIndex, offsetBy: $0.upperBound + 1)

        return lowerBound..<upperBound
      } : []

      let candidate = SearchResult(
        score: fuzzyResult.score,
        object: item,
        ranges: ranges
      )

      if shouldReplace(bestResult, with: candidate) {
        bestResult = candidate
      }
    }

    return bestResult
  }

  private func simpleSearch(
    string: String,
    within: [Searchable],
    options: NSString.CompareOptions
  ) -> [SearchResult] {
    return within.compactMap { simpleSearch(for: string, in: searchFields(for: $0), of: $0, options: options) }
  }

  private func simpleSearch(
    for string: String,
    in fields: [SearchField],
    of item: Searchable,
    options: NSString.CompareOptions
  ) -> SearchResult? {
    for field in fields {
      if let range = field.value.range(of: string, options: options, range: nil, locale: nil) {
        let ranges: [Range<String.Index>] = field.highlightsTitle ? [range] : []
        return SearchResult(object: item, ranges: ranges)
      }
    }

    return nil
  }

  private func mixedSearch(string: String, within: [Searchable]) -> [SearchResult] {
    var results = simpleSearch(string: string, within: within, options: .caseInsensitive)
    guard results.isEmpty else {
      return results
    }

    results = simpleSearch(string: string, within: within, options: .regularExpression)
    guard results.isEmpty else {
      return results
    }

    results = fuzzySearch(string: string, within: within)
    guard results.isEmpty else {
      return results
    }

    return []
  }

  private func searchFields(for item: Searchable) -> [SearchField] {
    var fields = [
      SearchField(value: item.title, highlightsTitle: true)
    ]

    for value in item.searchableStrings where !value.isEmpty && value != item.title {
      fields.append(SearchField(value: value, highlightsTitle: false))
    }

    return fields
  }

  private func shouldReplace(_ current: SearchResult?, with candidate: SearchResult) -> Bool {
    guard let current else {
      return true
    }

    let currentScore = current.score ?? .greatestFiniteMagnitude
    let candidateScore = candidate.score ?? .greatestFiniteMagnitude
    if candidateScore != currentScore {
      return candidateScore < currentScore
    }

    if !candidate.ranges.isEmpty && current.ranges.isEmpty {
      return true
    }

    return false
  }

  private func parse(_ query: String) -> ParsedQuery {
    var parsedQuery = ParsedQuery()
    let tokens = query.split(whereSeparator: \.isWhitespace).map(String.init)

    for token in tokens {
      if let filter = parseFilter(token) {
        parsedQuery.filters.append(filter)
      } else {
        if parsedQuery.text.isEmpty {
          parsedQuery.text = token
        } else {
          parsedQuery.text += " \(token)"
        }
      }
    }

    return parsedQuery
  }

  private func parseFilter(_ token: String) -> Filter? {
    let lowercased = token.lowercased()
    switch lowercased {
    case "#pinned", "is:pinned":
      return .pinned
    case "#image", "#img":
      return .type(["image"])
    case "#text":
      return .type(["text"])
    case "#file":
      return .type(["file"])
    case "#today":
      return parseDateFilter(value: isoDateString(for: Date.now), key: "date")
    default:
      break
    }

    guard let separatorIndex = lowercased.firstIndex(of: ":") else {
      return nil
    }

    let key = String(lowercased[..<separatorIndex])
    let value = String(lowercased[lowercased.index(after: separatorIndex)...])
    guard !value.isEmpty else {
      return nil
    }

    switch key {
    case "app", "source":
      return .app(value)
    case "type", "kind":
      return .type(Set(value.split(separator: ",").map { normalizeType(String($0)) }))
    case "date", "before", "after":
      return parseDateFilter(value: value, key: key)
    default:
      return nil
    }
  }

  private func parseDateFilter(value: String, key: String) -> Filter? {
    guard let date = date(from: value) else {
      return nil
    }

    switch key {
    case "date":
      return .exactDate(date)
    case "before":
      return .beforeDate(date)
    case "after":
      return .afterDate(date)
    default:
      return nil
    }
  }

  private func normalizeType(_ value: String) -> String {
    switch value {
    case "img", "photo", "screenshot":
      return "image"
    case "txt":
      return "text"
    case "files":
      return "file"
    case "richtext":
      return "rtf"
    default:
      return value
    }
  }

  private func matches(_ filter: Filter, item: Searchable) -> Bool {
    switch filter {
    case let .app(value):
      return item.searchApplicationStrings.contains(where: { $0.localizedCaseInsensitiveContains(value) })
    case let .type(values):
      return values.allSatisfy { item.searchTypeIdentifiers.contains($0) }
    case let .exactDate(date):
      return calendar.isDate(item.searchDate, inSameDayAs: date)
    case let .beforeDate(date):
      return calendar.startOfDay(for: item.searchDate) < calendar.startOfDay(for: date)
    case let .afterDate(date):
      return calendar.startOfDay(for: item.searchDate) > calendar.startOfDay(for: date)
    case .pinned:
      return item.isPinned
    }
  }

  private func date(from value: String) -> Date? {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: value)
  }

  private func isoDateString(for date: Date) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }
}
