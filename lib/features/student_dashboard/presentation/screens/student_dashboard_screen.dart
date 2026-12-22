import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/quran_metadata.dart';
import '../../../../core/extensions/points_formatting.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/widgets/app_back_guard.dart';
import '../../../../core/widgets/developer_credit.dart';
import '../../../../core/widgets/points_display.dart';
import '../../../announcement/presentation/screens/announcement_list_screen.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/widgets/logout_dialog.dart';
import '../../../azkar/data/azkar_data.dart';
import '../../../azkar/presentation/screens/azkar_home_screen.dart';
import '../../../azkar/presentation/screens/azkar_reader_screen.dart';
import '../../../fajr/presentation/widgets/fajr_history_view.dart';
import '../../../fajr/presentation/widgets/fajr_ui.dart';
import '../../../points/data/points_api.dart';
import '../../../quran_reader/presentation/screens/quran_surah_list_screen.dart';
import '../../../recitation/data/recitation_api.dart';
import '../../../recitation/data/recitation_timeline.dart';
import '../../../recitation/presentation/widgets/course_section_header.dart';
import '../../../student_hub/data/calendar_repository.dart';
import '../../../student_hub/data/dhikr_reporter.dart';
import '../../../student_hub/data/hub_api.dart';
import '../../../student_hub/data/hub_models.dart';
import '../../../student_hub/domain/damascus_clock.dart';
import '../../../student_hub/presentation/screens/daily_quiz_screen.dart';
import '../../../student_hub/presentation/screens/hizb_screen.dart';
import '../../../student_hub/presentation/screens/hub_calendar_screen.dart';
import '../../../student_hub/presentation/screens/tasbih_screen.dart';
import '../../../student_hub/presentation/widgets/brothers_tab.dart';
import '../../../student_hub/presentation/widgets/hub_cards.dart';
import '../../../student_hub/presentation/widgets/fajr_photos.dart';
import '../../../student_hub/presentation/widgets/hub_ui.dart';
import '../../../student_hub/presentation/widgets/occasion_banner.dart';
import '../../../student_hub/presentation/widgets/sky_header.dart';
import 'leaderboard_screen.dart';

