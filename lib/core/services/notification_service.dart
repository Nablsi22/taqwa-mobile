import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../network/api_client.dart';
import '../web/web_bridge.dart';

/// Background message handler — must be a top-level function
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('Background notification: ${message.notification?.title}');
}

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  static NotificationService get instance => _instance;
  NotificationService._();

  String? _fcmToken;
  bool _initialized = false;

  String? get fcmToken => _fcmToken;

  /// Firebase may be absent: on the web it is optional (no FIREBASE_WEB_CONFIG
  /// on the server, or the SDK could not load), and the app must work
  /// without push rather than fail at the first FirebaseMessaging call.
  bool get isAvailable => Firebase.apps.isNotEmpty;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// The web push key (Firebase Console → Cloud Messaging → Web Push
  /// certificates), delivered by /firebase-config.js.
  String? get _vapidKey => WebBridge.firebaseConfig()?['vapidKey'];

  /// Web: true when this browser could receive notifications once the user
  /// allows them (on iPhone, only after "Add to Home Screen").
  bool get canAskOnWeb =>
      kIsWeb &&
      isAvailable &&
      _vapidKey != null &&
      WebBridge.supportsPush &&
      WebBridge.notificationPermission == 'default';

  /// Initialize Firebase and set up notification handling.
  ///
  /// Phones ask for permission here. The web never does: Safari only allows
  /// the question as the direct result of a tap, so the web asks from the
  /// «تفعيل الإشعارات» button ([requestWebPermission]) and here only picks
  /// up a permission already given.
  Future<void> initialize() async {
    if (_initialized || !isAvailable) return;

    try {
      if (kIsWeb) {
        if (WebBridge.notificationPermission != 'granted') return;
      } else {
        // Request permission (iOS will show a dialog, Android auto-grants)
        final settings = await _messaging.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );

        debugPrint('Notification permission: ${settings.authorizationStatus}');

        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          debugPrint('User denied notification permission');
          return;
        }
      }

      // Get FCM token
      _fcmToken = await _currentToken();
      debugPrint('FCM token received: ${_fcmToken != null}');

      // Listen for token refresh (a no-op stream on the web)
      _messaging.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        _sendTokenToServer(newToken);
      });

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('Foreground notification: ${message.notification?.title}');
        _showForegroundNotification(message);
      });

      // Handle notification tap when app was in background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('Notification opened: ${message.notification?.title}');
        _handleNotificationTap(message);
      });

      // Check if app was opened from a notification
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleNotificationTap(initialMessage);
      }

      _initialized = true;
      debugPrint('NotificationService initialized successfully');
    } catch (e) {
      debugPrint('NotificationService initialization failed: $e');
    }
  }

  /// Web only, and only from a tap: asks the browser for permission, then
  /// registers this browser with the server. True when notifications are on.
  Future<bool> requestWebPermission() async {
    if (!kIsWeb || !isAvailable || _vapidKey == null) return false;
    try {
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus != AuthorizationStatus.authorized) {
        return false;
      }
      await initialize();
      await registerTokenWithServer();
      return _fcmToken != null;
    } catch (e) {
      debugPrint('Web notification permission failed: $e');
      return false;
    }
  }

  /// The device token. On the web it is fetched only once permission is
  /// granted — getToken() would otherwise pop the permission question itself.
  Future<String?> _currentToken() async {
    if (!kIsWeb) return _messaging.getToken();
    if (WebBridge.notificationPermission != 'granted') return null;
    final vapidKey = _vapidKey;
    if (vapidKey == null) return null;
    return _messaging.getToken(vapidKey: vapidKey);
  }

  /// Register FCM token with the backend after login
  Future<void> registerTokenWithServer() async {
    if (!isAvailable) return;
    try {
      if (_fcmToken == null || _fcmToken!.isEmpty) {
        // Try to get token again
        _fcmToken = await _currentToken();
      }
    } catch (e) {
      debugPrint('FCM token unavailable: $e');
      return;
    }

    if (_fcmToken == null) return;

    await _sendTokenToServer(_fcmToken!);
  }

  /// Send token to backend
  Future<void> _sendTokenToServer(String token) async {
    try {
      await ApiClient.instance.post(
        '/notifications/register-token',
        data: {'token': token},
      );
      debugPrint('FCM token registered with server');
    } catch (e) {
      debugPrint('Failed to register FCM token: $e');
    }
  }

  /// Remove token from server (on logout)
  Future<void> removeTokenFromServer() async {
    try {
      await ApiClient.instance.dio.delete('/notifications/remove-token');
      debugPrint('FCM token removed from server');
    } catch (e) {
      debugPrint('Failed to remove FCM token: $e');
    }
  }

  /// Show a notification banner when app is in foreground
  void _showForegroundNotification(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;

    // Use a global key to show snackbar from anywhere
    if (_scaffoldKey.currentState != null) {
      _scaffoldKey.currentState!.showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.campaign, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        notification.title ?? 'إعلان جديد',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                if (notification.body != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    notification.body!,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          backgroundColor: const Color(0xFF1B4F72),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 5),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
    }
  }

  /// Handle notification tap (navigate to announcements)
  void _handleNotificationTap(RemoteMessage message) {
    // You can navigate to specific screens based on message.data
    debugPrint('Notification tapped: ${message.data}');
  }

  /// Global scaffold key for showing foreground notifications
  static final GlobalKey<ScaffoldMessengerState> _scaffoldKey =
      GlobalKey<ScaffoldMessengerState>();

  static GlobalKey<ScaffoldMessengerState> get scaffoldKey => _scaffoldKey;
}
