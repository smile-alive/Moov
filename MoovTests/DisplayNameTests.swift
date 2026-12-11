import Testing

@testable import Moov

struct DisplayNameTests {
    @Test func keepsNamesWithinTheLimit() {
        #expect(DisplayName.truncated("Movie.mkv", limit: 9) == "Movie.mkv")
        #expect(DisplayName.truncated("", limit: 9) == "")
    }

    /// 截掉中间，开头的剧名和结尾的集数、扩展名都留着；结尾多留一个字符。
    @Test func cutsTheMiddleToExactlyTheLimit() {
        let name = "Some.Very.Long.Show.Name.S01E07.mkv"
        let truncated = DisplayName.truncated(name, limit: 20)

        #expect(truncated == "Some.Very…S01E07.mkv")
        #expect(truncated.count == 20)
    }

    /// 按字符计数，组合字符和中文不会被切成半个。
    @Test func countsCharactersNotCodeUnits() {
        #expect(DisplayName.truncated("第一季第二集第三版.mkv", limit: 8) == "第一季….mkv")
        #expect(DisplayName.truncated("ééééé👨‍👩‍👧👨‍👩‍👧", limit: 5) == "éé…👨‍👩‍👧👨‍👩‍👧")
    }
}
