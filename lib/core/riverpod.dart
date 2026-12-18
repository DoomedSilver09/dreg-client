/// Riverpod 3 retries failing providers automatically (up to 10 times).
/// Against a school server that is down or rejecting us, that is a request
/// storm, so the app disables it: the user retries, background sync (later)
/// uses its own backoff.
Duration? noAutomaticRetry(int retryCount, Object error) => null;
