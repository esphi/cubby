import Foundation
import Security
import SwiftUI

enum TwelveData {
    enum Problem: Error, Equatable {
        case badKey, unavailableSymbol, dailyLimit, rateLimit, offline, invalidResponse

        var title: String {
            switch self {
            case .badKey: return L("Twelve Data anahtarı yanlış.")
            case .unavailableSymbol: return L("Sembol bulunamadı ya da planında yok.")
            case .dailyLimit: return L("Günlük istek sınırı doldu.")
            case .rateLimit: return L("İstek sınırına ulaşıldı. Biraz sonra yeniden denenecek.")
            case .offline: return L("Twelve Data'ya bağlanılamadı.")
            case .invalidResponse: return L("Hisse verisi alınamadı.")
            }
        }
    }

    struct Quote: Equatable {
        let close: Double
        let change: Double
        let currency: String
        let name: String
        let isMarketOpen: Bool?
    }

    struct Quotes: Equatable {
        var results: [String: Result<Quote, Problem>] = [:]
        var problem: Problem?
    }

    private static let lettersAndDigits = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
    private static let allowed = lettersAndDigits.union(CharacterSet(charactersIn: ".:-"))

    static func symbol(_ value: String) -> String? {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.unicodeScalars.allSatisfy(allowed.contains),
              clean.unicodeScalars.contains(where: lettersAndDigits.contains) else { return nil }
        return clean.uppercased()
    }

    static func symbols(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var cleaned: [String] = []
        for value in values {
            guard let symbol = symbol(value), seen.insert(symbol).inserted else { continue }
            cleaned.append(symbol)
            if cleaned.count == 8 { break }
        }
        return cleaned
    }

    static func parse(_ data: Data, symbols: [String], httpStatus: Int = 200) -> Quotes {
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let error = problem(code: object?["code"] as? Int ?? httpStatus,
                               message: object?["message"] as? String ?? "") {
            return Quotes(problem: error)
        }
        guard let object, object["status"] as? String != "error" else {
            return Quotes(problem: .invalidResponse)
        }
        var quotes = Quotes()
        for symbol in symbols {
            let fields = symbols.count == 1 ? object : object[symbol] as? [String: Any]
            guard let fields else {
                quotes.results[symbol] = .failure(.unavailableSymbol)
                continue
            }
            if let error = problem(code: fields["code"] as? Int ?? 200, message: fields["message"] as? String ?? "") {
                quotes.results[symbol] = .failure(error)
            } else if fields["status"] as? String == "error" {
                quotes.results[symbol] = .failure(.invalidResponse)
            } else if let close = (fields["close"] as? String).flatMap(Double.init), close.isFinite,
                      let change = (fields["percent_change"] as? String).flatMap(Double.init), change.isFinite,
                      let currency = fields["currency"] as? String, let name = fields["name"] as? String {
                quotes.results[symbol] = .success(Quote(close: close, change: change, currency: currency,
                                                        name: name, isMarketOpen: fields["is_market_open"] as? Bool))
            } else {
                quotes.results[symbol] = .failure(.invalidResponse)
            }
        }
        return quotes
    }

    private static func problem(code: Int, message: String) -> Problem? {
        let message = message.lowercased()
        switch code {
        case 401: return .badKey
        case 400, 403, 404: return .unavailableSymbol
        case 429:
            return message.contains("minute") && !message.contains("day") && !message.contains("daily")
                ? .rateLimit : .dailyLimit
        case 500...599: return .offline
        case 200...299: return nil
        default: return .invalidResponse
        }
    }
}

