/// Mobile (Android/iOS) side of [WebBridge]: nothing browser-related exists,
/// so every answer is the neutral one.
abstract final class WebBridge {
  /// `self.TAQWA_FIREBASE_CONFIG` from /firebase-config.js.
  static Map<String, String>? firebaseConfig() => null;

  /// True when web/firebase-init.js has put the Firebase JS SDK on `window`.
  static bool get firebaseSdkLoaded => false;

  /// Waits (bounded) for web/firebase-init.js to finish loading the SDK.
  static Future<void> firebaseReady() async {}

  /// Opened from the home screen icon (installed web app).
  static bool get isStandalone => false;

  /// iPhone/iPad, including iPadOS reporting itself as a Mac.
  static bool get isAppleMobile => false;

  /// The browser can receive push messages at all.
  static bool get supportsPush => false;

  /// `Notification.permission`: default | granted | denied | unsupported.
  static String get notificationPermission => 'unsupported';

  /// Non-sensitive settings only (never tokens). Null when unavailable.
  static String? readLocal(String key) => null;
  static void writeLocal(String key, String value) {}
  static void deleteLocal(String key) {}
}
