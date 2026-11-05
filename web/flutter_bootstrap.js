// =============================================================================
// Al-Taqwa web — start-up. Flutter replaces the two {{…}} tokens at build time.
//
// 1. Starts loading the Firebase JS SDK — vendored in vendor/firebase/, never
//    from a CDN — when the server has push configured. It is published as the
//    window globals FlutterFire looks for (`firebase_core`,
//    `firebase_messaging`), so FlutterFire never injects its own inline
//    loader script, which the page's Content-Security-Policy would refuse.
//    `window.taqwaFirebaseReady` lets the Dart side wait for it (bounded).
// 2. Starts Flutter at the same time, and removes the HTML splash on the
//    app's first frame.
//
// Ref: https://docs.flutter.dev/platform-integration/web/initialization
// =============================================================================

{{flutter_js}}
{{flutter_build_config}}

(function () {
  'use strict';

  var FIREBASE_TIMEOUT_MS = 8000;

  function withTimeout(promise, ms) {
    return Promise.race([
      promise,
      new Promise(function (_, reject) {
        setTimeout(function () { reject(new Error('timeout')); }, ms);
      }),
    ]);
  }

  function loadFirebase() {
    if (!self.TAQWA_FIREBASE_CONFIG) return Promise.resolve(false);
    var base = new URL('vendor/firebase/', document.baseURI).href;
    return withTimeout(
      Promise.all([
        import(base + 'firebase-app.js'),
        import(base + 'firebase-messaging.js'),
      ]),
      FIREBASE_TIMEOUT_MS
    ).then(function (modules) {
      window.firebase_core = modules[0];
      window.firebase_messaging = modules[1];
      return true;
    }).catch(function (error) {
      // Push is optional: the app runs without it.
      console.warn('Taqwa: push notifications unavailable', error);
      return false;
    });
  }

  window.taqwaFirebaseReady = loadFirebase();

  window.addEventListener('flutter-first-frame', function () {
    var splash = document.getElementById('taqwa-splash');
    if (splash) splash.remove();
  }, { once: true });

  _flutter.loader.load();
})();
