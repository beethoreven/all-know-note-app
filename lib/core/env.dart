/// Build-time settings. Neither is secret; both can be overridden for a test setup with
/// `--dart-define=AKN_API_BASE=...` / `--dart-define=AKN_WEB_CLIENT_ID=...`.
abstract final class Env {
  /// The all-know-note backend: router-backend's address plus `/all-know-note`, no trailing slash. Render added the
  /// `-3hl2` suffix because the name `router-backend` was already taken on onrender.com.
  static const apiBase = String.fromEnvironment(
    'AKN_API_BASE',
    defaultValue: 'https://router-backend-3hl2.onrender.com/all-know-note',
  );

  /// Google Cloud project all-know-note, OAuth client "all-know-note-web" (web application). The phone
  /// asks Google for ID tokens with this as the audience, and the backend checks it
  /// (ALL_KNOW_NOTE__GOOGLE_CLIENT_ID).
  static const webClientId = String.fromEnvironment(
    'AKN_WEB_CLIENT_ID',
    defaultValue: '258026525128-begt7a128rupobo0q3k7ujr7qperqi8i.apps.googleusercontent.com',
  );

  static bool get googleConfigured => webClientId.isNotEmpty;
}
