import AriKit
import Foundation
import Testing

@Suite("Kept date formatters")
struct KeptFormattersTests {
    @Test("a shape is made once and shared, and writes what a fresh formatter writes")
    func sharesOnePerShape() {
        let first = KeptFormatters.template("d MMM", locale: Locale(identifier: "en_GB"))
        let again = KeptFormatters.template("d MMM", locale: Locale(identifier: "en_GB"))
        #expect(first === again)

        let fresh = DateFormatter()
        fresh.locale = Locale(identifier: "en_GB")
        fresh.setLocalizedDateFormatFromTemplate("d MMM")
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(first.string(from: date) == fresh.string(from: date))
    }

    @Test("another time zone, locale or calendar gets a formatter of its own")
    func keysEverythingThatChangesTheText() {
        let london = KeptFormatters.fixed(
            "HH:mm", locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC"))
        let tokyo = KeptFormatters.fixed(
            "HH:mm", locale: Locale(identifier: "en_GB"),
            timeZone: TimeZone(identifier: "Asia/Tokyo"))
        #expect(london !== tokyo)
        let date = Date(timeIntervalSince1970: 0)
        #expect(london.string(from: date) == "00:00")
        #expect(tokyo.string(from: date) == "09:00")
        #expect(KeptFormatters.posixUTC("yyyy-MM-dd").string(from: date) == "1970-01-01")
    }
}
