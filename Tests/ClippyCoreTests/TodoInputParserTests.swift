import ClippyCore
import Testing

@Suite("TodoInputParser")
struct TodoInputParserTests {
    @Test("Parses a single plain task")
    func singleTask() {
        #expect(TodoInputParser.parse("  Buy groceries  ") == ["Buy groceries"])
    }

    @Test("Preserves commas inside normal sentences")
    func preservesCommas() {
        let result = TodoInputParser.parse("Call Alex, confirm Tuesday at 3pm")
        #expect(result == ["Call Alex, confirm Tuesday at 3pm"])
    }

    @Test("Splits CRLF, CR, and LF multi-line input and ignores blank lines")
    func multiLineNormalization() {
        let input = "Buy milk\r\n\r\nReply to Sam\rBook dentist\n   \n"
        #expect(TodoInputParser.parse(input) == ["Buy milk", "Reply to Sam", "Book dentist"])
    }

    @Test("Strips common bullet, checkbox, and numbered prefixes")
    func stripsListPrefixes() {
        let input = """
        - Buy milk
        * [ ] Walk the dog
        - [x] Send invoice
        • Water plants
        1. Review PR
        2) Ship build
        [] Clean desk
        """
        #expect(TodoInputParser.parse(input) == [
            "Buy milk",
            "Walk the dog",
            "Send invoice",
            "Water plants",
            "Review PR",
            "Ship build",
            "Clean desk"
        ])
    }

    @Test("Does not strip negative numbers without bullet spacing")
    func preservesNegativeNumbers() {
        #expect(TodoInputParser.parse("-5C jacket needed") == ["-5C jacket needed"])
    }

    @Test("Drops lines that only contain bullet markers")
    func dropsEmptyMarkerLines() {
        #expect(TodoInputParser.parse("-   \n1.   \n[ ]  ") == [])
    }
}
