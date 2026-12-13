import Testing

@testable import Moov

struct DisplayNameTests {
    @Test func keepsNamesWithinTheLimit() {
        #expect(DisplayName.truncated("Movie.mkv", limit: 9) == "Movie.mkv")
        #expect(DisplayName.truncated("", limit: 9) == "")
    }

    @Test func cutsTheMiddleToExactlyTheLimit() {
        let name = "Some.Very.Long.Show.Name.S01E07.mkv"
        let truncated = DisplayName.truncated(name, limit: 20)

        #expect(truncated == "Some.Very…S01E07.mkv")
        #expect(truncated.count == 20)
    }

    @Test func countsCharactersNotCodeUnits() {
        #expect(DisplayName.truncated("第一季第二集第三版.mkv", limit: 8) == "第一季….mkv")
        #expect(DisplayName.truncated("ééééé👨‍👩‍👧👨‍👩‍👧", limit: 5) == "éé…👨‍👩‍👧👨‍👩‍👧")
    }
}
