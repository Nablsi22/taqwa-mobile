import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Browser side of [WebBridge], written against `dart:js_interop` only.
///
/// Every browser call is wrapped: a private window, an old browser or a
/// blocked storage must degrade a feature, never crash the app.
abstract final class WebBridge {
  static const _localPrefix = 'taqwa.';

  /// `self.TAQWA_FIREBASE_CONFIG` from /firebase-config.js. Only string
  /// values are kept; anything else means "not configured".
  static Map<String, String>? firebaseConfig() {
    try {
      final raw = globalContext['TAQWA_FIREBASE_CONFIG'];
      if (raw == null) return null;
      final dart = raw.dartify();
      if (dart is! Map) return null;
      final config = <String, String>{};
      for (final entry in dart.entries) {
        final value = entry.value;
        if (value is String && value.isNotEmpty) {
          config[entry.key.toString()] = value;
        }
      }
      return config.isEmpty ? null : config;
    } catch (_) {
      return null;
    }
  }

  static bool get firebaseSdkLoaded {
    try {
      return globalContext.has('firebase_core') &&
          globalContext.has('firebase_messaging') &&
          globalContext['firebase_core'] != null &&
          globalContext['firebase_messaging'] != null;
    } catch (_) {
      return false;
    }
  }

  static Future<void> firebaseReady() async {
    try {
      final ready = _firebaseReady;
      if (ready == null) return;
      await ready.toDart.timeout(const Duration(seconds: 8));
    } catch (_) {
      // Push is optional: a slow or blocked CDN must not hold the app.
    }
  }

  static bool get isStandalone {
    try {
      if (_matchMedia('(display-mode: standalone)').matches) return true;
      return _navigator.standalone ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool get isAppleMobile {
    try {
      final ua = _navigator.userAgent;
      if (RegExp(r'iPhone|iPad|iPod').hasMatch(ua)) return true;
      // iPadOS 13+ reports a Mac user agent; only the iPad has touch.
      return ua.contains('Macintosh') && _navigator.maxTouchPoints > 1;
    } catch (_) {
      return false;
    }
  }

  static bool get supportsPush {
    try {
      return globalContext.has('Notification') &&
          globalContext.has('PushManager') &&
          _navigator.has('serviceWorker');
    } catch (_) {
      return false;
    }
  }

  static String get notificationPermission {
    try {
      if (!globalContext.has('Notification')) return 'unsupported';
      final ctor = globalContext.getProperty<JSObject?>('Notification'.toJS);
      final value = ctor?.getProperty<JSString?>('permission'.toJS);
      return value?.toDart ?? 'unsupported';
    } catch (_) {
      return 'unsupported';
    }
  }

  static String? readLocal(String key) {
    try {
      return _localStorage?.getItem('$_localPrefix$key');
    } catch (_) {
      return null;
    }
  }

  static void writeLocal(String key, String value) {
    try {
      _localStorage?.setItem('$_localPrefix$key', value);
    } catch (_) {
      // Storage full or blocked (private mode): the setting is just not kept.
    }
  }

  static void deleteLocal(String key) {
    try {
      _localStorage?.removeItem('$_localPrefix$key');
    } catch (_) {}
  }
}

@JS('taqwaFirebaseReady')
external JSPromise<JSAny?>? get _firebaseReady;

@JS('navigator')
external _Navigator get _navigator;

@JS('matchMedia')
external _MediaQueryList _matchMedia(String query);

@JS('localStorage')
external _Storage? get _localStorage;

extension type _Navigator(JSObject _) implements JSObject {
  external String get userAgent;
  external int get maxTouchPoints;

  /// Safari on iOS only: true when launched from the home screen.
  external bool? get standalone;
}

extension type _MediaQueryList(JSObject _) implements JSObject {
  external bool get matches;
}

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}
