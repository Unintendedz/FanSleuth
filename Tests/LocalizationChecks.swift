// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

var failures = 0

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard !condition() else { return }
    failures += 1
    FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
}

guard CommandLine.arguments.count == 2,
      let appBundle = Bundle(path: CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("FAIL: load the built FanSleuth app bundle\n".utf8))
    exit(1)
}

func languageBundle(_ language: String) -> Bundle? {
    guard let path = appBundle.path(forResource: language, ofType: "lproj") else { return nil }
    return Bundle(path: path)
}

func localized(_ key: String, language: String, table: String? = nil) -> String {
    languageBundle(language)?.localizedString(forKey: key, value: nil, table: table) ?? ""
}

func strings(_ language: String, table: String) -> [String: String] {
    guard let path = appBundle.path(
        forResource: table,
        ofType: "strings",
        inDirectory: nil,
        forLocalization: language
    ), let dictionary = NSDictionary(contentsOfFile: path) as? [String: String] else {
        return [:]
    }
    return dictionary
}

expect(localized("Watching for fan acceleration", language: "en") == "Watching for fan acceleration",
       "English UI copy is bundled")
expect(localized("Watching for fan acceleration", language: "zh-Hans") == "风扇加速监测中",
       "Simplified Chinese UI copy is bundled")
expect(localized("CFBundleDisplayName", language: "en", table: "InfoPlist") == "FanSleuth",
       "English app name is FanSleuth")
expect(localized("CFBundleDisplayName", language: "zh-Hans", table: "InfoPlist") == "风扇侦探",
       "Simplified Chinese app name is localized")

let englishKeys = Set(strings("en", table: "Localizable").keys)
let chineseKeys = Set(strings("zh-Hans", table: "Localizable").keys)
expect(!englishKeys.isEmpty, "English localization contains UI copy")
expect(englishKeys == chineseKeys, "English and Simplified Chinese contain the same localization keys")

if failures > 0 { exit(1) }
print("LocalizationChecks: all checks passed")
