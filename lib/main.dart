import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/theme/taqwa_theme.dart';
import 'core/network/api_client.dart';
import 'core/storage/secure_storage_service.dart';
import 'core/widgets/app_back_guard.dart';
import 'core/widgets/system_nav_guard.dart';
import 'core/widgets/taqwa_splash.dart';
import 'core/web/web_app_shell.dart';
import 'core/web/web_bridge.dart';
import 'features/auth/data/repositories/auth_repository.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/terms/presentation/providers/term_provider.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/auth/domain/enums/user_role.dart';
import 'features/admin/presentation/screens/admin_home_screen.dart';
import 'features/student_dashboard/presentation/screens/student_dashboard_screen.dart';
import 'features/instructor_home/presentation/screens/instructor_dashboard_screen.dart';
import 'features/supervisor/presentation/screens/supervisor_home_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/services/notification_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A release build writes nothing to the phone's log: debugPrint calls
  // carry FCM tokens and account details, and the log can be read over USB.
  // (`dart.vm.product` is what kReleaseMode is made of.)
  if (const bool.fromEnvironment('dart.vm.product')) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
  await _initializeFirebase();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  final apiClient = ApiClient.instance;
  final storage = SecureStorageService();
  final authRepository = AuthRepository(
    apiClient: apiClient,
    storage: storage,
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(authRepository: authRepository),
        ),
        // Courses (دورات) are app-wide: the leaderboard, a student's points
        // and the recording screens all have to agree on which course is on
        // screen and which one new records land in.
        ChangeNotifierProvider(create: (_) => TermProvider()),
      ],
      child: const TaqwaApp(),
    ),
  );
}

/// Firebase carries push notifications only, so the app must start without
/// it. Phones: the bundled google-services files. Web: the settings served
/// by /firebase-config.js, and the JS SDK preloaded by web/firebase-init.js
/// (FlutterFire would otherwise inject an inline script, which the page's
/// Content-Security-Policy refuses).
Future<void> _initializeFirebase() async {
  try {
    if (!kIsWeb) {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      return;
    }

    await WebBridge.firebaseReady();
    final config = WebBridge.firebaseConfig();
    if (config == null || !WebBridge.firebaseSdkLoaded) return;

    final apiKey = config['apiKey'];
    final appId = config['appId'];
    final senderId = config['messagingSenderId'];
    final projectId = config['projectId'];
    if (apiKey == null || appId == null || senderId == null || projectId == null) {
      return;
    }
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: senderId,
        projectId: projectId,
        authDomain: config['authDomain'],
        storageBucket: config['storageBucket'],
      ),
    );
  } catch (e) {
    debugPrint('Firebase unavailable — push notifications off: $e');
  }
}

class TaqwaApp extends StatefulWidget {
  const TaqwaApp({super.key});

  @override
  State<TaqwaApp> createState() => _TaqwaAppState();
}

class _TaqwaAppState extends State<TaqwaApp> {
  bool _showSplash = true;

  // Held directly rather than looked up again in dispose(): reading a
  // provider off a defunct element throws, and this widget is torn down with
  // the app.
  AuthProvider? _auth;
  VoidCallback? _authListener;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      context.read<AuthProvider>().tryAutoLogin();
      // Long enough for the opening to play; on the web the HTML splash has
      // already shown it while the app downloaded.
      await Future.delayed(Duration(milliseconds: kIsWeb ? 500 : 2000));
      if (mounted) setState(() => _showSplash = false);
    });
    _loadTermsWhenSignedIn();
  }

  // ═══════════════════════════════════════════════════════════════════
  // COURSES (دورات)
  //
  // The course list needs a token, so it is fetched once sign-in completes
  // and cleared on sign-out — otherwise the next user to sign in on the same
  // device would inherit the previous one's course selection.
  //
  // Only ADMIN and INSTRUCTOR fetch it: GET /terms is closed to students, and
  // their screens never need it — with no `termId` sent, the backend answers
  // with the active course, which is exactly what a student should see.
  // ═══════════════════════════════════════════════════════════════════
  void _loadTermsWhenSignedIn() {
    final auth = context.read<AuthProvider>();
    _auth = auth;

    void sync() {
      // Deferred: AuthProvider may notify mid-build, and TermProvider
      // notifying back from inside that frame would rebuild during layout.
      Future.microtask(() {
        if (!mounted) return;
        final terms = context.read<TermProvider>();
        final user = auth.user;
        if (!auth.isAuthenticated || user == null) {
          terms.reset();
          return;
        }
        if (user.role == UserRole.admin || user.role == UserRole.instructor) {
          terms.load();
        }
      });
    }

    _authListener = sync;
    auth.addListener(sync);
    sync();
  }

  @override
  void dispose() {
    final listener = _authListener;
    if (listener != null) _auth?.removeListener(listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: NotificationService.scaffoldKey,
      title: 'التقوى',
      debugShowCheckedModeBanner: false,
      // Lifts every screen, dialog and bottom sheet above the phone's own
      // navigation bar (Android 15+ draws apps edge to edge).
      // On the web, WebAppShell adds the one-line «install / enable
      // notifications» banner; on phones it is just `child`.
      builder: (context, child) => SystemNavGuard(
        child: WebAppShell(child: child ?? const SizedBox.shrink()),
      ),
      theme: TaqwaTheme.light,
      locale: const Locale('ar'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
      ],
      home: Consumer<AuthProvider>(
        builder: (context, authProvider, _) {
          if (_showSplash ||
              authProvider.status == AuthStatus.initial ||
              authProvider.status == AuthStatus.loading) {
            return const TaqwaSplash();
          }

          if (!authProvider.isAuthenticated) {
            return const LoginScreen();
          }

          // «رجوع» on a home screen stays in the app (AppBackGuard).
          switch (authProvider.user!.role) {
            case UserRole.admin:
              return const AppBackGuard(child: AdminHomeScreen());
            case UserRole.instructor:
              return const AppBackGuard(child: InstructorDashboardScreen());
            case UserRole.student:
              // Guards itself: its tabs come back to «يومي» first.
              return const StudentDashboardScreen();
            case UserRole.supervisor:
              // Guards itself: its tabs come back to «الرئيسية» first.
              return const SupervisorHomeScreen();
          }
        },
      ),
    );
  }
}