/// The student's (parent's) home: four tabs —
///   «يومي»   the mosque's day: sky, Hijri date, prayer times, Ramadan,
///            today's challenge, quiz and tasbih, homework, announcements;
///   «إنجازي» points, rank, memorization maps, recitations, gifts, ranking;
///   «الفجر»  the student's «فرسان الفجر» record;
///   «إخوتي»  who is in the app, greetings, the حلقة, today's Fajr knights.
///
/// It guards «رجوع» itself: from another tab it returns to «يومي» first.
class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen>
    with WidgetsBindingObserver {
  final _pointsApi = PointsApi(ApiClient.instance);
  final _recitationApi = RecitationApi(ApiClient.instance);
  final _hubApi = HubApi();

  bool _isLoading = true;
  String? _error;

  String _studentName = '';
  String? _studentId;
  // Points are stored as Decimal(7,3) on the backend and may arrive
  // as int, double, or String — keep them as `num` in the UI layer
  // and let PointsDisplay/.asPoints handle the formatting.
  num _totalPoints = 0;
  int _studentRank = 0;
  int _totalStudentsCount = 0;
  double _overallPercentage = 0;
  int _totalPagesMemorized = 0;
  int _completedSuras = 0;
  List<Map<String, dynamic>> _suraProgress = [];
  Map<String, dynamic> _homework = {};
  List<Map<String, dynamic>> _announcements = [];
  bool _hasNewAnnouncements = false;
  List<Map<String, dynamic>> _gifts = [];

  /// Every Quran recitation, all courses, current course first.
  List<Map<String, dynamic>> _recitationHistory = [];

  /// The same recitations split by course for «سجل التسميع».
  List<CourseSection> _recitationSections = const [];
  List<Map<String, dynamic>> _pointsLog = [];
  List<Map<String, dynamic>> _leaderboard = [];
  Map<String, int> _attendance = {'present': 0, 'late': 0, 'absent': 0};
  Map<int, double> _suraProgressMap = {};

  // ── Nawawi-40 memorization map (cumulative across terms). Additive:
  //    loaded alongside dashboard data; failure is non-fatal. ──
  HadithProgress _hadithProgress = const HadithProgress.empty();

  final ScrollController _giftsScrollController = ScrollController();
  int _currentGiftIndex = 0;

  // ── «بيت الطالب» ──
  CalendarData? _calendar;
  bool _calendarFailed = false;
  HubHome? _hub;
  int _unreadSalam = 0;
  Timer? _beat;
  String _lastDay = DamascusClock.today();

  int _tab = 0;
  final Set<int> _visited = {0};

  void _startGiftsAutoScroll() {
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 3));
      if (!mounted || _gifts.isEmpty) return false;
      _currentGiftIndex = (_currentGiftIndex + 1) % _gifts.length;
      final offset = _currentGiftIndex * 138.0;
      if (_giftsScrollController.hasClients) {
        _giftsScrollController.animateTo(
          offset.clamp(0.0, _giftsScrollController.position.maxScrollExtent).toDouble(),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOut,
        );
      }
      return true;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _studentName = context.read<AuthProvider>().user?.profile?.fullName ?? '';
    CalendarRepository.instance.cached().then((c) {
      if (mounted && c != null && _calendar == null) setState(() => _calendar = c);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAllData());
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) _startGiftsAutoScroll();
    });
    _startBeat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _beat?.cancel();
    _giftsScrollController.dispose();
    DhikrReporter.instance.flush();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════
  // «في التطبيق الآن» — a heartbeat while the app is open
  // ═══════════════════════════════════════════════════════

  void _startBeat() {
    _beat?.cancel();
    _sendBeat();
    _beat = Timer.periodic(const Duration(seconds: 60), (_) => _sendBeat());
  }

  Future<void> _sendBeat() async {
    try {
      final r = await _hubApi.heartbeat();
      if (mounted) setState(() => _unreadSalam = r.unreadSalam);
    } catch (_) {}
    // A new day while the app stayed open: new times, new challenge.
    final today = DamascusClock.today();
    if (today != _lastDay) {
      _lastDay = today;
      _loadCalendar();
      _loadHub();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startBeat();
      _loadHub();
    } else if (state == AppLifecycleState.paused) {
      _beat?.cancel();
      _beat = null;
      _hubApi.leave();
      DhikrReporter.instance.flush();
    }
  }

  // ═══════════════════════════════════════════════════════
  // DATA LOADING
  // ═══════════════════════════════════════════════════════

  Future<void> _loadAllData() async {
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.user;
    if (user == null || user.profile == null) {
      setState(() {
        _error = 'لا يمكن تحميل البيانات';
        _isLoading = false;
      });
      return;
    }
    _studentId = user.profile!.id;
    _studentName = user.profile!.fullName ?? 'الطالب';
    // The day's hub and the calendar load alongside, without holding the page.
    _loadCalendar();
    _loadHub();
    try {
      await Future.wait([
        _loadPoints(), _loadProgress(), _loadHomework(),
        _loadAnnouncements(), _loadGifts(), _loadRecitationHistory(),
        _loadLeaderboard(), _loadAttendance(), _loadHadithProgress(),
      ]);
      _buildSuraProgressMap();
      if ((_suraProgressMap.isEmpty || _totalPagesMemorized == 0) && _recitationHistory.isNotEmpty) {
        _calculateProgressFromHistory();
      }
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadCalendar() async {
    try {
      final c = await CalendarRepository.instance.refresh();
      if (!mounted) return;
      setState(() {
        _calendar = c;
        _calendarFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _calendarFailed =
          _calendar == null || _calendar!.dayOf(DamascusClock.today()) == null);
    }
  }

  Future<void> _loadHub() async {
    try {
      final h = await _hubApi.home();
      if (!mounted) return;
      setState(() {
        _hub = h;
        _unreadSalam = h.unreadSalam;
      });
    } catch (_) {}
  }

  /// Safely coerces any JSON-parsed numeric value (int, double, String)
  /// into a [num]. Prisma's Decimal columns serialize as String, so we
  /// must parse defensively here.
  num _toNum(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v;
    return num.tryParse(v.toString()) ?? 0;
  }

  Future<void> _loadPoints() async {
    try {
      final res = await _pointsApi.getStudentPoints(_studentId!);
      final logData = res['data'] ?? [];
      if (logData is List) _pointsLog = logData.map((e) => Map<String, dynamic>.from(e)).toList();
      _totalPoints = _toNum(res['totalPoints']);
    } catch (_) {}
  }

  Future<void> _loadProgress() async {
    try {
      final res = await _recitationApi.getStudentProgress(_studentId!);
      _overallPercentage = (res['overallPercentage'] ?? 0).toDouble();
      _totalPagesMemorized = (res['totalPagesMemorized'] ?? 0).round();
      _completedSuras = (res['completedSuras'] ?? 0).round();
      final sp = res['suraProgress'];
      if (sp is List) _suraProgress = sp.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}
  }

  Future<void> _loadHomework() async {
    try { _homework = await _recitationApi.getStudentHomework(_studentId!); } catch (_) {}
  }

  Future<void> _loadAnnouncements() async {
    try {
      final res = await ApiClient.instance.get('/announcements');
      final data = res.data['data'] ?? res.data;
      if (data is List) {
        _announcements = data.map((e) => Map<String, dynamic>.from(e)).toList();
        final now = DateTime.now();
        _hasNewAnnouncements = _announcements.any((a) {
          try { return now.difference(DateTime.parse(a['publishedAt'] ?? a['createdAt'] ?? '')).inHours < 24; } catch (_) { return false; }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadGifts() async {
    try {
      final res = await ApiClient.instance.get('/gifts');
      final data = res.data['data'] ?? res.data;
      if (data is List) _gifts = data.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}
  }

  // Every course, current first. A parent's account cannot list courses, so
  // each earlier course is captioned with its dates.
  Future<void> _loadRecitationHistory() async {
    try {
      final timeline = await _recitationApi.getStudentTimeline(_studentId!);
      _recitationSections = timeline.sections;
      _recitationHistory = timeline.allRecitations;
    } catch (_) {}
  }

  Future<void> _loadHadithProgress() async {
    try {
      _hadithProgress =
          await _recitationApi.getStudentHadithProgress(_studentId!);
    } catch (_) {
      _hadithProgress = const HadithProgress.empty();
    }
  }

  Future<void> _loadLeaderboard() async {
    try {
      _leaderboard = await _pointsApi.getLeaderboard(limit: 100);
      _studentRank = 0;
      for (int i = 0; i < _leaderboard.length; i++) {
        if (_leaderboard[i]['id'] == _studentId || _leaderboard[i]['studentId'] == _studentId) { _studentRank = i + 1; break; }
      }
      _totalStudentsCount = _leaderboard.length;
    } catch (_) {}
  }

  Future<void> _loadAttendance() async {
    try {
      final res = await ApiClient.instance.dio.get('/attendance/student/$_studentId');
      if (res.data['summary'] != null) {
        _attendance = { 'present': res.data['summary']['present'] as int? ?? 0, 'late': res.data['summary']['late'] as int? ?? 0, 'absent': res.data['summary']['absent'] as int? ?? 0 };
      }
    } catch (_) {}
  }

  void _buildSuraProgressMap() {
    _suraProgressMap = {};
    for (final sp in _suraProgress) {
      final num = sp['surahNumber'] ?? sp['suraNumber'] ?? 0;
      final pct = (sp['percentage'] ?? 0).toDouble();
      if (num > 0) _suraProgressMap[num] = pct;
    }
  }

  void _calculateProgressFromHistory() {
    final suraPages = <int, double>{};
    for (final rec in _recitationHistory) {
      final rating = rec['rating'] ?? '';
      if (rating == 'VERY_GOOD' || rating == 'GOOD') {
        final sura = rec['surahNumber'] ?? 0;
        final pages = (rec['pagesRecited'] ?? 0).toDouble();
        if (rec['isCompleteSura'] == true && sura > 0 && sura <= 114) {
          suraPages[sura] = suraList[sura - 1].totalPages.toDouble();
        } else {
          suraPages[sura] = (suraPages[sura] ?? 0) + pages;
        }
      }
    }
    double totalPages = 0;
    _suraProgressMap = {};
    for (final entry in suraPages.entries) {
      if (entry.key > 0 && entry.key <= 114) {
        final maxPages = suraList[entry.key - 1].totalPages.toDouble();
        final capped = entry.value.clamp(0.0, maxPages).toDouble();
        totalPages += capped;
        _suraProgressMap[entry.key] = (capped / maxPages * 100).clamp(0, 100).toDouble();
      }
    }
    _totalPagesMemorized = totalPages.round();
    _overallPercentage = double.parse((_totalPagesMemorized / 604 * 100).toStringAsFixed(1));
    _completedSuras = suraPages.entries.where((e) => e.key > 0 && e.key <= 114 && e.value >= suraList[e.key - 1].totalPages).length;
  }

  // ═══════════════════════════════════════════════════════
  // DATE HELPERS
  // ═══════════════════════════════════════════════════════

  static const _dayNames = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  static const _monthNames = ['', 'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final date = DateTime.parse(dateStr);
      final now = DateTime.now();
      final diff = now.difference(date);
      if (diff.inDays == 0) return 'اليوم';
      if (diff.inDays == 1) return 'أمس';
      if (diff.inDays < 7) return _dayNames[date.weekday - 1];
      return '${date.day} ${_monthNames[date.month]}';
    } catch (_) {
      return '';
    }
  }

  String _formatDateFull(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final date = DateTime.parse(dateStr);
      return '${_dayNames[date.weekday - 1]} ${date.day} ${_monthNames[date.month]}';
    } catch (_) {
      return '';
    }
  }

  // ═══════════════════════════════════════════════════════
  // NAVIGATION
  // ═══════════════════════════════════════════════════════

  void _openTab(int i) {
    setState(() {
      _tab = i;
      _visited.add(i);
    });
  }

  /// «رجوع» on another tab goes back to «يومي» first.
  bool _backToToday() {
    if (_tab == 0) return false;
    setState(() => _tab = 0);
    return true;
  }

  Future<void> _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(text, textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'Cairo')),
      ));
  }

  Future<void> _openCalendar() => _push(HubCalendarScreen(initial: _calendar));

  Future<void> _openTasbih() async {
    await _push(TasbihScreen(initial: _hub?.dhikr));
    _loadHub();
  }

  Future<void> _openQuiz() async {
    await _push(DailyQuizScreen(board: _hub?.quiz));
    _loadHub();
  }

  Future<HubChallenge?> _toggleChallenge(bool done) async {
    try {
      final c = await _hubApi.setChallenge(done);
      if (c != null && mounted) setState(() => _hub = _hub?.copyWith(challenge: c));
      return c;
    } catch (e) {
      if (mounted) _toast(e.toString());
      return null;
    }
  }

  void _challengeAction(String action) {
    switch (action) {
      case 'AZKAR_MORNING':
        _push(AzkarReaderScreen(category: morningAzkar));
      case 'AZKAR_EVENING':
        _push(AzkarReaderScreen(category: eveningAzkar));
      case 'TASBIH':
        _openTasbih();
      case 'QURAN':
        _push(const QuranSurahListScreen());
      case 'HIZB':
        _push(const HizbScreen());
      case 'FAJR':
        _openTab(2);
      case 'FRIENDS':
        _openTab(3);
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadAllData(), _loadCalendar(), _loadHub()]);
  }

  // ═══════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return AppBackGuard(
      onBack: _backToToday,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: HubColors.sand,
          body: _isLoading
              ? _loadingView()
              : _error != null
                  ? _errorView()
                  : IndexedStack(
                      index: _tab,
                      children: [
                        for (var i = 0; i < 4; i++)
                          TickerMode(
                            enabled: i == _tab,
                            child: _visited.contains(i) ? _tabBody(i) : const SizedBox.shrink(),
                          ),
                      ],
                    ),
          bottomNavigationBar: _isLoading || _error != null
              ? null
              : NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: _openTab,
                  backgroundColor: Colors.white,
                  indicatorColor: HubColors.goldSoft,
                  height: 66,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.wb_sunny_outlined),
                      selectedIcon: Icon(Icons.wb_sunny_rounded, color: HubColors.goldDeep),
                      label: 'يومي',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.emoji_events_outlined),
                      selectedIcon: Icon(Icons.emoji_events_rounded, color: HubColors.goldDeep),
                      label: 'إنجازي',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.nightlight_outlined),
                      selectedIcon: Icon(Icons.nightlight_round, color: HubColors.goldDeep),
                      label: 'الفجر',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: _unreadSalam > 0,
                        label: Text('$_unreadSalam'),
                        child: const Icon(Icons.groups_outlined),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: _unreadSalam > 0,
                        label: Text('$_unreadSalam'),
                        child: const Icon(Icons.groups_rounded, color: HubColors.goldDeep),
                      ),
                      label: 'إخوتي',
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _tabBody(int i) {
    switch (i) {
      case 0:
        return _todayTab();
      case 1:
        return _progressTab();
      case 2:
        return _fajrTab();
      default:
        return BrothersTab(
          active: _tab == 3,
          fajrToday: _hub?.fajr,
          onUnreadChanged: (n) {
            if (mounted && n != _unreadSalam) setState(() => _unreadSalam = n);
          },
          footer: const Center(child: DeveloperCredit(padding: EdgeInsets.fromLTRB(24, 20, 24, 20))),
        );
    }
  }

  Widget _loadingView() {
    return Column(
      children: [
        HubSkyHeader(
          name: _studentName,
          calendar: _calendar,
          calendarFailed: false,
        ),
        const Expanded(
          child: Center(child: CircularProgressIndicator(color: HubColors.dome)),
        ),
      ],
    );
  }

  Widget _errorView() {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error!, style: const TextStyle(fontFamily: 'Cairo')),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () {
            setState(() {
              _isLoading = true;
              _error = null;
            });
            _loadAllData();
          },
          child: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
        ),
      ]),
    );
  }

  // ═══════════════════════════════════════════════════════
  // TAB 1 — «يومي»
  // ═══════════════════════════════════════════════════════

  /// «يومي», top to bottom by how often a student needs it:
  ///   the motto, greeting and date (sky) → the next prayer and today's times
  ///   → the six shortcuts → the day's occasion → today's tasks → Ramadan
  ///   → the mosque's activities → announcements.
  Widget _todayTab() {
    final hub = _hub;
    final hasHomework = _homework['homework'] != null;
    final hasTasks = hasHomework || hub?.challenge != null;
    return RefreshIndicator(
      color: HubColors.dome,
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          HubSkyHeader(
            name: _studentName,
            calendar: _calendar,
            calendarFailed: _calendarFailed,
            onLogout: () => confirmLogout(context),
            onRefresh: _refreshAll,
            onOpenCalendar: _openCalendar,
          ),
          // Rides up over the sky's lower edge; the space it leaves behind
          // is the gap above the shortcuts.
          Transform.translate(
            offset: const Offset(0, -_panelOverlap),
            child: Reveal(
              child: PrayerPanel(
                calendar: _calendar,
                failed: _calendarFailed,
                onTap: _openCalendar,
              ),
            ),
          ),
          Reveal(index: 1, child: _quickGrid()),
          if (hub?.occasion != null)
            Reveal(index: 2, child: OccasionBanner(occasion: hub!.occasion!)),
          UpdateBanner(update: hub?.update),
          if (hasTasks) ...[
            const HubSectionTitle('مهامّي اليوم',
                icon: Icons.task_alt_rounded, color: HubColors.goldDeep),
            if (hasHomework) Reveal(index: 3, child: _buildHomeworkCard()),
            if (hub?.challenge != null)
              Reveal(
                index: 3,
                child: ChallengeCard(
                  challenge: hub!.challenge!,
                  onToggle: _toggleChallenge,
                  onAction: _challengeAction,
                ),
              ),
          ],
          Reveal(index: 4, child: RamadanCard(calendar: _calendar)),
          if (hub != null) ...[
            const HubSectionTitle('أنشطة المسجد',
                icon: Icons.local_activity_rounded, color: HubColors.emerald),
            Reveal(index: 5, child: QuizCard(board: hub.quiz, onOpen: _openQuiz)),
            if (hub.dhikr != null)
              Reveal(index: 6, child: DhikrCard(initial: hub.dhikr, onOpen: _openTasbih)),
          ],
          if (_announcements.isNotEmpty) Reveal(index: 7, child: _buildAnnouncementsSection()),
          // The maker's signature, at the very end of the page.
          const Center(child: DeveloperCredit(padding: EdgeInsets.fromLTRB(24, 20, 24, 24))),
        ],
      ),
    );
  }

  /// How far the prayer panel rides up over the sky.
  static const double _panelOverlap = 26;

  Widget _quickGrid() {
    final items = <_QuickItem>[
      _QuickItem(Icons.menu_book_rounded, 'القرآن', HubColors.dome,
          () => _push(const QuranSurahListScreen())),
      _QuickItem(Icons.spa_rounded, 'الأذكار', HubColors.emerald,
          () => _push(const AzkarHomeScreen())),
      _QuickItem(Icons.touch_app_rounded, 'المسبحة', HubColors.sky, _openTasbih),
      _QuickItem(Icons.shield_rounded, 'حزب النووي', HubColors.violet,
          () => _push(const HizbScreen())),
      _QuickItem(Icons.calendar_today_rounded, 'الروزنامة', HubColors.goldDeep, _openCalendar),
      _QuickItem(Icons.campaign_rounded, 'الإعلانات', const Color(0xFFC0392B),
          () => _push(const AnnouncementListScreen()), dot: _hasNewAnnouncements),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.25,
        children: [for (final it in items) _quickTile(it)],
      ),
    );
  }

  Widget _quickTile(_QuickItem it) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: HubColors.line),
          boxShadow: HubColors.shadow(),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: it.onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: it.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(it.icon, color: it.color, size: 22),
                  ),
                  if (it.dot)
                    Positioned(
                      top: -3,
                      left: -3,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                it.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: HubColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // HOMEWORK
  // ═══════════════════════════════════════════════════════

  Widget _buildHomeworkCard() {
    return HubCard(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [HubColors.goldSoft, Colors.white],
      ),
      borderColor: HubColors.gold.withValues(alpha: 0.35),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: HubColors.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.assignment_rounded, size: 18, color: HubColors.goldDeep),
          ),
          const SizedBox(width: 10),
          const Text('الواجب', style: hubTitle),
        ]),
        const SizedBox(height: 10),
        Text('${_homework['homework']}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, height: 1.6, color: HubColors.ink)),
        if (_homework['suraName'] != null) ...[
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.menu_book_rounded, size: 14, color: HubColors.muted),
            const SizedBox(width: 4),
            Flexible(child: Text('${_homework['suraName']}', style: hubMuted, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ],
      ]),
    );
  }

  // ═══════════════════════════════════════════════════════
  // ANNOUNCEMENTS
  // ═══════════════════════════════════════════════════════

  Widget _buildAnnouncementsSection() {
    final latest = _announcements.take(2).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HubSectionTitle(
        'الإعلانات',
        icon: Icons.campaign_rounded,
        color: const Color(0xFFC0392B),
        badge: _hasNewAnnouncements
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(6)),
                child: const Text('جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
              )
            : null,
        action: 'الكل',
        onAction: () => _push(const AnnouncementListScreen()),
      ),
      ...latest.map((a) {
        final title = a['title'] ?? '';
        final body = a['body'] ?? '';
        bool isNew = false;
        try { isNew = DateTime.now().difference(DateTime.parse(a['publishedAt'] ?? a['createdAt'] ?? '')).inHours < 24; } catch (_) {}
        return HubCard(
          color: isNew ? const Color(0xFFF1F8FD) : Colors.white,
          borderColor: isNew ? HubColors.sky.withValues(alpha: 0.25) : HubColors.line,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          onTap: () => _push(const AnnouncementListScreen()),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$title', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: HubColors.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text('$body', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5, color: HubColors.muted, height: 1.5), maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        );
      }),
    ]);
  }

  // ═══════════════════════════════════════════════════════
  // TAB 2 — «إنجازي»
  // ═══════════════════════════════════════════════════════

  Widget _progressTab() {
    return RefreshIndicator(
      color: HubColors.dome,
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _buildProgressHeader(),
          const SizedBox(height: 14),
          Reveal(index: 1, child: _buildAttendanceSummary()),
          Reveal(index: 2, child: _buildQuranMapCard()),
          Reveal(index: 3, child: _buildHadithMapCard()),
          if (_recitationHistory.isNotEmpty) Reveal(index: 4, child: _buildRecitationSection()),
          if (_pointsLog.isNotEmpty) Reveal(index: 5, child: _buildPointsSection()),
          if (_gifts.isNotEmpty) _buildGiftsSlider(),
          _buildLeaderboardPreview(),
          const Center(child: DeveloperCredit(padding: EdgeInsets.fromLTRB(24, 28, 24, 24))),
        ],
      ),
    );
  }

  Widget _buildProgressHeader() {
    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [HubColors.dome, HubColors.domeDeep],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('إنجازي', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white.withValues(alpha: 0.75))),
        Text(_studentName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 14),
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _pointsStatCard(_totalPoints, 'نقطة', const Color(0xFFF2D16B)),
          const SizedBox(width: 8),
          _statCard(Icons.leaderboard_rounded, _studentRank > 0 ? '#$_studentRank' : '-', 'من $_totalStudentsCount', Colors.white),
          const SizedBox(width: 8),
          _statCard(Icons.menu_book_rounded, '$_totalPagesMemorized', 'صفحة', const Color(0xFF6EE7B7)),
        ])),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('نسبة الحفظ', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white70)),
              Flexible(child: Text('$_overallPercentage% • $_completedSuras سورة', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 8),
            SoftProgress(
              value: _overallPercentage / 100,
              color: const Color(0xFF34D399),
              background: Colors.white.withValues(alpha: 0.15),
              height: 10,
            ),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('$_totalPagesMemorized / $totalQuranPages صفحة', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white54), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Flexible(child: Text('$_completedSuras / $totalSuras سورة', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Colors.white54), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// Header stat card dedicated to rendering the student's total points.
  /// Uses [PointsDisplay] to guarantee 2-decimal formatting, tabular
  /// figures, and proper LTR numeric direction inside the RTL header.
  Widget _pointsStatCard(num value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.emoji_events_rounded, color: color, size: 20),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: PointsDisplay(
                value: value,
                size: PointsDisplaySize.medium,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white54),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(IconData icon, String value, String label, Color color) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 20), const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold, color: color))),
        Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.white54), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    ));
  }

  // ═══════════════════════════════════════════════════════
  // ATTENDANCE
  // ═══════════════════════════════════════════════════════

  Widget _buildAttendanceSummary() {
    final total = _attendance['present']! + _attendance['late']! + _attendance['absent']!;
    if (total == 0) return const SizedBox.shrink();
    return HubCard(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: HubColors.dome.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.calendar_today_rounded, size: 17, color: HubColors.dome),
        ),
        const SizedBox(width: 10),
        const Text('الحضور', style: hubTitle),
        const Spacer(),
        _attendBadge('${_attendance['present']}', 'حاضر', HubColors.emerald), const SizedBox(width: 8),
        _attendBadge('${_attendance['late']}', 'متأخر', HubColors.gold), const SizedBox(width: 8),
        _attendBadge('${_attendance['absent']}', 'غائب', HubColors.rose),
      ]),
    );
  }

  Widget _attendBadge(String count, String label, Color color) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 32, height: 32, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.all(2),
            child: Text(count, style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: color)))))),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 9.5, color: HubColors.muted)),
    ]);
  }

  // ═══════════════════════════════════════════════════════
  // QURAN MAP — Compact card + bottom sheet
  // ═══════════════════════════════════════════════════════

  Widget _mapCard({
    required IconData icon,
    required List<Color> colors,
    required String title,
    required List<Widget> stats,
    required VoidCallback onTap,
  }) {
    return HubCard(
      onTap: onTap,
      child: Row(children: [
        Container(
          width: 50, height: 50,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: Colors.white, size: 25),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: hubTitle),
          const SizedBox(height: 3),
          Wrap(spacing: 8, runSpacing: 4, children: stats),
        ])),
        const Icon(Icons.chevron_left_rounded, color: HubColors.muted, size: 24),
      ]),
    );
  }

  Widget _buildQuranMapCard() {
    final completedCount = _suraProgressMap.values.where((p) => p >= 100).length;
    final inProgressCount = _suraProgressMap.values.where((p) => p > 0 && p < 100).length;
    return _mapCard(
      icon: Icons.auto_stories,
      colors: const [HubColors.emerald, Color(0xFF27AE60)],
      title: 'خريطة الحفظ',
      onTap: _showQuranMapSheet,
      stats: [
        _mapMiniStat('✅', '$completedCount مكتملة'),
        _mapMiniStat('⏳', '$inProgressCount جزئي'),
        _mapMiniStat('▫', '${114 - completedCount - inProgressCount} متبقي'),
      ],
    );
  }

  Widget _mapMiniStat(String emoji, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(emoji, style: const TextStyle(fontSize: 10)),
      const SizedBox(width: 3),
      Flexible(child: Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: HubColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);
  }

  Widget _sheetHandle() => Container(
        margin: const EdgeInsets.only(top: 12),
        width: 40,
        height: 4,
        decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
      );

  void _showQuranMapSheet() {
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        decoration: const BoxDecoration(color: HubColors.sand, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Directionality(textDirection: TextDirection.rtl, child: Column(children: [
          _sheetHandle(),
          Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            const Icon(Icons.auto_stories, color: HubColors.dome, size: 22), const SizedBox(width: 8),
            const Text('خريطة الحفظ', style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: HubColors.ink)),
            const Spacer(),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: HubColors.emerald.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
              child: Text('$_completedSuras / $totalSuras', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: HubColors.emerald))),
          ])),
          // Legend
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [
            _legendDot(HubColors.emerald, 'مكتمل'), const SizedBox(width: 12),
            _legendDot(HubColors.emerald.withValues(alpha: 0.3), 'جزئي'), const SizedBox(width: 12),
            _legendDot(Colors.grey.shade200, 'لم يبدأ'),
          ])),
          const SizedBox(height: 12),
          // Full 114 sura grid
          Expanded(child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 16), child: Wrap(
            spacing: 5, runSpacing: 5,
            children: List.generate(114, (index) {
              final sura = suraList[index];
              final pct = _suraProgressMap[sura.number] ?? 0;
              final isComplete = pct >= 100;
              final hasProgress = pct > 0 && pct < 100;
              Color bgColor; Color textColor;
              if (isComplete) { bgColor = HubColors.emerald; textColor = Colors.white; }
              else if (hasProgress) { bgColor = HubColors.emerald.withValues(alpha: 0.15); textColor = HubColors.emerald; }
              else { bgColor = Colors.white; textColor = Colors.grey.shade400; }
              return Container(
                width: 80, padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(10),
                  border: hasProgress ? Border.all(color: HubColors.emerald.withValues(alpha: 0.4)) : (isComplete ? null : Border.all(color: HubColors.line))),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(sura.nameAr, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: textColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (isComplete) Icon(Icons.check_circle, size: 14, color: textColor)
                  else if (hasProgress) Text('${pct.toStringAsFixed(0)}%', style: TextStyle(fontFamily: 'Cairo', fontSize: 9, color: textColor)),
                ]),
              );
            }),
          ))),
          const SizedBox(height: 16),
        ])),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: HubColors.muted)),
    ]);
  }

  // ═══════════════════════════════════════════════════════
  // NAWAWI-40 MAP — compact card + bottom sheet (student view)
  //
  // Mirrors _buildQuranMapCard's look. Cumulative across terms
  // (backed by getStudentHadithProgress). Read-only for the student.
  // ═══════════════════════════════════════════════════════

  Widget _buildHadithMapCard() {
    final count = _hadithProgress.count;
    final total = _hadithProgress.total > 0 ? _hadithProgress.total : 42;
    final remaining = total - count;
    return _mapCard(
      icon: Icons.auto_stories_rounded,
      colors: const [Color(0xFF5B3E96), Color(0xFF8E6CC9)],
      title: 'الأربعين النووية',
      onTap: _showHadithMapSheet,
      stats: [
        _mapMiniStat('✅', '$count محفوظ'),
        _mapMiniStat('▫', '$remaining متبقي'),
      ],
    );
  }

  void _showHadithMapSheet() {
    final total = _hadithProgress.total > 0 ? _hadithProgress.total : 42;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        decoration: const BoxDecoration(
            color: HubColors.sand,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(children: [
            _sheetHandle(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const Icon(Icons.auto_stories_rounded, color: HubColors.violet, size: 22),
                const SizedBox(width: 8),
                const Text('الأربعين النووية',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: HubColors.ink)),
                const Spacer(),
                Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: HubColors.violet.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6)),
                    child: Text('${_hadithProgress.count} / $total',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: HubColors.violet))),
              ]),
            ),
            // Legend
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                _legendDot(HubColors.violet, 'محفوظ'),
                const SizedBox(width: 12),
                _legendDot(Colors.grey.shade200, 'غير محفوظ'),
              ]),
            ),
            const SizedBox(height: 12),
            // 42-hadith grid
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: List.generate(total, (index) {
                    final n = index + 1;
                    final memorized = _hadithProgress.isMemorized(n);
                    return Container(
                      width: 62,
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      decoration: BoxDecoration(
                        color: memorized ? HubColors.violet : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: memorized ? null : Border.all(color: HubColors.line),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('$n',
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: memorized ? Colors.white : Colors.grey.shade500)),
                        const SizedBox(height: 2),
                        Icon(memorized ? Icons.check_circle : Icons.circle_outlined,
                            size: 13,
                            color: memorized ? Colors.white : Colors.grey.shade400),
                      ]),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ]),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // GIFTS SLIDER
  // ═══════════════════════════════════════════════════════

  Widget _buildGiftsSlider() {
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      HubSectionTitle(
        'الهدايا',
        icon: Icons.card_giftcard_rounded,
        color: const Color(0xFFE74C3C),
        badge: Text('رصيدك: ${_totalPoints.asPoints}', style: hubMuted),
      ),
      SizedBox(height: 170, child: ListView.builder(
        controller: _giftsScrollController, scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: _gifts.length,
        itemBuilder: (context, index) {
          final gift = _gifts[index]; final name = gift['name'] ?? ''; final cost = gift['pointsCost'] ?? 0; final imageData = gift['imageData']; final canAfford = _totalPoints >= cost;
          return Container(width: 130, margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: canAfford ? HubColors.emerald.withValues(alpha: 0.35) : HubColors.line)),
            child: Column(children: [
              Expanded(child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(15)), child: _buildGiftImage(imageData))),
              Padding(padding: const EdgeInsets.all(8), child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$name', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: canAfford ? HubColors.emerald.withValues(alpha: 0.1) : Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.star, size: 12, color: canAfford ? HubColors.emerald : Colors.grey), const SizedBox(width: 2),
                    Text('$cost', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: canAfford ? HubColors.emerald : Colors.grey)),
                  ])),
              ])),
            ]));
        },
      )),
    ]));
  }

  Widget _buildGiftImage(dynamic imageData) {
    if (imageData == null || imageData.toString().isEmpty) return Container(color: Colors.grey.shade100, child: const Center(child: Icon(Icons.card_giftcard, size: 32, color: Colors.grey)));
    try {
      return Image.memory(base64Decode(imageData.toString().replaceFirst(RegExp(r'data:image/[^;]+;base64,'), '')), fit: BoxFit.cover, width: double.infinity,
          errorBuilder: (_, _, _) => Container(color: Colors.grey.shade100, child: const Center(child: Icon(Icons.card_giftcard, size: 32, color: Colors.grey))));
    } catch (_) { return Container(color: Colors.grey.shade100, child: const Center(child: Icon(Icons.card_giftcard, size: 32, color: Colors.grey))); }
  }

  // ═══════════════════════════════════════════════════════
  // LEADERBOARD PREVIEW
  // ═══════════════════════════════════════════════════════

  Widget _buildLeaderboardPreview() {
    if (_leaderboard.isEmpty) return const SizedBox.shrink();
    final top5 = _leaderboard.take(5).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HubSectionTitle(
        'ترتيب الطلاب',
        icon: Icons.emoji_events_rounded,
        color: HubColors.goldDeep,
        action: 'عرض الكل',
        onAction: () => _push(LeaderboardScreen(leaderboard: _leaderboard, currentStudentId: _studentId)),
      ),
      HubCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: List.generate(top5.length, (i) {
          final s = top5[i]; final name = s['fullName'] ?? s['name'] ?? 'طالب'; final points = _toNum(s['totalPoints']);
          final isMe = s['id'] == _studentId || s['studentId'] == _studentId;
          return Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: isMe ? HubColors.goldSoft.withValues(alpha: 0.6) : null,
                border: i < top5.length - 1 ? const Border(bottom: BorderSide(color: HubColors.line)) : null),
            child: Row(children: [
              Container(width: 28, height: 28, decoration: BoxDecoration(color: i < 3 ? HubColors.gold.withValues(alpha: 0.15) : Colors.grey.shade100, borderRadius: BorderRadius.circular(9)),
                child: Center(child: Text('${i + 1}', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold, color: i < 3 ? HubColors.goldDeep : Colors.grey.shade600)))),
              const SizedBox(width: 10),
              Expanded(child: Text(isMe ? '$name (أنت)' : '$name', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: isMe ? FontWeight.bold : FontWeight.w500, color: isMe ? HubColors.dome : HubColors.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.star, size: 14, color: HubColors.gold),
                const SizedBox(width: 2),
                PointsDisplay(
                  value: points,
                  size: PointsDisplaySize.small,
                  color: HubColors.goldDeep,
                ),
              ]),
            ]));
        })),
      ),
    ]);
  }

  // ═══════════════════════════════════════════════════════
  // RECITATION (Last 3 + dates + Detail Sheet)
  // ═══════════════════════════════════════════════════════

  Widget _buildRecitationSection() {
    final latest = _recitationHistory.take(3).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HubSectionTitle(
        'آخر التسميع',
        icon: Icons.history_rounded,
        action: _recitationHistory.length > 3 ? 'عرض الكل' : null,
        onAction: _showRecitationSheet,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(children: latest.map((rec) => _recitationRow(rec, showFullDate: false)).toList()),
      ),
    ]);
  }

  Widget _recitationRow(Map<String, dynamic> rec, {bool showFullDate = true}) {
    final suraName = rec['suraName'] ?? getSuraName(rec['surahNumber'] ?? 1);
    final rating = rec['rating'] ?? '';
    final pages = (rec['pagesRecited'] ?? 0).toDouble();
    final dateStr = rec['date'] ?? rec['createdAt'] ?? '';
    final dateLabel = showFullDate ? _formatDateFull(dateStr) : _formatDate(dateStr);

    Color rc; String rl;
    switch (rating) {
      case 'VERY_GOOD': rc = const Color(0xFF1E8449); rl = 'جيد جداً';
      case 'GOOD': rc = const Color(0xFF2E86C1); rl = 'جيد';
      case 'REPEAT': rc = const Color(0xFFD4AC0D); rl = 'إعادة';
      case 'DID_NOT_MEMORIZE': rc = const Color(0xFFE74C3C); rl = 'لم يحفظ';
      case 'MAQRAA': rc = const Color(0xFFD4AC0D); rl = 'مقرأة';
      default: rc = Colors.grey; rl = '$rating';
    }
    return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: HubColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (rating != 'DID_NOT_MEMORIZE') Flexible(child: Text('$suraName', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: HubColors.dome), maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (pages > 0 && rating != 'DID_NOT_MEMORIZE') ...[const SizedBox(width: 6), Text('($pages ص)', style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, color: HubColors.muted))],
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: rc.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
            child: Text(rl, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold, color: rc))),
        ]),
        if (dateLabel.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(children: [
            Icon(Icons.schedule, size: 12, color: Colors.grey.shade400), const SizedBox(width: 4),
            Text(dateLabel, style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.grey.shade500)),
          ]),
        ],
      ]),
    );
  }

  void _showRecitationSheet() {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => Container(height: MediaQuery.of(ctx).size.height * 0.75,
        decoration: const BoxDecoration(color: HubColors.sand, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Directionality(textDirection: TextDirection.rtl, child: Column(children: [
          _sheetHandle(),
          Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            const Icon(Icons.history_rounded, color: HubColors.dome, size: 22), const SizedBox(width: 8),
            const Text('سجل التسميع', style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: HubColors.ink)),
            const Spacer(), Text('${_recitationHistory.length}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, color: HubColors.muted)),
          ])),
          Expanded(child: _buildRecitationSheetList()),
        ]))));
  }

  /// A band per course (current first), then that course's recitations.
  Widget _buildRecitationSheetList() {
    final rows = <Object?>[]; // CourseSection · recitation Map · null = empty course
    for (final section in _recitationSections) {
      if (section.recitations.isEmpty && !section.isCurrent) continue;
      rows.add(section);
      if (section.recitations.isEmpty) {
        rows.add(null);
      } else {
        rows.addAll(section.recitations);
      }
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: rows.length,
      itemBuilder: (_, i) {
        final row = rows[i];
        if (row is CourseSection) {
          return CourseSectionHeader(section: row, isFirst: i == 0, count: row.recitations.length);
        }
        if (row == null) return const EmptyCourseNote();
        return _recitationRow(row as Map<String, dynamic>, showFullDate: true);
      },
    );
  }

  // ═══════════════════════════════════════════════════════
  // POINTS LOG (Last 3 + dates + Detail Sheet)
  // ═══════════════════════════════════════════════════════

  Widget _buildPointsSection() {
    final latest = _pointsLog.take(3).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HubSectionTitle(
        'آخر النقاط',
        icon: Icons.star_rounded,
        color: HubColors.goldDeep,
        action: _pointsLog.length > 3 ? 'عرض الكل' : null,
        onAction: _showPointsSheet,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(children: latest.map((log) => _pointsRow(log, showFullDate: false)).toList()),
      ),
    ]);
  }

  Widget _pointsRow(Map<String, dynamic> log, {bool showFullDate = true}) {
    final amount = _toNum(log['amount']);
    final isPos = amount > 0;
    final desc = log['description'] ?? log['categoryName'] ?? '';
    final dateStr = log['createdAt'] ?? '';
    final dateLabel = showFullDate ? _formatDateFull(dateStr) : _formatDate(dateStr);

    // Formatted amount with sign; always 2 decimals + tabular figures.
    final amountText = '${isPos ? '+' : ''}${amount.asPoints}';

    return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: HubColors.line)),
      child: Row(children: [
        Container(
          width: 48, height: 38,
          decoration: BoxDecoration(
            color: (isPos ? HubColors.emerald : HubColors.rose).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  amountText,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isPos ? HubColors.emerald : HubColors.rose,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$desc', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w500, color: HubColors.ink), maxLines: 2, overflow: TextOverflow.ellipsis),
          if (dateLabel.isNotEmpty) ...[
            const SizedBox(height: 2),
            Row(children: [
              Icon(Icons.schedule, size: 11, color: Colors.grey.shade400), const SizedBox(width: 3),
              Text(dateLabel, style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.grey.shade500)),
            ]),
          ],
        ])),
      ]));
  }

  void _showPointsSheet() {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => Container(height: MediaQuery.of(ctx).size.height * 0.75,
        decoration: const BoxDecoration(color: HubColors.sand, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Directionality(textDirection: TextDirection.rtl, child: Column(children: [
          _sheetHandle(),
          Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            const Icon(Icons.star_rounded, color: HubColors.gold, size: 22), const SizedBox(width: 8),
            const Text('سجل النقاط', style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, color: HubColors.ink)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: HubColors.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.rtl,
                children: [
                  PointsDisplay(
                    value: _totalPoints,
                    size: PointsDisplaySize.small,
                    color: HubColors.goldDeep,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'نقطة',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: HubColors.goldDeep),
                  ),
                ],
              ),
            ),
          ])),
          Expanded(child: ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 16), itemCount: _pointsLog.length,
              itemBuilder: (_, i) => _pointsRow(_pointsLog[i], showFullDate: true))),
        ]))));
  }

  // ═══════════════════════════════════════════════════════
  // TAB 3 — «الفجر»
  // ═══════════════════════════════════════════════════════

  Widget _fajrTab() {
    final id = _studentId;
    if (id == null) return const SizedBox.shrink();
    return Column(
      children: [
        _FajrBanner(calendar: _calendar, today: _hub?.fajr),
        Expanded(
          child: FajrHistoryView(
            studentId: id,
            header: const FajrPhotoCarousel(),
            footer: const Center(child: DeveloperCredit(padding: EdgeInsets.fromLTRB(24, 20, 24, 20))),
          ),
        ),
      ],
    );
  }
}

