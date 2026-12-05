import CoreKit
import Foundation
import NetKit

/// A route whose body is a typed value. It is not an `EndPoint` until it is sealed, so a body that cannot be encoded
/// is a thrown error and never a request sent without one.
protocol WireEndPoint: Sendable {
    var scheme: String { get }
    var host: String { get }
    var port: Int? { get }
    var apiPath: String { get }
    var apiFilePath: String { get }
    var path: String { get }
    var method: RequestMethod { get }
    var header: [String: String]? { get }
    /// The request body; nil for a call that has none.
    /// - Throws: An encoding error when the body is not a JSON object.
    func wireBody() throws -> [String: JSONValue]?
}

extension WireEndPoint {
    /// The `EndPoint` NetKit sends, holding the body already encoded.
    /// - Throws: An encoding error when the body is not a JSON object.
    func sealed() throws -> SealedEndPoint {
        try SealedEndPoint(self)
    }
}

/// Encodes a typed request body to the members of a JSON object.
func encodeWireBody(_ body: some Encodable) throws -> [String: JSONValue] {
    let codec = JSONCodec()
    return try codec.decode([String: JSONValue].self, from: codec.encode(body))
}

/// The one place AIKit meets NetKit's untyped body: `EndPoint` declares it as a dictionary of `Any`.
struct SealedEndPoint: EndPoint {
    let scheme: String
    let host: String
    let port: Int?
    let apiPath: String
    let apiFilePath: String
    let path: String
    let method: RequestMethod
    let header: [String: String]?
    let encodedBody: [String: JSONValue]?

    init(_ route: some WireEndPoint) throws {
        scheme = route.scheme
        host = route.host
        port = route.port
        apiPath = route.apiPath
        apiFilePath = route.apiFilePath
        path = route.path
        method = route.method
        header = route.header
        encodedBody = try route.wireBody()
    }

    var queryParams: [String: Any]? { nil }
    var body: [String: Any]? { encodedBody?.mapValues(\.untyped) }
}
