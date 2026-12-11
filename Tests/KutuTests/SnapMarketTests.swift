import XCTest
@testable import Kutu

final class SnapMarketTests: XCTestCase {
    func testSnapZonesUseVisibleFrameOriginAndSize() {
        let frame = CGRect(x: -1230, y: 920, width: 1200, height: 780)
        XCTAssertEqual(SnapZone.left.frame(in: frame), CGRect(x: -1230, y: 920, width: 600, height: 780))
        XCTAssertEqual(SnapZone.right.frame(in: frame), CGRect(x: -630, y: 920, width: 600, height: 780))
        XCTAssertEqual(SnapZone.full.frame(in: frame), frame)
        XCTAssertEqual(SnapZone.topLeft.frame(in: frame), CGRect(x: -1230, y: 1310, width: 600, height: 390))
        XCTAssertEqual(SnapZone.topRight.frame(in: frame), CGRect(x: -630, y: 1310, width: 600, height: 390))
        XCTAssertEqual(SnapZone.bottomLeft.frame(in: frame), CGRect(x: -1230, y: 920, width: 600, height: 390))
        XCTAssertEqual(SnapZone.bottomRight.frame(in: frame), CGRect(x: -630, y: 920, width: 600, height: 390))
        XCTAssertEqual(SnapZone.middle.frame(in: frame), CGRect(x: -830, y: 920, width: 400, height: 780))
    }

