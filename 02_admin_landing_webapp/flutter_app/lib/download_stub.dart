/// Non-web stub. The admin console is a browser app; native/unit-test builds
/// never call this, but the stub keeps the conditional import analysable.
void downloadBytes(List<int> bytes, String filename) =>
    throw UnsupportedError('JSON backup downloads are only available in the web build.');
