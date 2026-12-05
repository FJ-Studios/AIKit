/// Placeholder credentials for tests. None of them is, or looks like, a real key.
enum TestCredential {
    /// The credential a test hands an OpenAI-shaped provider.
    static let openAI = "test-credential-openai"
    /// The credential a test hands an Anthropic-shaped provider.
    static let anthropic = "test-credential-anthropic"
    /// A second, distinct credential, for tests that compare two.
    static let other = "test-credential-other"
}
