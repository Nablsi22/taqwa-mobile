import 'package:flutter/material.dart';
import '../../../supervisor/presentation/screens/supervisor_accounts_screen.dart';
import '../../../supervisor/presentation/screens/supervisor_home_screen.dart';
import '../../../scheduled_notifications/presentation/admin_evening_notifications_screen.dart';
import '../../../../core/theme/taqwa_colors.dart';
import '../../../../core/network/api_client.dart';
import '../../../announcement/presentation/screens/announcement_list_screen.dart';
import '../../../gifts/presentation/screens/admin_gifts_screen.dart';
import '../../../point_rules/presentation/screens/admin_point_rules_screen.dart';
import '../../../azkar/presentation/screens/azkar_home_screen.dart';
import '../../../quran_reader/presentation/screens/quran_surah_list_screen.dart';
import 'admin_students_by_instructor_screen.dart';
import 'admin_instructor_attendance_screen.dart';
import 'admin_leaderboard_screen.dart';
import '../../../auth/presentation/widgets/logout_dialog.dart';
import 'admin_manage_students_screen.dart';
import 'admin_manage_instructors_screen.dart';
import '../../../../core/widgets/taqwa_slogan_banner.dart';
import '../../../../core/widgets/stat_tile.dart';
import '../../../../core/utils/meeting_days.dart';
import '../../../attendance_stats/presentation/attendance_explain.dart';
import '../../../attendance_stats/presentation/attendance_ui.dart' show studentsAr;
import 'admin_credentials_screen.dart';
import '../../../student_hub/presentation/screens/fajr_photos_screen.dart';
import '../../../student_hub/presentation/screens/hub_settings_screen.dart';
import '../../../student_hub/presentation/screens/occasions_screen.dart';
import '../../../terms/presentation/screens/admin_terms_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _totalStudents = 0;
  int _totalInstructors = 0;
  int _studentPresent = 0;
  int _studentAbsent = 0;
  int _instructorPresent = 0;
  int _instructorAbsent = 0;
  bool _isLoading = true;

  // ── Course attendance overview (GET /attendance-stats/overview) ──
  // Absent on servers that predate it; the screen then falls back to the
  // old "today" figures, so a new APK never breaks against an old backend.
  bool _hasOverview = false;
  int _regularStudents = 0;
  int _activeStudents = 0;
  int _studentExcused = 0;
  int _windowWeeks = 4;
  int _regularMaxMissed = 1;

  // The rest of the overview, for the explanation behind each number.
  int _courseStudents = 0;
  int _irregularStudents = 0;
  int _inactiveStudents = 0;
  int _noDataStudents = 0;
  int _frozenStudents = 0;
  int _studentLate = 0;
  int _studentUnmarked = 0;
  int _expectedStudents = 0;
  int _instructorUnrecorded = 0;
  List<String> _halaqasNotRecorded = const [];
  MeetingDays _meetingDays = const MeetingDays();

  /// The day the attendance cards describe: «آخر يوم دوام» from the server,
  /// or null when the figures are for today (older server, or no session
  /// recorded in the course yet).
  String? _sessionDay;

  @override
  void initState() {
    super.initState();
    _loadDashboardStats();
  }

  /// Extracts the roll size from a paginated API envelope.
  ///
  /// `/students` returns at most 50 rows per request by default, so counting
  /// the returned list reports 50 no matter how many students exist. The
  /// server already sends the true unpaginated figure in `meta.total`; this
  /// reads that, and only falls back to the page length for endpoints that
  /// return a bare list with no envelope.
  int _countFrom(dynamic body, List<dynamic> page) {
    if (body is Map) {
      final meta = body['meta'];
      if (meta is Map) {
        final total = meta['total'];
        if (total is num) return total.toInt();
        if (total is String) {
          final parsed = int.tryParse(total);
          if (parsed != null) return parsed;
        }
      }
    }
    return page.length;
  }

  /// Pulls the row list out of either an enveloped (`{ data: [...] }`) or a
  /// bare-list response without assuming which shape arrived.
  List<dynamic> _listFrom(dynamic body) {
    if (body is Map) return body['data'] as List? ?? const [];
    if (body is List) return body;
    return const [];
  }

  static int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static const _weekdaysAr = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// 'YYYY-MM-DD' → «السبت 17/10». Parsed as a calendar day in UTC so no
  /// device time zone can move it.
  static String _dayLabel(String isoDay) {
    final d = DateTime.tryParse('${isoDay}T00:00:00Z');
    if (d == null) return isoDay;
    return '${_weekdaysAr[d.weekday - 1]} ${d.day}/${d.month}';
  }

  /// Regular / active students and the last session day's attendance.
  /// Returns false when the server has no such endpoint yet.
  Future<bool> _loadCourseOverview() async {
    try {
      final res = await ApiClient.instance.get('/attendance-stats/overview');
      final body = res.data;
      if (body is! Map) return false;
      final students = body['students'];
      final last = body['lastSession'];
      final rules = body['rules'];
      if (students is! Map || last is! Map) return false;

      _regularStudents = _asInt(students['regular']);
      _activeStudents = _asInt(students['active']);
      _courseStudents = _asInt(students['total']);
      _irregularStudents = _asInt(students['irregular']);
      _inactiveStudents = _asInt(students['inactive']);
      _noDataStudents = _asInt(students['noData']);
      _frozenStudents = _asInt(students['frozen']);
      final course = body['course'];
      _meetingDays = course is Map ? MeetingDays.fromJson(course['meetingDays']) : const MeetingDays();
      if (rules is Map) {
        final days = _asInt(rules['windowDays']);
        if (days > 0) _windowWeeks = (days / 7).round();
        _regularMaxMissed = _asInt(rules['regularMaxMissed']);
      }

      final day = last['date'];
      _sessionDay = day is String ? day : null;
      _studentPresent = _asInt(last['present']) + _asInt(last['late']);
      _studentLate = _asInt(last['late']);
      _studentExcused = _asInt(last['excused']);
      _studentAbsent = _asInt(last['absent']) + _studentExcused;
      _studentUnmarked = _asInt(last['unmarked']);
      _expectedStudents = _asInt(last['expected']);
      final notRecorded = last['halaqasNotRecorded'];
      _halaqasNotRecorded = notRecorded is List
          ? notRecorded.map((e) => e.toString()).toList(growable: false)
          : const [];
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadDashboardStats() async {
    setState(() => _isLoading = true);
    try {
      // ── Student & Instructor counts ──
      final studentsRes = await ApiClient.instance.get('/students');
      final studentsBody = studentsRes.data;
      final studentsList = _listFrom(studentsBody);
      _totalStudents = _countFrom(studentsBody, studentsList);

      final instructorsRes = await ApiClient.instance.get('/instructors');
      final instructorsBody = instructorsRes.data;
      final instructorsList = _listFrom(instructorsBody);
      _totalInstructors = _countFrom(instructorsBody, instructorsList);

      final today = _isoDay(DateTime.now());

      // ── Student attendance: the last session day of the course ──
      _hasOverview = await _loadCourseOverview();
      if (!_hasOverview) {
        // Older server: today's figures, as before.
        _sessionDay = null;
        _studentExcused = 0;
        _studentLate = 0;
        _studentUnmarked = 0;
        _expectedStudents = 0;
        _halaqasNotRecorded = const [];
        try {
          final statsRes =
              await ApiClient.instance.get('/attendance/stats?date=$today');
          _studentPresent = _asInt(statsRes.data['present']);
          _studentAbsent = _asInt(statsRes.data['absent']);
        } catch (_) {}
      }

      // ── Instructor attendance, for the same day as the student cards ──
      final attendanceDay = _sessionDay ?? today;
      try {
        final instSheetRes = await ApiClient.instance
            .get('/instructor-attendance/sheet?date=$attendanceDay');
        final sheet = instSheetRes.data['sheet'] as List? ?? [];
        _instructorPresent = 0;
        _instructorAbsent = 0;
        _instructorUnrecorded = 0;
        for (final entry in sheet) {
          if (entry['present'] == true) {
            _instructorPresent++;
          } else if (entry['present'] == false) {
            _instructorAbsent++;
          } else {
            _instructorUnrecorded++;
          }
        }
      } catch (_) {}
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F6FA),
        body: RefreshIndicator(
          color: TaqwaColors.domeBlue,
          onRefresh: _loadDashboardStats,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // ═══ APP BAR ═══
              const SliverToBoxAdapter(child: TaqwaSloganBanner()),
              SliverAppBar(
                expandedHeight: 160,
                floating: false,
                pinned: true,
                backgroundColor: TaqwaColors.domeBlue,
                automaticallyImplyLeading: false,
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [TaqwaColors.domeBlue, Color(0xFF154360)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.admin_panel_settings,
                                  color: Colors.white, size: 28),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Text(
                                //   _getGreeting(),
                                //   style: TextStyle(
                                //     fontFamily: 'Cairo',
                                //     fontSize: 13,
                                //     color: Colors.white.withValues(alpha: 0.8),
                                //   ),

                                // ),
                                const Text(
                                  'لوحة تحكم المشرف',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.logout,
                                  color: Colors.white70),
                              onPressed: () => _showLogoutDialog(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ═══ STATS CARDS (6 widgets in 2 rows) ═══
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: _isLoading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                                color: TaqwaColors.domeBlue),
                          ),
                        )
                      : Column(
                          children: [
                            // ── Row 1: Counts ──
                            StatTileGrid(tiles: [
                              StatTile(
                                icon: Icons.people,
                                label: 'الطلاب',
                                value: '$_totalStudents',
                                color: TaqwaColors.skyBlue,
                                explanation: _explainTotalStudents(),
                              ),
                              StatTile(
                                icon: Icons.school,
                                label: 'المعلمون',
                                value: '$_totalInstructors',
                                color: TaqwaColors.islamicGreen,
                                explanation: _explainInstructors(),
                              ),
                            ]),
                            if (_hasOverview) ...[
                              const SizedBox(height: 10),
                              // ── Row 1b: Regular / active students ──
                              StatTileGrid(tiles: [
                                StatTile(
                                  icon: Icons.verified_user_outlined,
                                  label: 'الطلاب الثابتون',
                                  value: '$_regularStudents',
                                  color: const Color(0xFF16A085),
                                  explanation: _explainRegular(),
                                ),
                                StatTile(
                                  icon: Icons.how_to_reg_outlined,
                                  label: 'الطلاب النشِطون',
                                  value: '$_activeStudents',
                                  color: TaqwaColors.domeBlue,
                                  explanation: _explainActive(),
                                ),
                              ]),
                              _buildCaption(
                                  'الثابت: لم يغب أكثر من ${_regularMaxMissed == 1 ? 'مرة واحدة' : '$_regularMaxMissed مرات'} '
                                  'خلال آخر $_windowWeeks أسابيع · '
                                  'النشِط: حضر مرة على الأقل خلال آخر $_windowWeeks أسابيع'),
                            ],
                            const SizedBox(height: 10),
                            _buildCaption(_sessionDay != null
                                ? 'الحضور في آخر يوم دوام: ${_dayLabel(_sessionDay!)}'
                                : _hasOverview
                                    ? 'لم يُسجَّل أي حضور في هذه الدورة بعد'
                                    : 'الحضور اليوم'),
                            // ── Row 2: Student Attendance ──
                            StatTileGrid(tiles: [
                              StatTile(
                                icon: Icons.check_circle_outline,
                                label: 'طلاب حاضرون',
                                value: '$_studentPresent',
                                color: const Color(0xFF27AE60),
                                explanation: _explainStudentsPresent(),
                              ),
                              StatTile(
                                icon: Icons.highlight_off,
                                label: _studentExcused > 0
                                    ? 'طلاب غائبون (منهم $_studentExcused بعذر)'
                                    : 'طلاب غائبون',
                                value: '$_studentAbsent',
                                color: Colors.red.shade600,
                                explanation: _explainStudentsAbsent(),
                              ),
                            ]),
                            const SizedBox(height: 10),
                            // ── Row 3: Instructor Attendance ──
                            StatTileGrid(tiles: [
                              StatTile(
                                icon: Icons.person_pin_circle,
                                label: 'معلمون حاضرون',
                                value: '$_instructorPresent',
                                color: const Color(0xFF2E86C1),
                                explanation: _explainInstructorsPresence(present: true),
                              ),
                              StatTile(
                                icon: Icons.person_off,
                                label: 'معلمون غائبون',
                                value: '$_instructorAbsent',
                                color: const Color(0xFFE74C3C),
                                explanation: _explainInstructorsPresence(present: false),
                              ),
                            ]),
                            _buildCaption('اضغط على أي رقم لمعرفة ما يعنيه وكيف حُسب.'),
                          ],
                        ),
                ),
              ),

              // ═══ إدارة المعلمين ═══
              _sectionHeader('إدارة المعلمين'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      _buildActionCard(
                        icon: Icons.manage_accounts,
                        title: 'إدارة المعلمين',
                        subtitle: 'عرض وتعديل بيانات المعلمين وكلمات المرور',
                        color: TaqwaColors.domeBlue,
                        onTap: () =>
                            _navigate(const AdminManageInstructorsScreen()),
                      ),
                      const SizedBox(height: 10),
                      _buildActionCard(
                        icon: Icons.assignment_turned_in,
                        title: 'حضور المعلمين',
                        subtitle: 'تسجيل وعرض حضور المعلمين',
                        color: const Color(0xFF8E44AD),
                        onTap: () =>
                            _navigate(const AdminInstructorAttendanceScreen()),
                      ),
                      const SizedBox(height: 10),
                      // What the course director sees, so it can be checked
                      // before his account is given the SUPERVISOR role.
                      _buildActionCard(
                        icon: Icons.fact_check_outlined,
                        title: 'لوحة مدير الدورة',
                        subtitle: 'معاينة ما يراه المدير: الأساتذة والحضور والتسميع والنقاط',
                        color: const Color(0xFF1B4F72),
                        onTap: () =>
                            _navigate(const SupervisorHomeScreen(preview: true)),
                      ),
                      const SizedBox(height: 10),
                      // The director's own login: created and managed here,
                      // separate from every أستاذ and admin account.
                      _buildActionCard(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'حساب مدير الدورة',
                        subtitle: 'إنشاء الحساب وتغيير كلمة المرور وإيقافه',
                        color: TaqwaColors.islamicGreen,
                        onTap: () =>
                            _navigate(const SupervisorAccountsScreen()),
                      ),
                      const SizedBox(height: 10),
                      // What the server sends by itself at 9 pm and 11 pm:
                      // see it before it goes, read what went, test a phone.
                      _buildActionCard(
                        icon: Icons.notifications_active_outlined,
                        title: 'الإشعارات المسائية',
                        subtitle: 'تذكير الأساتذة 9 مساءً وملخص المدير 11 مساءً: معاينة وتجربة',
                        color: const Color(0xFFB9770E),
                        onTap: () =>
                            _navigate(const AdminEveningNotificationsScreen()),
                      ),
                    ],
                  ),
                ),
              ),

              // ═══ متابعة الطلاب ═══
              _sectionHeader('متابعة الطلاب'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      _buildActionCard(
                        icon: Icons.people_alt,
                        title: 'إدارة الطلاب',
                        subtitle: 'عرض وتعديل بيانات الطلاب وكلمات المرور',
                        color: const Color(0xFF16A085),
                        onTap: () =>
                            _navigate(const AdminManageStudentsScreen()),
                      ),
                      const SizedBox(height: 10),
                      _buildActionCard(
                        icon: Icons.people_outline,
                        title: 'الطلاب حسب المعلم',
                        subtitle: 'عرض طلاب كل معلم مع الإحصائيات',
                        color: TaqwaColors.skyBlue,
                        onTap: () => _navigate(
                            const AdminStudentsByInstructorScreen()),
                      ),
                      const SizedBox(height: 10),
                      _buildActionCard(
                        icon: Icons.leaderboard,
                        title: 'ترتيب الطلاب',
                        subtitle: 'جميع الطلاب مرتبين حسب النقاط',
                        color: TaqwaColors.minaretGold,
                        onTap: () =>
                            _navigate(const AdminLeaderboardScreen()),
                      ),
                      const SizedBox(height: 10),
                      _buildActionCard(
                        icon: Icons.vpn_key_rounded,
                        title: 'بيانات دخول الطلاب',
                        subtitle: 'إدارة وإرسال بيانات الدخول لأولياء الأمور',
                        color: const Color(0xFF8E44AD),
                        onTap: () =>
                            _navigate(const AdminCredentialsScreen()),
                      ),
                      const SizedBox(height: 10),
                      _buildActionCard(
                        icon: Icons.event_note_rounded,
                        title: 'إدارة الدورات',
                        subtitle:
                            'إنشاء دورة جديدة وتحديد الدورة الحالية وتصفح الدورات السابقة',
                        color: TaqwaColors.islamicGreen,
                        onTap: () => _navigate(const AdminTermsScreen()),
                      ),
                    ],
                  ),
                ),
              ),

              // ═══ النقاط والهدايا ═══
              _sectionHeader('النقاط والهدايا'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildActionCard(
                          icon: Icons.rule,
                          title: 'قواعد النقاط',
                          subtitle: 'إضافة وخصم',
                          color: const Color(0xFFE67E22),
                          onTap: () =>
                              _navigate(const AdminPointRulesScreen()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildActionCard(
                          icon: Icons.card_giftcard,
                          title: 'متجر الهدايا',
                          subtitle: 'إدارة الهدايا',
                          color: const Color(0xFFE74C3C),
                          onTap: () =>
                              _navigate(const AdminGiftsScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ═══ القرآن والأذكار ═══
              _sectionHeader('القرآن والأذكار'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildActionCard(
                          icon: Icons.menu_book,
                          title: 'القرآن الكريم',
                          subtitle: 'تصفح المصحف',
                          color: const Color(0xFF1ABC9C),
                          onTap: () =>
                              _navigate(const QuranSurahListScreen()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildActionCard(
                          icon: Icons.auto_awesome,
                          title: 'الأذكار',
                          subtitle: 'أذكار الصباح والمساء',
                          color: const Color(0xFF3498DB),
                          onTap: () =>
                              _navigate(const AzkarHomeScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _buildActionCard(
                    icon: Icons.calendar_month_rounded,
                    title: 'التقويم ومواقيت الصلاة',
                    subtitle:
                        'بداية الشهر الهجري في سوريا، تعديل المواقيت، ورد المسجد وتحديث التطبيق',
                    color: const Color(0xFF1B4F72),
                    onTap: () => _navigate(const HubSettingsScreen()),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _buildActionCard(
                    icon: Icons.celebration_rounded,
                    title: 'المناسبات والزينة',
                    subtitle:
                        'عبارة وزينة في صفحة الطالب لرمضان والأعياد والمناسبات الخاصة',
                    color: const Color(0xFF9C7A12),
                    onTap: () => _navigate(const OccasionsScreen()),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _buildActionCard(
                    icon: Icons.photo_library_rounded,
                    title: 'صور الفجر',
                    subtitle: 'صور من أجواء الفجر تظهر للطلاب في تبويب «الفجر» لأيام محددة',
                    color: const Color(0xFF1C2D5E),
                    onTap: () => _navigate(const FajrPhotosScreen()),
                  ),
                ),
              ),

              // ═══ الإعلانات ═══
              _sectionHeader('التواصل'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: _buildActionCard(
                    icon: Icons.campaign,
                    title: 'الإعلانات',
                    subtitle: 'إرسال وإدارة الإعلانات',
                    color: const Color(0xFF2980B9),
                    onTap: () =>
                        _navigate(const AnnouncementListScreen()),
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════════

  void _navigate(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // String _getGreeting() {
  //   final hour = DateTime.now().hour;
  //   if (hour < 12) return 'صباح الخير';
  //   if (hour < 17) return 'مساء الخير';
  //   return 'مساء النور';
  // }

  SliverToBoxAdapter _sectionHeader(String title) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        child: Text(title,
            style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: TaqwaColors.domeBlue)),
      ),
    );
  }

  Widget _buildCaption(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(text,
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                color: Colors.grey.shade600)),
      ),
    );
  }

  // ── What each number means (opened by tapping it) ──────────────────────

  /// «السبت 31/10», or «اليوم» on a server without the course overview.
  String get _attendanceDayText =>
      _sessionDay != null ? 'آخر يوم دوام (${_dayLabel(_sessionDay!)})' : 'اليوم';

  StatExplanation _explainTotalStudents() {
    return StatExplanation(
      title: 'الطلاب',
      points: [
        'جميع الطلاب المسجّلين في التطبيق الآن، في كل الحلقات.',
        'يشمل طلاب حلقة «عزل» المتوقفين مؤقتاً'
            '${_frozenStudents > 0 ? ' (${studentsAr(_frozenStudents)})' : ''}، '
            'ولا يشمل الطلاب المحذوفين.',
        if (_hasOverview)
          'المحسوبون في إحصائيات الدورة الحالية (دون «عزل»): ${studentsAr(_courseStudents)}.',
      ],
      actionLabel: 'إدارة الطلاب',
      onAction: () => _navigate(const AdminManageStudentsScreen()),
    );
  }

  StatExplanation _explainInstructors() {
    return StatExplanation(
      title: 'المعلمون',
      points: const [
        'جميع حسابات المعلمين في التطبيق، ولا يشمل الحسابات المحذوفة.',
        'تدخل فيه حلقة «عزل» لأنها مسجّلة في التطبيق حلقةً لها حساب.',
      ],
      actionLabel: 'إدارة المعلمين',
      onAction: () => _navigate(const AdminManageInstructorsScreen()),
    );
  }

  StatExplanation _explainRegular() {
    return StatExplanation(
      title: 'الطلاب الثابتون',
      points: regularRulePoints(windowWeeks: _windowWeeks, maxMissed: _regularMaxMissed),
      note: 'من أصل ${studentsAr(_courseStudents)} في الدورة الحالية، ولا يدخل فيه طلاب «عزل».',
    );
  }

  StatExplanation _explainActive() {
    return StatExplanation(
      title: 'الطلاب النشِطون',
      points: [
        ...activeRulePoints(
          windowWeeks: _windowWeeks,
          requiredDays: _meetingDays.requiredDays,
          optionalDays: _meetingDays.optionalDays,
        ),
        'الثابتون منهم: ${studentsAr(_regularStudents)}، والمتذبذبون: ${studentsAr(_irregularStudents)}.',
        'المنقطعون الآن: ${studentsAr(_inactiveStudents)}.',
        if (_noDataStudents > 0)
          'من لم تسجّل حلقته أي جلسة في هذه المدة لا يُحكم عليه بنشاط ولا انقطاع، وعددهم: ${studentsAr(_noDataStudents)}.',
      ],
      note: 'من أصل ${studentsAr(_courseStudents)} في الدورة الحالية، ولا يدخل فيه طلاب «عزل».',
    );
  }

  StatExplanation _explainStudentsPresent() {
    return StatExplanation(
      title: 'طلاب حاضرون',
      points: [
        'الطلاب الذين سُجّلوا حاضرين في $_attendanceDayText.',
        if (_studentLate > 0)
          'المتأخرون منهم: ${studentsAr(_studentLate)}، والمتأخر يُحسب حاضراً.'
        else
          'المتأخر يُحسب حاضراً.',
        if (_expectedStudents > 0) 'من أصل ${studentsAr(_expectedStudents)} في الدورة يومها.',
        if (_studentUnmarked > 0)
          'من لم تُسجَّل حالته لا يُحسب حاضراً ولا غائباً، وعددهم في ذلك اليوم: ${studentsAr(_studentUnmarked)}.',
        if (_halaqasNotRecorded.isNotEmpty)
          'حلقات لم تسجّل الحضور: ${_halaqasNotRecorded.join('، ')}.',
      ],
      note: _hasOverview
          ? 'آخر يوم دوام: أقرب يوم دوام إلزامي سُجّل فيه حضور، وقد يكون اليوم نفسه.'
          : null,
    );
  }

  StatExplanation _explainStudentsAbsent() {
    final unexcused = _studentAbsent - _studentExcused;
    return StatExplanation(
      title: 'طلاب غائبون',
      points: [
        'الطلاب الذين سُجّلوا غائبين في $_attendanceDayText.',
        if (_studentExcused > 0)
          'دون عذر: ${studentsAr(unexcused)} · بعذر: ${studentsAr(_studentExcused)}.'
        else
          'لا يوجد بينهم غائب بعذر.',
        'الغائب بعذر لا تُخصم منه نقاط، ولا يُعدّ غيابه انقطاعاً.',
        'الطالب الذي لم تُسجَّل حالته لا يُحسب غائباً.',
      ],
    );
  }

  StatExplanation _explainInstructorsPresence({required bool present}) {
    return StatExplanation(
      title: present ? 'معلمون حاضرون' : 'معلمون غائبون',
      points: [
        present
            ? 'المعلمون الذين سُجّل حضورهم إلى المسجد في $_attendanceDayText.'
            : 'المعلمون الذين سُجّل غيابهم عن المسجد في $_attendanceDayText.',
        'هذا حضور المعلم نفسه كما سُجّل في «حضور المعلمين»، وليس تسجيله لحضور طلابه.',
        if (_instructorUnrecorded > 0)
          'من لم يُسجَّل حضوره بعد لا يدخل في أي من العددين، وعددهم: $_instructorUnrecorded.',
      ],
      actionLabel: 'حضور المعلمين',
      onAction: () => _navigate(const AdminInstructorAttendanceScreen()),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: color.withValues(alpha: 0.1),
                  blurRadius: 12,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2C3E50))),
                    Text(subtitle,
                        style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: Colors.grey.shade500)),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios,
                  size: 16, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) => confirmLogout(context);

}