class _QuickItem {
  const _QuickItem(this.icon, this.label, this.color, this.onTap, {this.dot = false});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool dot;
}

/// The top of «الفجر»: a night sky before dawn, today's knights, and when the
/// next Fajr is.
class _FajrBanner extends StatefulWidget {
  const _FajrBanner({required this.calendar, required this.today});

  final CalendarData? calendar;
  final HubFajrToday? today;

  @override
  State<_FajrBanner> createState() => _FajrBannerState();
}

class _FajrBannerState extends State<_FajrBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Today's Fajr if it is still ahead, else tomorrow's.
  String? _nextFajr() {
    final cal = widget.calendar;
    if (cal == null) return null;
    final now = DamascusClock.now();
    final today = cal.dayOf(DamascusClock.iso(now));
    final m = today?.minutesOf('fajr');
    if (today != null && m != null && now.hour * 60 + now.minute < m) {
      return 'فجر اليوم ${time12(today.prayers['fajr']!)}';
    }
    final tomorrow = cal.dayOf(DamascusClock.iso(
      DamascusClock.parseIso(DamascusClock.iso(now)).add(const Duration(days: 1)),
    ));
    final t = tomorrow?.prayers['fajr'];
    return t == null || t.isEmpty ? null : 'فجر الغد ${time12(t)}';
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.today;
    final next = _nextFajr();
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(
        gradient: FajrColors.sky,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => CustomPaint(painter: FajrSkyPainter(t: _c.value)),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 14, 20, 18),
              child: Row(
                children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) => FajrMedallion(t: _c.value, size: 52),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'فرسان الفجر',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          f == null
                              ? 'سجلّك في صلاة الفجر في المسجد'
                              : f.me == true
                                  ? 'أنت من فرسان فجر اليوم، بارك الله فيك'
                                  : f.count > 0
                                      ? 'صلّى الفجر اليوم في المسجد ${f.count} من الطلاب'
                                      : 'كن من فرسان الفجر غداً إن شاء الله',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            color: FajrColors.goldSoft.withValues(alpha: 0.95),
                          ),
                        ),
                        if (next != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.alarm_rounded, size: 14, color: FajrColors.gold),
                                const SizedBox(width: 4),
                                Text(
                                  next,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: FajrColors.gold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
