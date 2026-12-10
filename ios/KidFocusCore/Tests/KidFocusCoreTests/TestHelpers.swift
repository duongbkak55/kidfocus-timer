import Testing

/// Ghi nhận một lỗi nếu biểu thức không ném (tương đương assertTrue(runCatching{}.isFailure)).
func expectThrows(_ body: () throws -> Void, sourceLocation: SourceLocation = #_sourceLocation) {
    do {
        try body()
        Issue.record("Expected an error to be thrown", sourceLocation: sourceLocation)
    } catch {
        // expected
    }
}

extension Array {
    /// Tương đương .single() của Kotlin: đúng một phần tử.
    func single(sourceLocation: SourceLocation = #_sourceLocation) -> Element {
        #expect(count == 1, sourceLocation: sourceLocation)
        return first!
    }

    /// Tương đương .single { } của Kotlin: đúng một phần tử thỏa điều kiện.
    func single(_ predicate: (Element) throws -> Bool, sourceLocation: SourceLocation = #_sourceLocation) rethrows -> Element {
        let matched = try filter(predicate)
        #expect(matched.count == 1, sourceLocation: sourceLocation)
        return matched.first!
    }
}