private enum MarketKeychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.kutu.notch.twelvedata",
        kSecAttrAccount as String: "api"
    ]

    static func read() throws -> String? {
        var options = query
        options[kSecReturnData as String] = true
        options[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(options as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else { throw Failure.access }
        return value
    }

    static func save(_ key: String) throws {
        let data = Data(key.utf8)
        let attributes = [kSecValueData as String: data] as CFDictionary
        var status = SecItemUpdate(query as CFDictionary, attributes)
        if status == errSecItemNotFound {
            var options = query
            options[kSecValueData as String] = data
            status = SecItemAdd(options as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.access }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.access }
    }

    private enum Failure: Error { case access }
}

@MainActor
final class StockQuotes: ObservableObject {
    @Published private(set) var quotes = TwelveData.Quotes()
    private var nextRequest: TimeInterval = 0
    private var dailyReset: Date?
    private var revision = 0

    func reset() {
        revision += 1
        dailyReset = nil
        quotes = TwelveData.Quotes()
    }

    func watch(key: String, symbols: [String], visible: () -> Bool) async {
        guard MusicDemo.active == nil, !symbols.isEmpty else { return }
        let currentRevision = revision
        while !Task.isCancelled && visible() && revision == currentRevision {
            let wait = max(nextRequest - ProcessInfo.processInfo.systemUptime, dailyReset?.timeIntervalSinceNow ?? 0)
            if wait > 0 {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                continue
            }
            nextRequest = ProcessInfo.processInfo.systemUptime + 300
            let result = await Self.fetch(key: key, symbols: symbols)
            guard !Task.isCancelled, visible(), revision == currentRevision else { return }
            quotes = result
            if result.problem == .badKey { return }
            if result.problem == .dailyLimit || result.results.values.contains(.failure(.dailyLimit)) {
                var utc = Calendar(identifier: .gregorian)
                utc.timeZone = TimeZone(secondsFromGMT: 0)!
                dailyReset = utc.dateInterval(of: .day, for: Date())?.end
            }
        }
    }

    private static let session = URLSession(configuration: .ephemeral)

    private static func fetch(key: String, symbols: [String]) async -> TwelveData.Quotes {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "api.twelvedata.com"
        url.path = "/quote"
        url.queryItems = [URLQueryItem(name: "symbol", value: symbols.joined(separator: ","))]
        guard let endpoint = url.url else { return TwelveData.Quotes(problem: .invalidResponse) }
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("apikey " + key, forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await session.data(for: request, delegate: RejectQuoteRedirect())
            guard let response = response as? HTTPURLResponse else { return TwelveData.Quotes(problem: .offline) }
            return TwelveData.parse(data, symbols: symbols, httpStatus: response.statusCode)
        } catch {
            return TwelveData.Quotes(problem: .offline)
        }
    }

    /// Yetkilendirme başlığı verilen sunucuda kalır.
    private final class RejectQuoteRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}

struct MarketTab: View {
    @ObservedObject var c: NotchController
    @ObservedObject var store: Store
    @ObservedObject var market: Market
    @ObservedObject var stocks: StockQuotes
    @State private var editing = false
    @State private var hasKey = false
    @State private var enteredKey = ""
    @State private var symbol = ""
    @State private var keyProblem: String?
    @State private var symbolProblem: String?
    @State private var keyRevision = 0

    private struct StockWatchID: Equatable {
        let symbols: [String]
        let keyRevision: Int
    }

    private var symbols: [String] { TwelveData.symbols(store.settings.hisseler) }
    private var visible: Bool {
        c.expanded && c.tab == .piyasa && !c.overlayOpen && !c.windowSnap.dragging && store.settings.piyasaSekmesi
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                ratesCard
                stocksCard
            }
            Text(L("Truncgil · Twelve Data · yatırım tavsiyesi değildir"))
                .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.62))
        }
        .task { await market.watchRates { visible } }
        .task(id: StockWatchID(symbols: symbols, keyRevision: keyRevision)) {
            guard visible else { return }
            do {
                let key = try MarketKeychain.read()
                hasKey = key != nil
                if let key {
                    c.clipboard.protectSecret(key)
                    let requested = symbols
                    await stocks.watch(key: key, symbols: requested) { visible && symbols == requested }
                }
            } catch {
                keyProblem = L("Anahtar Zinciri'ne erişilemedi.")
            }
        }
    }

    private var ratesCard: some View {
        let selected = MarketItem.allCases.filter { store.settings.piyasaKalemleri.contains($0.rawValue) }
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    CardTitle(text: L("Döviz, altın, endeks"), icon: "chart.line.uptrend.xyaxis")
                    Spacer()
                    LabeledChip(icon: editing ? "checkmark" : "slider.horizontal.3",
                                title: editing ? L("Bitti") : L("Düzenle"), active: editing) { editing.toggle() }
                }
                if editing {
                    ScrollView {
                        FlowLayout {
                            ForEach(MarketItem.allCases) { item in
                                let on = selected.contains(item)
                                LabeledChip(icon: on ? "checkmark" : "plus", title: item.title, active: on) {
                                    if on {
                                        store.settings.piyasaKalemleri.removeAll { $0 == item.rawValue }
                                    } else {
                                        store.settings.piyasaKalemleri.append(item.rawValue)
                                    }
                                }
                            }
                        }
                    }
                } else if selected.isEmpty {
                    EmptyNote(icon: "chart.line.uptrend.xyaxis", title: L("Kalem seçilmedi"),
                              text: L("Düzenle'ye basıp görmek istediğin kalemleri seç."))
                } else {
                    if market.failed { note(L("Truncgil verisi alınamadı.")) }
                    ScrollView {
                        VStack(spacing: 7) {
                            ForEach(selected) { item in
                                if let rate = market.rates[item] {
                                    quoteRow(item.title, value: item.formatted(rate.value), change: rate.change)
                                } else {
                                    quoteRow(item.title, value: "—", change: nil)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
    }

    private var stocksCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    CardTitle(text: L("Hisseler"), icon: "list.bullet.rectangle")
                    Spacer()
                    if hasKey {
                        LabeledChip(icon: "key.slash", title: L("Anahtarı sil"), active: false, action: removeKey)
                    }
                }
                if let keyProblem { note(keyProblem) }
                if hasKey {
                    HStack(spacing: 6) {
                        TextField(L("Sembol (ör. AAPL)"), text: $symbol).onSubmit(addSymbol)
                        LabeledChip(icon: "plus", title: L("Ekle"), active: false, action: addSymbol)
                    }
                    if let symbolProblem { note(symbolProblem) }
                    if let problem = stocks.quotes.problem { note(problem.title) }
                    if symbols.isEmpty {
                        EmptyNote(icon: "plus.circle", title: L("Hisse ekle"),
                                  text: L("Bir sembol yaz ve Enter'a bas. En çok sekiz hisse ekleyebilirsin."))
                    } else {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(symbols, id: \.self) { stockRow($0) }
                            }
                        }
                        .scrollIndicators(.never)
                    }
                } else {
                    note(L("Hisse fiyatları için kendi ücretsiz Twelve Data anahtarını gir."))
                    HStack(spacing: 6) {
                        SecureField(L("Twelve Data anahtarı"), text: $enteredKey).onSubmit(saveKey)
                        LabeledChip(icon: "key", title: L("Anahtarı kaydet"), active: false, action: saveKey)
                            .disabled(enteredKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Link(L("Ücretsiz anahtar al"), destination: URL(string: "https://twelvedata.com/register")!)
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color(hex: "#7CC4FF"))
                    Spacer(minLength: 0)
                }
                note(L("BIST hisseleri ücretsiz planda olmayabilir."))
            }
            .textFieldStyle(.roundedBorder)
        }
    }

    private func stockRow(_ symbol: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                switch stocks.quotes.results[symbol] {
                case .success(let quote):
                    quoteRow(symbol, value: Self.stockValue(quote), change: quote.change)
                    note(quote.name)
                case .failure(let error):
                    quoteRow(symbol, value: "—", change: nil)
                    note(error.title)
                case nil:
                    quoteRow(symbol, value: "—", change: nil)
                    if stocks.quotes.problem == nil { note(L("Sıradaki yenileme bekleniyor.")) }
                }
            }
            CircleButton(icon: "xmark", help: L("Kaldır: %@", symbol)) {
                store.settings.hisseler = symbols.filter { $0 != symbol }
                symbolProblem = nil
            }
        }
    }

    private func quoteRow(_ title: String, value: String, change: Double?) -> some View {
        HStack(spacing: 8) {
            Text(title).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 4)
            Text(value).monospacedDigit().lineLimit(1)
            if let change {
                Text(Self.changeText(change))
                    .monospacedDigit()
                    .foregroundStyle(change >= 0 ? Color(hex: "#7EE0A1") : Color(hex: "#FF8A80"))
                    .frame(minWidth: 62, alignment: .trailing)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.white.opacity(0.9))
    }

    private static func changeText(_ value: Double) -> String {
        let number = abs(value).formatted(.number.precision(.fractionLength(2)).locale(trLocale))
        let percent = pct(0).replacingOccurrences(of: "0", with: number)
        return (value == 0 ? "" : (value > 0 ? "▲ " : "▼ ")) + percent
    }

    private static func stockValue(_ quote: TwelveData.Quote) -> String {
        let value = quote.close.formatted(.number.precision(.fractionLength(2)).locale(trLocale))
        switch quote.currency {
        case "USD": return "$" + value
        case "TRY": return "₺" + value
        case "EUR": return "€" + value
        default: return value + " " + quote.currency
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func addSymbol() {
        guard let value = TwelveData.symbol(symbol) else { symbolProblem = L("Geçerli bir hisse sembolü gir."); return }
        guard !symbols.contains(value) else { symbolProblem = L("Bu sembol zaten ekli."); return }
        guard symbols.count < 8 else { symbolProblem = L("En çok sekiz hisse ekleyebilirsin."); return }
        store.settings.hisseler = symbols + [value]
        symbol = ""
        symbolProblem = nil
    }

    private func saveKey() {
        let key = enteredKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        guard !key.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else { keyProblem = L("Anahtar boşluk içeremez."); return }
        do {
            try MarketKeychain.save(key)
            c.clipboard.protectSecret(key)
            enteredKey = ""
            hasKey = true
            keyProblem = nil
            stocks.reset()
            keyRevision += 1
        } catch {
            keyProblem = L("Anahtar Zinciri'ne erişilemedi.")
        }
    }

    private func removeKey() {
        do {
            try MarketKeychain.remove()
            enteredKey = ""
            hasKey = false
            keyProblem = nil
            stocks.reset()
            keyRevision += 1
        } catch {
            keyProblem = L("Anahtar Zinciri'ne erişilemedi.")
        }
    }
}
