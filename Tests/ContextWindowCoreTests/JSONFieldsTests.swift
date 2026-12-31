import Foundation
import Testing
@testable import ContextWindowCore

private func fields(_ keys: Set<String>, _ json: String) -> [String: Any]? {
    JSONFields.read(keys, from: Data(json.utf8))
}

@Test func jsonFieldsReadsEachKindOfValue() throws {
    let json = """
     { "text" : "caf\u{e9} \\"quoted\\" \\\\", "number":12.5 , "yes":true,"none":null,
       "object": {"depth": 2, "list": [1, {"a": "}"}]}, "last":"\\u0041" }\n
    """
    let read = try #require(fields(["text", "number", "yes", "none", "object", "last"], json))
    #expect(read["text"] as? String == "café \"quoted\" \\")
    #expect(read["number"] as? Double == 12.5)
    #expect(read["yes"] as? Bool == true)
    #expect(read["none"] is NSNull)
    #expect((read["object"] as? [String: Any])?["depth"] as? Int == 2)
    #expect(read["last"] as? String == "A")
}

@Test func jsonFieldsLeavesOutOtherFields() throws {
    let read = try #require(fields(["title"], #"{"config":{"x":[1,2]},"title":"T","tail":[{}]}"#))
    #expect(read.count == 1)
    #expect(read["title"] as? String == "T")
}

@Test func jsonFieldsIgnoresSameKeyInsideSkippedValues() throws {
    let json = #"{"config":[{"title":"inner"},"\"title\":\"text\"","]}{[\\"],"title":"outer","more":{"title":"inner"}}"#
    #expect(try #require(fields(["title"], json))["title"] as? String == "outer")
}

@Test func jsonFieldsIsEmptyWhenNoKeyIsPresent() throws {
    #expect(try #require(fields(["title"], "{}")).isEmpty)
    #expect(try #require(fields(["title"], #"{"a":1}"#)).isEmpty)
}

@Test(arguments: [
    "", "[]", "null", "{", #"{"title""#, #"{"title":"#, #"{"title":"T"#, #"{"title":"T""#, #"{"title":"T","#,
    #"{"title":"T","config":{"a":[1,2]"#, #"{"title":"T","config":"abc\"#, #"{"title":"T"} {"#, #"{"title":}"#,
])
func jsonFieldsRejectsIncompleteOrOtherJSON(_ json: String) {
    #expect(fields(["title"], json) == nil)
}
