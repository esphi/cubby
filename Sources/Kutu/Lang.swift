import Foundation

/// Arayüz dili: Ayarlar'dan "sistem", "tr" ya da "en". Yeniden başlatmadan değişir.
enum Lang {
    /// Store ayarı değişince güncellenir (her iş parçacığından okunabilsin diye basit değer).
    nonisolated(unsafe) static var setting = "sistem"

    static var code: String {
        if setting != "sistem" { return setting }
        return Locale.preferredLanguages.first?.hasPrefix("tr") == true ? "tr" : "en"
    }

    static var isEnglish: Bool { code == "en" }
}

/// Türkçe metni seçili dile çevirir (sözlük: Strings.swift).
func L(_ tr: String) -> String {
    guard Lang.isEnglish else { return tr }
    return englishStrings[tr] ?? tr
}

/// Biçimli metin: L("%d kelime", n)
func L(_ tr: String, _ args: CVarArg...) -> String {
    String(format: L(tr), arguments: args)
}

/// Yüzde: Türkçede "%80", İngilizcede "80%".
func pct(_ n: Int) -> String { Lang.isEnglish ? "\(n)%" : "%\(n)" }