    func testAXCoordinatesOnDisplayAboveAndLeftOfPrimary() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let upperLeft = CGRect(x: -1280, y: 920, width: 1200, height: 750)
        let converted = SnapCoordinates.axFrame(from: upperLeft, primary: primary)
        XCTAssertEqual(converted, CGRect(x: -1280, y: -770, width: 1200, height: 750))
        XCTAssertEqual(SnapCoordinates.cocoaFrame(from: converted, primary: primary), upperLeft)
        XCTAssertEqual(SnapCoordinates.axFrame(from: primary, primary: primary), primary)
        let lower = CGRect(x: 220, y: -910, width: 700, height: 600)
        XCTAssertEqual(SnapCoordinates.axFrame(from: lower, primary: primary).minY, 1210)
    }

    func testSnapLayoutHitsDrawnCellsAndMissesGaps() {
        let layout = SnapLayout(size: CGSize(width: 800, height: 320))
        for (index, zone) in SnapZone.allCases.enumerated() {
            let rect = layout.cell(index)
            XCTAssertEqual(layout.zone(at: CGPoint(x: rect.midX, y: rect.midY)), zone)
        }
        XCTAssertNil(layout.zone(at: CGPoint(x: layout.cell(0).maxX + 4, y: 40)))
        XCTAssertNil(layout.zone(at: CGPoint(x: 24, y: 160)))
        XCTAssertNil(layout.zone(at: CGPoint(x: -1, y: 40)))
    }

    func testTwelveDataSingleQuote() throws {
        let response = Data(#"{"close":"182.1","percent_change":"-0.42","currency":"USD","name":"Apple","is_market_open":false}"#.utf8)
        let parsed = TwelveData.parse(response, symbols: ["AAPL"])
        let quote = try XCTUnwrap(parsed.results["AAPL"]).get()
        XCTAssertNil(parsed.problem)
        XCTAssertEqual(quote.close, 182.1)
        XCTAssertEqual(quote.change, -0.42)
        XCTAssertEqual(quote.currency, "USD")
        XCTAssertEqual(quote.name, "Apple")
        XCTAssertEqual(quote.isMarketOpen, false)
    }

    func testTwelveDataMixedBatchAndInvalidNumbers() throws {
        let response = Data("""
        {
          "MSFT":{"close":"412.2","percent_change":"1.2","currency":"USD","name":"Microsoft"},
          "ACME":{"code":404,"status":"error","message":"not available"},
          "BAD":{"close":"NaN","percent_change":"1","currency":"USD","name":"Bad"}
        }
        """.utf8)
        let parsed = TwelveData.parse(response, symbols: ["MSFT", "ACME", "BAD", "MISSING"])
        XCTAssertNil(parsed.problem)
        XCTAssertEqual(try XCTUnwrap(parsed.results["MSFT"]).get().close, 412.2)
        XCTAssertEqual(parsed.results["ACME"], .failure(.unavailableSymbol))
        XCTAssertEqual(parsed.results["BAD"], .failure(.invalidResponse))
        XCTAssertEqual(parsed.results["MISSING"], .failure(.unavailableSymbol))
    }

    func testTwelveDataTopLevelErrors() {
        let badKey = Data(#"{"code":401,"message":"invalid apikey","status":"error"}"#.utf8)
        let daily = Data(#"{"code":429,"message":"daily limit","status":"error"}"#.utf8)
        let minute = Data(#"{"code":429,"message":"per minute limit","status":"error"}"#.utf8)
        XCTAssertEqual(TwelveData.parse(badKey, symbols: ["AAPL"]).problem, .badKey)
        XCTAssertEqual(TwelveData.parse(daily, symbols: ["AAPL", "MSFT"]).problem, .dailyLimit)
        XCTAssertEqual(TwelveData.parse(minute, symbols: ["AAPL"]).problem, .rateLimit)
        XCTAssertEqual(TwelveData.parse(Data(), symbols: ["AAPL"], httpStatus: 503).problem, .offline)
        XCTAssertEqual(TwelveData.parse(Data("[]".utf8), symbols: ["AAPL"]).problem, .invalidResponse)
    }

    func testSymbolCleaningAndLimit() {
        XCTAssertEqual(TwelveData.symbol("  brk.b:x-y1\n"), "BRK.B:X-Y1")
        for invalid in ["", "AAPL,MSFT", "A/B", "A B", "東京", "ß", ":.-"] {
            XCTAssertNil(TwelveData.symbol(invalid))
        }
        let input = ["aapl", "AAPL", "brk.b", "*", "x:1"] + (0...9).map { "s\($0)" }
        XCTAssertEqual(TwelveData.symbols(input), ["AAPL", "BRK.B", "X:1", "S0", "S1", "S2", "S3", "S4"])
    }

    func testTruncgilParsingAndCurrencyFormatting() {
        let response = Data("""
        {"Update_Date":"2026-12-10","USD":{"Selling":34.25,"Change":-0.3},"GRA":{"Selling":3000},
        "XU100":{"Selling":9999.0,"Change":0.4},"DBITCOIN":{"Selling":100000,"Change":2},
        "GBP":{"Selling":"41.10"}}
        """.utf8)
        let rates = Market.parse(response)
        XCTAssertEqual(rates[.USD]?.value, 34.25)
        XCTAssertEqual(rates[.USD]?.change, -0.3)
        XCTAssertEqual(rates[.GRA]?.change, 0)
        XCTAssertNil(rates[.GBP])
        XCTAssertEqual(MarketItem.USD.formatted(34.25), "₺34,25")
        XCTAssertEqual(MarketItem.XU100.formatted(9999), "9.999")
        XCTAssertEqual(MarketItem.DBITCOIN.formatted(100000), "$100.000")
        XCTAssertEqual(MarketItem.BRENT.formatted(62.4), "$62,40")
        XCTAssertEqual(MarketItem.ONS.formatted(900.25), "$900,25")
    }

    func testMarketTabStartsHidden() {
        var settings = Settings()
        XCTAssertFalse(PanelTab.visible(settings).contains(.piyasa))
        settings.piyasaSekmesi = true
        XCTAssertEqual(PanelTab.visible(settings).suffix(2), [.piyasa, .mac])
        XCTAssertEqual(settings.piyasaKalemleri, ["USD", "EUR", "GRA", "XU100", "DBITCOIN"])
    }
}
