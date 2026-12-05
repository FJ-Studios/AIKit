import Foundation

/// The one place the wire layer builds its JSON coders.
enum WireJSON {
    static func encoder() -> JSONEncoder { JSONEncoder() }
    static func decoder() -> JSONDecoder { JSONDecoder() }
}
