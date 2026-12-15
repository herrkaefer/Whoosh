import Foundation
import SwiftEdgeTTS

public enum VoiceCatalog {
  public static func previewText(locale: String) -> String {
    Locale(identifier: locale).localizedString(forIdentifier: locale) ?? locale
  }
  public static let multilingual = "multilingual"
  public static func isMultilingual(_ voice: EdgeTTSVoice) -> Bool {
    voice.shortName.localizedCaseInsensitiveContains("Multilingual")
  }
  public static func languageTitle(_ code: String, displayLocale: Locale = .current) -> String {
    code == multilingual
      ? "Multilingual" : displayLocale.localizedString(forIdentifier: code) ?? code
  }
  public static func locales(_ voices: [EdgeTTSVoice], displayLocale: Locale = .current) -> [String]
  {
    let languages = Array(Set(voices.filter { !isMultilingual($0) }.map(\.locale))).sorted {
      let left = languageTitle($0, displayLocale: displayLocale)
      let right = languageTitle($1, displayLocale: displayLocale)
      let order = left.compare(
        right, options: [.caseInsensitive, .diacriticInsensitive], locale: displayLocale)
      return order == .orderedSame ? $0 < $1 : order == .orderedAscending
    }
    return voices.contains(where: isMultilingual) ? [multilingual] + languages : languages
  }
  public static func voices(_ voices: [EdgeTTSVoice], locale: String) -> [EdgeTTSVoice] {
    voices.filter {
      locale == multilingual
        ? isMultilingual($0)
        : !isMultilingual($0) && $0.locale.caseInsensitiveCompare(locale) == .orderedSame
    }.sorted { $0.shortName < $1.shortName }
  }
  public static func unique(_ groups: [String: [EdgeTTSVoice]]) -> [EdgeTTSVoice] {
    var seen = Set<String>()
    return groups.values.flatMap { $0 }.filter { seen.insert($0.shortName).inserted }.sorted {
      $0.shortName < $1.shortName
    }
  }
  public static func validText(_ text: String) -> Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
