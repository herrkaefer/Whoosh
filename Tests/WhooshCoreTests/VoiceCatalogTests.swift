import SwiftEdgeTTS
import XCTest

@testable import WhooshCore

final class VoiceCatalogTests: XCTestCase {
  func testPreviewUsesSelectedLanguagesNativeName() {
    XCTAssertTrue(VoiceCatalog.previewText(locale: "zh-CN").contains("中文"))
    XCTAssertTrue(VoiceCatalog.previewText(locale: "en-US").contains("English"))
    XCTAssertTrue(VoiceCatalog.previewText(locale: "ja-JP").contains("日本語"))
  }
  func voice(_ name: String, _ locale: String) -> EdgeTTSVoice {
    EdgeTTSVoice(
      shortName: name, gender: "Female", contentCategories: "", voicePersonalities: "",
      locale: locale)
  }
  func testCatalogDeduplicatesLanguageAndLocaleGroups() {
    let v = voice("zh-CN-XiaoxiaoNeural", "zh-CN")
    XCTAssertEqual(VoiceCatalog.unique(["zh": [v], "zh-cn": [v]]).count, 1)
  }
  func testLocaleFilteringIsExactAndCaseInsensitive() {
    let voices = [voice("a", "zh-CN"), voice("b", "zh-HK"), voice("c", "en-US")]
    XCTAssertEqual(VoiceCatalog.voices(voices, locale: "ZH-cn").map(\.shortName), ["a"])
    XCTAssertTrue(VoiceCatalog.voices(voices, locale: "zh").isEmpty)
  }
  func testLocalesSortedAndUnique() {
    XCTAssertEqual(
      VoiceCatalog.locales(
        [voice("a", "zh-CN"), voice("b", "en-US"), voice("c", "zh-CN")],
        displayLocale: Locale(identifier: "en")),
      ["zh-CN", "en-US"])
  }
  func testMultilingualCategoryIsFirstAndSeparateFromPrimaryLocales() {
    let catalog = [
      voice("en-US-AndrewMultilingualNeural", "en-US"),
      voice("fr-FR-RemyMultilingualNeural", "fr-FR"), voice("en-US-JennyNeural", "en-US"),
      voice("zh-CN-XiaoxiaoNeural", "zh-CN"),
    ]
    XCTAssertEqual(
      VoiceCatalog.locales(catalog, displayLocale: Locale(identifier: "en")),
      [VoiceCatalog.multilingual, "zh-CN", "en-US"])
    XCTAssertEqual(VoiceCatalog.voices(catalog, locale: VoiceCatalog.multilingual).count, 2)
    XCTAssertEqual(
      VoiceCatalog.voices(catalog, locale: "en-US").map(\.shortName), ["en-US-JennyNeural"])
    XCTAssertEqual(VoiceCatalog.languageTitle(VoiceCatalog.multilingual), "Multilingual")
  }
  func testTextValidationPreservesUnicodeAndParagraphs() {
    XCTAssertFalse(VoiceCatalog.validText(" \n\t"))
    XCTAssertTrue(VoiceCatalog.validText("你好👨‍👩‍👧‍👦\nHello & <world>"))
  }
}
