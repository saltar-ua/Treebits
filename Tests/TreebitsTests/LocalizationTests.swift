import XCTest
@testable import Treebits

final class LocalizationTests: XCTestCase {
    /// Словниковий літерал з однаковими ключами падає під час виконання —
    /// застосунок упав би на першому ж рядку інтерфейсу англійською
    func testTranslationTableHasNoDuplicateKeys() {
        XCTAssertFalse(english.isEmpty)
    }
}
