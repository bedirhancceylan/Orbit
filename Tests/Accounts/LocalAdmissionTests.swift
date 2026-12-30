import XCTest
@testable import Desk

final class LocalAdmissionTests:XCTestCase {
    private let sample=String(repeating:"x",count:15)

    func testCreationReportsFirstInvalidFieldInKeyboardOrder() {
        var input=LocalAdmission()
        XCTAssertEqual(input.invalidField(for:.create),.first)
        input.first="  Ada  "
        XCTAssertEqual(input.invalidField(for:.create),.last)
        input.last="123"
        XCTAssertEqual(input.invalidField(for:.create),.last)
        input.last="Örnek"
        input.email="incomplete"
        XCTAssertEqual(input.invalidField(for:.create),.email)
        input.email=" Ada@EXAMPLE.invalid "
        XCTAssertEqual(input.invalidField(for:.create),.password)
        input.password=sample
        input.confirmation=sample+" "
        XCTAssertEqual(input.invalidField(for:.create),.confirmation)
        input.confirmation=sample
        XCTAssertNil(input.invalidField(for:.create))
    }

    func testResetUsesExistingNameAndTheSameCharacterAndByteLimitsAsCreation() {
        var input=LocalAdmission()
        for (password,valid) in [(String(repeating:"x",count:14),false),(sample,true),
                               (String(repeating:" ",count:15),false),(String(repeating:"ğ",count:256),true),
                               (String(repeating:"ğ",count:256)+"x",false)] {
            input.password=password
            input.confirmation=password
            XCTAssertEqual(MacProfile.acceptablePassword(password),valid)
            XCTAssertEqual(input.invalidField(for:.reset),valid ? nil:.password)
        }
        input.password=sample
        input.confirmation=""
        XCTAssertEqual(input.invalidField(for:.reset),.confirmation)
        input.confirmation=sample
        XCTAssertNil(input.invalidField(for:.reset))
        XCTAssertEqual(input.invalidField(for:.create),.first)
    }

    func testSignInNeverDependsOnRegistrationFieldsOrConfirmation() {
        var input=LocalAdmission()
        XCTAssertEqual(input.invalidField(for:.signIn),.password)
        input.password=sample
        XCTAssertNil(input.invalidField(for:.signIn))
        XCTAssertEqual(input.invalidField(for:.reset),.confirmation)
        XCTAssertEqual(input.message(.password,mode:.signIn),LocalAdmission.incorrect)
        XCTAssertEqual(input.message(.password,mode:.reset),LocalAdmission.rule)
    }

    func testLeavingEntryRouteDiscardsBothPasswordsAndPreservesPreference() {
        var input=LocalAdmission()
        XCTAssertTrue(input.remember)
        input.first="Ada"
        input.remember=false
        input.password=sample
        input.confirmation=sample
        input.discardPasswords()
        XCTAssertTrue(input.password.isEmpty)
        XCTAssertTrue(input.confirmation.isEmpty)
        XCTAssertFalse(input.remember)
        XCTAssertEqual(input.first,"Ada")
    }

    @MainActor func testHeadingsAndErrorsFollowApplicationLanguage() {
        let previous=OrbitLanguage.english
        defer {OrbitLanguage.english=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            let titles=[LocalAdmission.Mode.create.title,LocalAdmission.Mode.signIn.title,LocalAdmission.Mode.reset.title]
            XCTAssertEqual(titles,english
                ? ["Create a local account","Sign in on this Mac","Reset local password"]
                : ["Bu Mac’te hesap oluştur","Bu Mac’e giriş","Yerel parolayı yenile"])
            XCTAssertEqual(LocalAdmission.mismatch,english ? "The passwords do not match.":"İki parola eşleşmiyor.")
            XCTAssertEqual(LocalAdmission.incorrect,english ? "Incorrect password.":"Parola doğru değil.")
        }
    }
}
