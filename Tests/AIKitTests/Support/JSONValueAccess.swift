import CoreKit
import Foundation

/// Typed reads over a wire body, for assertions.
extension JSONValue {
    init(wire data: Data) throws {
        self = try JSONCodec().decode(JSONValue.self, from: data)
    }

    subscript(_ key: String) -> JSONValue? { object?[key] }

    var object: [String: JSONValue]? {
        if case .object(let members) = self { members } else { nil }
    }

    var array: [JSONValue]? {
        if case .array(let elements) = self { elements } else { nil }
    }

    var string: String? {
        if case .string(let text) = self { text } else { nil }
    }

    var int: Int? {
        if case .integer(let number) = self { Int(number) } else { nil }
    }

    var double: Double? {
        switch self {
        case .double(let number): number
        case .integer(let number): Double(number)
        case .string, .bool, .array, .object, .null: nil
        }
    }

    var bool: Bool? {
        if case .bool(let flag) = self { flag } else { nil }
    }
}
