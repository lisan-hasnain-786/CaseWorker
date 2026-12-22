import Foundation

/// Answers that are asked for each time and never saved in the case.
enum Sensitive {
    private static let patterns = [
        "social security", "ssn", "passport", "alien (registration )?number", "a-number", "uscis",
        "account (number|no)", "routing", "iban", "sort code", "card (number|no)", "cvv", "security code",
        "pin", "password", "driver'?s? licen[cs]e", "licen[cs]e (number|no)", "tax(payer)? id",
        "taxpayer identification", "itin", "national insurance", "medicare (number|no|beneficiary)",
    ]

    static func isSensitive(_ label: String) -> Bool {
        patterns.contains { label.range(of: "\\b(\($0))\\b", options: [.regularExpression, .caseInsensitive]) != nil }
    }
}

/// Facts that many forms ask for. Offered as an answer, never filled in unasked.
struct MyDetails: Codable, Equatable {
    var firstName = ""
    var lastName = ""
    var birthDate = ""
    var phone = ""
    var email = ""
    var street = ""
    var city = ""
    var state = ""
    var postcode = ""

    var fullName: String { [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ") }

    func suggestion(for label: String) -> String? {
        func has(_ pattern: String) -> Bool {
            label.range(of: "\\b(\(pattern))\\b", options: [.regularExpression, .caseInsensitive]) != nil
        }
        // Somebody else's name or address is not mine.
        if has("spouse('?s)?|partner('?s)?|child('?s)?|children|parent('?s)?|mother('?s)?|father('?s)?|employer('?s)?|"
               + "emergency|representative('?s)?|doctor('?s)?|physician('?s)?|landlord('?s)?|witness|preparer('?s)?|"
               + "company|business|bank") { return nil }
        let found: String
        if has("first name|given names?|forename") { found = firstName }
        else if has("last name|family name|surname") { found = lastName }
        else if has("middle|maiden|user") { return nil }
        else if has("e-?mail") { found = email }
        else if has("phone|telephone|mobile|cell") { found = phone }
        else if has("birth|dob") { found = has("place|city|country|state") ? "" : birthDate }
        else if has("zip|zip code|postcode|postal code") { found = postcode }
        else if has("city|town") { found = city }
        else if has("state") { found = state }
        else if has("street|address|address line 1") { found = has("line 2|apt|unit") ? "" : street }
        else if has("name") { found = fullName }
        else { return nil }
        return found.isEmpty ? nil : found
    }
}
