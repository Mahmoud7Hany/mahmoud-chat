// admin_screen.dart — لوحة تحكم شاملة (تصميم فخم بلمسة ذهبية،
// وألوانها بتتبع ثيم التطبيق فاتح/غامق عشان تفضل متناسقة في الوضعين):
// إحصائيات حية بعدّادات متحركة ورسوم بيانية، مساعد ذكي للأدمن يلخّص
// البلاغات والتذاكر ويقترح إجراء، تقويم واحد للرسائل المجدولة
// والصيانة الجاية، لوحة متصدرين، أرشيف/تجميع كامل، بلاغات، سجل
// نشاط، رسائل مجدولة، سبام، صيانة، تخصيص، نسخ احتياطي، دعوات،
// شارات، مزايا، رسائل إجبارية، حظر (مؤقت/دائم/جهاز + قفل الدعم).
//
// ⛔ حماية: الصفحة مخفية تماماً عن المستخدمين العاديين، والدخول
// ليها فقط من حساب أدمن مسجّل أو بكلمة سر الأدمن من شاشة الدخول.
// أي محاولة دخول من حساب غير أدمن بتترفض ("غير مسموح") وبتتسجل
// في سجل النشاط. المشرف بيشوف تبويبات محدودة بس.
// التحديث فوري: أي تغيير هنا بيسمع فوراً عند كل المستخدمين.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../services/firebase_backend.dart';
import '../services/logo_picker.dart';
import '../widgets/app_logo.dart';
import '../widgets/user_avatar.dart';
import '../widgets/feature_request_dialog.dart';
import 'chat_screen.dart';
import 'ticket_details_screen.dart';

/// شاشة لوحة تحكم الأدمن: البوابة الوحيدة لكل أدوات الإدارة.
/// بتعرض الدخلة الفخمة (الداشبورد) الأول، ومنها الأدمن بيفتح أي
/// تبويب — ولو اللي داخل مش أدمن/مشرف بتترفض فوراً وتتسجّل المحاولة.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

// ألوان لوحة الأدمن: داكن فخم + ذهبي.
const _gold = Color(0xFFFFC107);
const _goldLight = Color(0xFFFFD54F);
const _darkBg = Color(0xFF121212);
const _darkCard = Color(0xFF1E1E1E);
const _darkText = Colors.white;
const _darkMuted = Colors.white70;

// ألوان فاتحة لنفس العناصر — لوحة الأدمن بتتبع ثيم التطبيق
// (فاتح/غامق) بدل ما تفضل غامقة على طول، والألوان متناسقة في الوضعين.
const _lightBg = Color(0xFFF4F5F7);
const _lightCard = Colors.white;
const _lightText = Color(0xFF1B1B1B);
const _lightMuted = Colors.black54;

/// هل الثيم الحالي غامق؟ الثيم ماشي ورا store.darkMode.
bool _isDark(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark;

/// ألوان لوحة الأدمن حسب الثيم الحالي — استخدمها بدل الثوابت
/// الغامقة مباشرة، عشان اللوحة تفضل متناسقة في الوضعين.
Color _bgC(BuildContext c) => _isDark(c) ? _darkBg : _lightBg;
Color _cardC(BuildContext c) => _isDark(c) ? _darkCard : _lightCard;
Color _txtC(BuildContext c) => _isDark(c) ? _darkText : _lightText;
Color _mutC(BuildContext c) => _isDark(c) ? _darkMuted : _lightMuted;

/// عدّاد حي متحرك: الرقم بيتحرك من القيمة القديمة للجديدة.
class _AnimatedCounter extends StatelessWidget {
  const _AnimatedCounter({required this.value, this.color = _gold});

  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 800),
      builder: (context, v, _) => Text(
        '$v',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

/// حالة لوحة الأدمن: بتحفظ التبويب المفتوح وهل احنا في الداشبورد
/// ولا جوه قسم، وبتحرس الدخول — أي حد من غير صلاحية بيشوف شاشة
/// «غير مسموح» بدل اللوحة، والمحاولة بتتسجّل مرة واحدة بس.
class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;
  bool _onDashboard = true; // الصفحة الرئيسية للوحة (مجموعات منظمة)
  bool _deniedLogged = false;

  ChatStore get store => widget.store;

  bool get _isMod => store.me.role == UserRole.moderator;

  /// تبويبات اللوحة حسب الدور: المشرف بيشوف 6 تبويبات بس (دعم
  /// وبلاغات وإشعارات ودعوات وأرشيف)، والمالك/الأدمن بيشوفوا كل
  /// الـ 15 تبويب — فالترتيب والعدد هنا بيحددوا مين يقدر يعمل إيه.
  /// كل تبويب بيحتاج أنهو صلاحية عشان يظهر لصاحب تصريح مؤقت.
  /// «نظرة عامة» مش في الخريطة — ظاهرة دايماً (قراءة بس).
  /// «الكلمات والسبام» و«الإعدادات» بيحتاجوا تغيير الإعدادات
  /// (للمالك بس) فمبيظهروش لصاحب تصريح أبداً.
  static const Map<String, String> _grantTabPermissions = {
    'المستخدمون': Permissions.controlUsers,
    'المجموعات': Permissions.controlUsers,
    'التذاكر': Permissions.replyTickets,
    'البلاغات': Permissions.manageReports,
    'الإشعارات': Permissions.broadcast,
    'الأرشيف': Permissions.viewArchive,
    'المزايا': Permissions.manageFeatures,
    'الشارات': Permissions.manageBadges,
    'النقاط والمكافآت': Permissions.manageFeatures,
    'الدعوات': Permissions.manageInvites,
    'المجدولة والصيانة': Permissions.broadcast,
    'الكلمات والسبام': Permissions.changeSettings,
    'النشاط': Permissions.viewArchive,
    'الإعدادات': Permissions.changeSettings,
  };

  List<({String label, IconData icon})> get _tabs {
    if (store.isGrantSession) {
      // جلسة تصريح مؤقت: بس التبويبات اللي صلاحيات التصريح
      // تسمح بيها (+ نظرة عامة دايماً) — والباقي مخفي تماماً.
      const full = [
        (label: 'نظرة عامة', icon: Icons.dashboard),
        (label: 'المستخدمون', icon: Icons.people),
        (label: 'المجموعات', icon: Icons.group),
        (label: 'التذاكر', icon: Icons.support_agent),
        (label: 'البلاغات', icon: Icons.flag),
        (label: 'الإشعارات', icon: Icons.notifications),
        (label: 'الأرشيف', icon: Icons.archive),
        (label: 'المزايا', icon: Icons.lock_open),
        (label: 'الشارات', icon: Icons.emoji_events),
        (label: 'النقاط والمكافآت', icon: Icons.stars),
        (label: 'الدعوات', icon: Icons.mail),
        (label: 'المجدولة والصيانة', icon: Icons.schedule),
        (label: 'الكلمات والسبام', icon: Icons.shield),
        (label: 'النشاط', icon: Icons.history),
        (label: 'الإعدادات', icon: Icons.settings),
      ];
      return full
          .where((t) =>
              t.label == 'نظرة عامة' ||
              store.grantHas(_grantTabPermissions[t.label] ?? ''))
          .toList();
    }
    if (_isMod) {
      // المشرف: التبويبات حسب صلاحياته الفردية بس — مفيش
      // تبويبات شاملة لكل المودريتورز. نظرة عامة والإشعارات
      // ظاهرين دايماً (قراءة)، والباقي بصلاحيته.
      final tabs = <({String label, IconData icon})>[
        (label: 'نظرة عامة', icon: Icons.dashboard),
        (label: 'الإشعارات', icon: Icons.notifications),
      ];
      if (store.hasPerm(Permissions.banUsers) ||
          store.hasPerm(Permissions.muteUsers)) {
        tabs.add((label: 'المستخدمون', icon: Icons.people));
      }
      if (store.hasPerm(Permissions.replyTickets)) {
        tabs.add((label: 'التذاكر', icon: Icons.support_agent));
      }
      if (store.hasPerm(Permissions.manageReports)) {
        tabs.add((label: 'البلاغات', icon: Icons.flag));
      }
      if (store.hasPerm(Permissions.deleteAnyMessage)) {
        tabs.add((label: 'الأرشيف', icon: Icons.archive));
      }
      return tabs;
    }
    final tabs = <({String label, IconData icon})>[
      (label: 'نظرة عامة', icon: Icons.dashboard),
      (label: 'المستخدمون', icon: Icons.people),
      (label: 'المجموعات', icon: Icons.group),
      (label: 'التذاكر', icon: Icons.support_agent),
      (label: 'البلاغات', icon: Icons.flag),
      (label: 'الإشعارات', icon: Icons.notifications),
      (label: 'الأرشيف', icon: Icons.archive),
      (label: 'المزايا', icon: Icons.lock_open),
      (label: 'الشارات', icon: Icons.emoji_events),
      (label: 'النقاط والمكافآت', icon: Icons.stars),
      (label: 'الدعوات', icon: Icons.mail),
      (label: 'المجدولة والصيانة', icon: Icons.schedule),
      (label: 'الكلمات والسبام', icon: Icons.shield),
      (label: 'النشاط', icon: Icons.history),
      (label: 'الإعدادات', icon: Icons.settings),
    ];
    // المالك بس: تبويب الإغلاق الكامل (الأدمن المعيّن مبيشوفوش).
    if (store.me.role == UserRole.superAdmin) {
      tabs.add((label: 'الإغلاق الكامل', icon: Icons.lock));
    }
    return tabs;
  }

  @override
  Widget build(BuildContext context) {
    // ⛔ حماية مزدوجة: لو حد وصل للشاشة دي من غير صلاحية (مثلاً
    // من رابط مباشر)، تترفض فوراً وتتسجل المحاولة.
    if (!store.canAccessAdminPanel) {
      if (!_deniedLogged) {
        _deniedLogged = true;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => store.logUnauthorizedAdminAttempt(),
        );
      }
      return Scaffold(
        backgroundColor: _bgC(context),
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          backgroundColor: _cardC(context),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.no_encryption, size: 80, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'غير مسموح ⛔',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              Text(
                'لوحة التحكم للأدمن والمشرفين بس.',
                style: TextStyle(color: _mutC(context)),
              ),
            ],
          ),
        ),
      );
  }
  final tabs = _tabs;
  // لو التبويب المحفوظ بقى برّه القايمة (مثلاً الدور اتغيّر من أدمن
  // لمشرف فقايمة التبويبات صغرت)، نرجّع لأول تبويب بدل ما نقع برّه النطاق.
  if (_tab >= tabs.length) _tab = 0;
    return Scaffold(
      backgroundColor: _bgC(context),
      appBar: AppBar(
        // في قسم: العنوان اسم القسم + زر رجوع للوحة الرئيسية.
        title: Text(_onDashboard ? 'لوحة التحكم 👑' : tabs[_tab].label),
        backgroundColor: _cardC(context),
        foregroundColor: _gold,
        leading: _onDashboard
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'رجوع للوحة الرئيسية',
                onPressed: () => setState(() => _onDashboard = true),
              ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'خروج من اللوحة',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return _onDashboard
            ? _Dashboard(
                store: store,
                tabs: tabs,
                onOpen: (label) => setState(() {
                  final idx =
                      tabs.indexWhere((t) => t.label == label);
                  if (idx < 0) return;
                  _tab = idx;
                  _onDashboard = false;
                }),
              )
            : _buildTab(tabs[_tab].label);
        },
      ),
    );
  }

  /// بيفتح التبويب اللي اسمه `label` ويرجّع الويدجت بتاعه — المطابقة
  /// بالاسم العربي نفسه اللي في `_tabs`، فأي تغيير في اسم تبويب
  /// لازم يتغيّر هنا كمان وإلا التبويب هيفتح شاشة فاضية.
  Widget _buildTab(String label) {
    switch (label) {
      case 'نظرة عامة':
        return _OverviewTab(store: store);
      case 'المستخدمون':
        return _UsersTab(store: store);
      case 'المجموعات':
        return _GroupsTab(store: store);
      case 'التذاكر':
        return _TicketsTab(store: store);
      case 'البلاغات':
        return _ReportsTab(store: store);
      case 'الإشعارات':
        return _NotificationsTab(store: store);
      case 'الأرشيف':
        return _ArchiveTab(store: store);
      case 'المزايا':
        return _FeaturesTab(store: store);
      case 'الشارات':
        return _BadgesTab(store: store);
      case 'النقاط والمكافآت':
        return _PointsRewardsTab(store: store);
      case 'الدعوات':
        return _InvitesTab(store: store);
      case 'المجدولة والصيانة':
        return _ScheduleTab(store: store);
      case 'الكلمات والسبام':
        return _WordsTab(store: store);
      case 'النشاط':
        return _ActivityTab(store: store);
      case 'الإعدادات':
        return _SettingsTab(store: store);
      case 'الإغلاق الكامل':
        return _LockdownTab(store: store);
      default:
        return const SizedBox.shrink();
    }
  }
}

/// الصفحة الرئيسية للوحة: إحصائيات سريعة فوق، وبعدين الأقسام
/// متقسمة مجموعات منظمة (ناس/دعم/تحكم/نظام) — كل قسم كارت كبير
/// بأيقونة وملاحظة حية (تذاكر مفتوحة، بلاغات معلّقة...).
/// الضغطة على الكارت بتفتح القسم، وزر الرجوع بيرجّع للوحة.
// ================= لوحة التحكم الرئيسية (دخلة فخمة) =================
// تصميم زي لوحات تحكم التطبيقات المشهورة: هيدر ترحيبي فخم بصورة
// المالك وإطاره الذهبي وحالة النظام، بطاقات إحصائيات ملوّنة قابلة
// للضغط، قسم "محتاج انتباهك"، إجراءات سريعة، آخر النشاط، وبعدين
// الأقسام متقسمة مجموعات في صفوف نظيفة زي قوائم الإعدادات.
class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.store,
    required this.tabs,
    required this.onOpen,
  });

  final ChatStore store;
  final List<({String label, IconData icon})> tabs;
  final void Function(String label) onOpen;

  /// هل القسم ده ظاهر للدور الحالي؟ (المشرف قايمته أقصر، فبعض
  /// الأقسام مش موجودة أصلاً — بنخفي كروتها من الداشبورد).
  bool _hasTab(String label) => tabs.any((t) => t.label == label);

  /// أيقونة القسم من قايمة التبويبات — لازم القسم يكون موجود
  /// (اتأكد بـ `_hasTab` الأول) وإلا هترمي استثناء.
  IconData _iconFor(String label) =>
      tabs.firstWhere((t) => t.label == label).icon;

  /// لون مميز لكل قسم (زي التطبيقات المشهورة: كل قسم ليه لونه).
  Color _colorFor(String label) {
    switch (label) {
      case 'المستخدمون':
        return const Color(0xFF42A5F5);
      case 'المجموعات':
        return const Color(0xFF26A69A);
      case 'التذاكر':
        return const Color(0xFFFF9800);
      case 'البلاغات':
        return const Color(0xFFEF5350);
      case 'الإشعارات':
        return _gold;
      case 'المزايا':
        return const Color(0xFFAB47BC);
      case 'الشارات':
        return const Color(0xFFFFCA28);
      case 'الدعوات':
        return const Color(0xFFEC407A);
      case 'المجدولة والصيانة':
        return const Color(0xFF5C6BC0);
      case 'الكلمات والسبام':
        return const Color(0xFF66BB6A);
      case 'النشاط':
        return const Color(0xFF26C6DA);
      case 'الإعدادات':
        return const Color(0xFF90A4AE);
      case 'الإغلاق الكامل':
        return const Color(0xFF5E35B1);
      default:
        return _gold;
    }
  }

  /// ملاحظة حية تحت اسم القسم (أرقام محتاجة انتباه).
  String? _noteFor(String label) {
    if (label == 'الإغلاق الكامل') {
      final on = store.lockdownState?.enabled == true;
      return on ? 'مغلق 🔒 — المستخدمين برّه' : 'مفتوح ✅';
    }
    switch (label) {
      case 'التذاكر':
        final open = store.tickets
            .where((t) =>
                t.status != TicketStatus.resolved &&
                t.status != TicketStatus.closed)
            .length;
        return open > 0 ? '$open مفتوحة ⏳' : 'مفيش مفتوحة ✅';
      case 'البلاغات':
        final pending =
            store.reports.where((r) => r.status == 'pending').length;
        return pending > 0 ? '$pending معلّقة ⚠️' : 'مفيش معلّقة ✅';
      case 'الإشعارات':
        final n = store.unreadNotifications;
        return n > 0 ? '$n غير مقروءة 🔔' : 'كلها مقروءة ✅';
      case 'الدعوات':
        final valid = store.inviteCodes
            .where((c) =>
                c.isActive &&
                (c.expiresAt == null || c.expiresAt!.isAfter(DateTime.now())) &&
                c.usesCount < c.maxUses)
            .length;
        return '$valid كود صالح ✉️';
      case 'المزايا':
        final pending =
            store.featureRequests.where((r) => r.status == 'pending').length;
        return pending > 0 ? '$pending طلب معلّق 📥' : 'مفيش طلبات ✅';
      case 'النقاط والمكافآت':
        final active = store.rewards.where((r) => r.isActive).length;
        return '$active مكافأة متاحة 🎁';
      case 'المستخدمون':
        return '${store.totalUsers} مستخدم 👥';
      default:
        return null;
    }
  }

  /// التاريخ بالعربي: "الجمعة 28 نوفمبر 2026".
  /// القايمتين مترتبين على ترتيب Dart: `weekday` بيبدأ من 1 =
  /// الاثنين، و`month` بيبدأ من 1 = يناير — فالناقص 1 هنا مقصود.
  String _arabicDate(DateTime d) {
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]} ${d.year}';
  }

  /// لقب الدور اللي داخل اللوحة.
  String _roleLabel() {
    switch (store.me.role) {
      case UserRole.superAdmin:
        return '👑 مالك التطبيق';
      case UserRole.admin:
        return '🛡️ أدمن';
      case UserRole.moderator:
        return '⭐ مشرف';
      default:
        return 'مستخدم';
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = adminDashboardGroups(tabs.map((t) => t.label).toList());
    final openTickets = store.tickets
        .where((t) =>
            t.status != TicketStatus.resolved &&
            t.status != TicketStatus.closed)
        .length;
    final pendingReports =
        store.reports.where((r) => r.status == 'pending').length;
    final pendingFeatures =
        store.featureRequests.where((r) => r.status == 'pending').length;
    final onlineCount = store.users.where((u) => u.isOnline).length;
    final recentActivity = store.activityLog.take(5).toList();
    // على الشاشات الواسعة (ديسكتوب) المحتوى بيتوسط بعرض أقصى 720 —
    // عشان بطاقات الإحصائيات ما تبقاش مربعات كبيرة فاضية.
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _heroHeader(context),
              _grantBanner(context),
          const SizedBox(height: 12),
          _statCards(context, onlineCount, openTickets, pendingReports),
          _attentionCard(context, openTickets, pendingReports, pendingFeatures),
          _quickActions(context),
          if (recentActivity.isNotEmpty)
            _recentActivityCard(context, recentActivity),
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                group.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: _gold,
                ),
              ),
            ),
            _GroupCard(
              children: [
                for (int i = 0; i < group.labels.length; i++) ...[
                  _SectionRow(
                    icon: _iconFor(group.labels[i]),
                    color: _colorFor(group.labels[i]),
                    label: group.labels[i],
                    note: _noteFor(group.labels[i]),
                    onTap: () => onOpen(group.labels[i]),
                  ),
                  if (i != group.labels.length - 1)
                    const Divider(
                      height: 1,
                      indent: 56,
                      color: Colors.white12,
                    ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  /// الهيدر الفخم: صورة المالك بإطاره الذهبي + ترحيب + لقب + تاريخ
  /// + حالة النظام (شغال / صيانة).

  /// بانر جلسة التصريح المؤقت: بيظهر لصاحب التصريح بس،
  /// وبيوضّح إن صلاحياته محدودة + فاضل له قد إيه + زرار إنهاء الدخول.
  Widget _grantBanner(BuildContext context) {
    final grant = store.activeGrant;
    if (grant == null) return const SizedBox.shrink();
    final uses = grant.maxUses == 0
        ? 'مرات غير محدودة'
        : 'الاستخدام ${grant.usesCount}/${grant.maxUses}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withOpacity(0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _gold, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.key, color: _gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'دخول مؤقت بتصريح 🔑',
                    style: TextStyle(
                        color: _txtC(context),
                        fontWeight: FontWeight.bold,
                        fontSize: 15),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await store.endGrantSession();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text('إنهاء الدخول 🚪'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'صلاحياتك محدودة حسب التصريح — التبويبات المقفولة مش ظاهرة أصلاً. $uses • الصلاحية: ${grant.validityLabel}',
              style: TextStyle(color: _mutC(context), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroHeader(BuildContext context) {
    final me = store.me;
    final maintenance = store.maintenanceMode;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF3A2E12), Color(0xFF1E1E1E)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        border: Border.all(color: _gold.withOpacity(0.5)),
        boxShadow: [
          BoxShadow(
            color: _gold.withOpacity(0.15),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                user: me,
                radius: 30,
                messageCount: store.messageCountByUser[me.id] ?? 0,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أهلاً يا ${me.name} 👋',
                      style: const TextStyle(
                        // الهيرو خلفيته داكنة دايماً — النص أبيض ثابت
                        // في الثيم الفاتح والداكن (قبل كده كان لون
                        // الثيم الداكن على خلفية داكنة فمش باين).
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _gold,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _roleLabel(),
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _arabicDate(DateTime.now()),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: maintenance ? Colors.orange : Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  maintenance
                      ? 'وضع الصيانة شغال 🔧'
                      : 'النظام شغال ✅ • كل حاجة تمام',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// بطاقات إحصائيات ملوّنة (2×2) — الضغط عليها بيفتح القسم بتاعها.
  Widget _statCards(BuildContext context, int onlineCount, int openTickets, int pendingReports) {
    final stats = <({
      Color color,
      IconData icon,
      String label,
      String subtitle,
      int value,
      String tab,
    })>[
      (
        color: const Color(0xFF42A5F5),
        icon: Icons.people,
        label: 'المستخدمون',
        subtitle: '$onlineCount متصل الآن 🟢',
        value: store.totalUsers,
        tab: 'المستخدمون',
      ),
      (
        color: const Color(0xFFFF9800),
        icon: Icons.support_agent,
        label: 'تذاكر مفتوحة',
        subtitle: 'بانتظار الرد ⏳',
        value: openTickets,
        tab: 'التذاكر',
      ),
      (
        color: const Color(0xFFEF5350),
        icon: Icons.flag,
        label: 'بلاغات معلّقة',
        subtitle: 'محتاجة مراجعة ⚠️',
        value: pendingReports,
        tab: 'البلاغات',
      ),
      (
        color: _gold,
        icon: Icons.notifications,
        label: 'إشعارات غير مقروءة',
        subtitle: 'عندك 🔔',
        value: store.unreadNotifications,
        tab: 'الإشعارات',
      ),
    ].where((s) => _hasTab(s.tab)).toList();
    if (stats.isEmpty) return const SizedBox.shrink();
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.7,
      children: [for (final s in stats) _statCard(context, s)],
    );
  }

  /// كارت إحصائية واحد في الداشبورد: الرقم المتحرك + الاسم + وصف
  /// قصير، والضغطة عليه بتفتح التبويب المقابل (`s.tab`).
  Widget _statCard(
    BuildContext context,
    ({Color color, IconData icon, String label, String subtitle, int value, String tab}) s,
  ) {
    return InkWell(
      onTap: () => onOpen(s.tab),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: _cardC(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: s.color.withOpacity(0.4)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: s.color.withOpacity(0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(s.icon, size: 18, color: s.color),
                ),
                const Spacer(),
                _AnimatedCounter(value: s.value, color: s.color),
              ],
            ),
            const Spacer(),
            Text(
              s.label,
              style: TextStyle(
                color: _txtC(context),
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            Text(
              s.subtitle,
              style: TextStyle(color: _mutC(context), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  /// قسم "محتاج انتباهك": التذاكر والبلاغات وطلبات المزايا المعلّقة.
  Widget _attentionCard(
    BuildContext context,
    int openTickets,
    int pendingReports,
    int pendingFeatures,
  ) {
    final items = <({
      String label,
      int count,
      IconData icon,
      Color color,
      String tab,
    })>[
      if (openTickets > 0)
        (
          label: 'تذاكر دعم مفتوحة',
          count: openTickets,
          icon: Icons.support_agent,
          color: const Color(0xFFFF9800),
          tab: 'التذاكر',
        ),
      if (pendingReports > 0)
        (
          label: 'بلاغات معلّقة',
          count: pendingReports,
          icon: Icons.flag,
          color: const Color(0xFFEF5350),
          tab: 'البلاغات',
        ),
      if (pendingFeatures > 0)
        (
          label: 'طلبات تفعيل مزايا',
          count: pendingFeatures,
          icon: Icons.lock_open,
          color: const Color(0xFFAB47BC),
          tab: 'المزايا',
        ),
    ].where((i) => _hasTab(i.tab)).toList();
    return _DarkCard(
      title: '⚠️ محتاج انتباهك',
      child: items.isEmpty
          ? Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'كل حاجة تمام ✅ مفيش حاجة مستنية ردك',
                    style: TextStyle(color: _txtC(context), fontSize: 13),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                for (final item in items)
                  InkWell(
                    onTap: () => onOpen(item.tab),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(item.icon, size: 18, color: item.color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.label,
                              style: TextStyle(
                                color: _txtC(context),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: item.color.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${item.count}',
                              style: TextStyle(
                                color: item.color,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_left,
                            color: _mutC(context),
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  /// إجراءات سريعة: أهم الحاجات اللي الأدمن بيعملها كل يوم.
  Widget _quickActions(BuildContext context) {
    final actions = <({String label, IconData icon, String tab})>[
      (label: 'إشعار جديد 📣', icon: Icons.notifications, tab: 'الإشعارات'),
      (label: 'كود دعوة ✉️', icon: Icons.mail, tab: 'الدعوات'),
      (label: 'شارة جديدة 🏅', icon: Icons.emoji_events, tab: 'الشارات'),
      (label: 'رسالة مجدولة 📅', icon: Icons.schedule, tab: 'المجدولة والصيانة'),
    ].where((a) => _hasTab(a.tab)).toList();
    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text(
            '⚡ إجراءات سريعة',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: _gold,
            ),
          ),
        ),
        // Wrap بدل ListView أفقي — كل الإجراءات باينة على
        // الموبايل من غير ما يتقص آخرها برّه الشاشة.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in actions)
                ActionChip(
                  avatar: Icon(a.icon, size: 16, color: _gold),
                  label: Text(
                    a.label,
                    style: TextStyle(color: _txtC(context)),
                  ),
                  backgroundColor: _cardC(context),
                  side: BorderSide(color: _gold.withOpacity(0.4)),
                  onPressed: () => onOpen(a.tab),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// آخر 5 حاجات حصلت في سجل النشاط.
  Widget _recentActivityCard(BuildContext context, List<ActivityLogEntry> entries) {
    return _DarkCard(
      title: '🕒 آخر النشاط',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(Icons.circle, size: 8, color: _gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${e.actorName}: ${e.action} — ${e.details}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: _txtC(context), fontSize: 13),
                    ),
                  ),
                  AppTheme.timeText(
                    '${e.time.hour.toString().padLeft(2, '0')}:${e.time.minute.toString().padLeft(2, '0')}',
                    fontSize: 11,
                    color: _mutC(context),
                  ),
                ],
              ),
            ),
          if (_hasTab('النشاط'))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => onOpen('النشاط'),
                child: const Text(
                  'عرض سجل النشاط كامل ←',
                  style: TextStyle(color: _gold),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة مجموعة أقسام في لوحة الأدمن الرئيسية.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: _cardC(context),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: _gold.withOpacity(0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: children),
      ),
    );
  }
}

/// صف قسم واحد في لوحة الأدمن الرئيسية (أيقونة ملوّنة + اسم + ملاحظة).
class _SectionRow extends StatelessWidget {
  const _SectionRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.note,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String? note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: _txtC(context),
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      style: TextStyle(color: color, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_left, color: _mutC(context), size: 20),
          ],
        ),
      ),
    );
  }
}

/// بطاقة داكنة بعنوان ذهبي.
class _DarkCard extends StatelessWidget {
  const _DarkCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: _cardC(context),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _gold,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

// ================= نظرة عامة =================

/// تبويب «نظرة عامة»: عدّادات حية + رسم بياني لرسايل آخر 7 أيام +
/// المساعد الذكي + لوحة المتصدرين (أكتر المستخدمين نشاطاً وأكتر
/// المشرفين حلاً للتذاكر) + التقويم — صورة سريعة لحالة التطبيق كله.
class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final week = messagesLast7Days(store.conversations);
    // `maxDay` بيبدأ من 1 مش من 0 عشان القسمة اللي بتحسب ارتفاع
    // العمود ما تقعش في قسمة على صفر لو مفيش رسايل خالص في الأسبوع.
    final maxDay = week.map((e) => e.value).fold(1, (a, b) => b > a ? b : a);
    final counts = countMessagesPerUser(store.conversations);
    final topUsers = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topMods = store.users
        .where((u) => u.role == UserRole.moderator)
        .map((u) => (
              user: u,
              resolved: store.tickets
                  .where((t) =>
                      t.assignedToId == u.id &&
                      (t.status == TicketStatus.resolved ||
                          t.status == TicketStatus.closed))
                  .length,
            ))
        .toList()
      ..sort((a, b) => b.resolved.compareTo(a.resolved));
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        // عدّادات حية متحركة.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _stat(context, '👥 المستخدمون', store.totalUsers),
              _stat(context, '🟢 النشطون', store.activeUsers),
              _stat(context, '🚫 المحظورون', store.bannedUsers),
              _stat(context, '💬 رسائل اليوم', store.todayMessages),
              _stat(context, '📨 كل الرسائل', store.totalMessages),
              _stat(context, '🎫 تذاكر مفتوحة', store.openTickets),
              _stat(context, '✅ تذاكر مغلقة', store.closedTickets),
              _stat(context, '🚩 بلاغات معلّقة', store.pendingReports),
            ],
          ),
        ),
        // رسائل آخر 7 أيام (رسم بياني بسيط).
        _DarkCard(
          title: '📊 رسائل آخر 7 أيام',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: week.map((day) {
              final h = 8 + (day.value / maxDay * 72);
              return Expanded(
                child: Column(
                  children: [
                    Text('${day.value}',
                        style: TextStyle(color: _txtC(context), fontSize: 11)),
                    const SizedBox(height: 4),
                    Container(
                      height: h,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: _gold,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${day.key.day}/${day.key.month}',
                        style:
                            TextStyle(color: _mutC(context), fontSize: 10)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        // المساعد الذكي للأدمن.
        _AdminAssistantCard(store: store),
        // لوحة المتصدرين.
        _DarkCard(
          title: '🏆 المتصدرون — أكثر المستخدمين نشاطاً',
          child: Column(
            children: topUsers.take(5).map((e) {
              final top = topUsers.isEmpty ? 1 : topUsers.first.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(
                        store.userName(e.key),
                        style: TextStyle(color: _txtC(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: top == 0 ? 0 : e.value / top,
                        backgroundColor: Colors.white12,
                        color: _gold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${e.value}', style: const TextStyle(color: _gold)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        if (topMods.isNotEmpty)
          _DarkCard(
            title: '🎖️ أكثر المشرفين حلاً للتذاكر',
            child: Column(
              children: topMods.take(5).map((e) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: _gold,
                    child: Icon(Icons.support_agent, color: Colors.black),
                  ),
                  title: Text(e.user.name,
                      style: TextStyle(color: _txtC(context))),
                  trailing: Text('${e.resolved} تذكرة',
                      style: const TextStyle(color: _gold)),
                );
              }).toList(),
            ),
          ),
        // تقويم واحد: المجدولة + الصيانة الجاية.
        _CalendarCard(store: store),
      ],
    );
  }

  /// بطاقة عدّاد واحدة في تبويب «نظرة عامة»: الرقم المتحرك فوق
  /// والاسم تحت — زي `_statCard` بس من غير ضغطة ولا أيقونة.
  Widget _stat(BuildContext context, String label, int value) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardC(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _gold.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AnimatedCounter(value: value),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: _mutC(context), fontSize: 12)),
        ],
      ),
    );
  }
}

/// المساعد الذكي للأدمن: يلخّص البلاغات والتذاكر ويقترح إجراء.
class _AdminAssistantCard extends StatelessWidget {
  const _AdminAssistantCard({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    // تجميع البلاغات المعلّقة حسب الشخص المُبلَّغ عنه.
    final byTarget = <String, int>{};
    for (final r in store.reports.where((r) => r.status == 'pending')) {
      byTarget[r.targetUserId] = (byTarget[r.targetUserId] ?? 0) + 1;
    }
    final topReported = byTarget.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final openTickets =
        store.tickets.where((t) => t.status != TicketStatus.closed).length;
    final waiting = store.tickets
        .where((t) => t.status == TicketStatus.waitingAdmin)
        .length;
    return _DarkCard(
      title: '🤖 المساعد الذكي للأدمن',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• فيه $openTickets تذكرة مفتوحة ($waiting بانتظار الأدمن).\n'
            '• فيه ${store.pendingReports} بلاغ معلّق مستني مراجعة.',
            style: TextStyle(color: _txtC(context)),
          ),
          if (topReported.isNotEmpty && topReported.first.value >= 3) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⚠️ ${topReported.first.value} بلاغات على نفس الشخص: '
                    '${store.userName(topReported.first.key)} — تحب تحظره؟',
                    style: TextStyle(color: _txtC(context)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: () async {
                          await store.banUser(
                            topReported.first.key,
                            reason:
                                'بلاغات متكررة (${topReported.first.value})',
                          );
                        },
                        icon: const Icon(Icons.block),
                        label: const Text('حظر المستخدم'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          await store.banFromGlobal(topReported.first.key);
                        },
                        child: Text(
                          'حظر من العالمي بس',
                          style: TextStyle(color: _txtC(context)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else if (topReported.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '• أكتر شخص متبلَّغ عنه: ${store.userName(topReported.first.key)} '
              '(${topReported.first.value} بلاغات) — لسه تحت حد الاقتراح (3).',
              style: TextStyle(color: _mutC(context)),
            ),
          ],
          if (waiting > 0) ...[
            const SizedBox(height: 8),
            Text(
              '💡 اقتراح: فيه $waiting تذكرة بانتظار الأدمن — رد عليها من تبويب التذاكر.',
              style: const TextStyle(color: _goldLight),
            ),
          ],
        ],
      ),
    );
  }
}

/// تقويم واحد: الرسائل المجدولة + الصيانة الجاية مرتبين بالتاريخ.
class _CalendarCard extends StatelessWidget {
  const _CalendarCard({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final items = <({DateTime at, String label, IconData icon})>[];
    for (final sm in store.scheduledMessages.where((s) => !s.isSent)) {
      items.add((
        at: sm.scheduledAt,
        label: '📢 رسالة مجدولة: ${sm.text}',
        icon: Icons.schedule,
      ));
    }
    if (store.scheduledMaintenanceStart != null) {
      items.add((
        at: store.scheduledMaintenanceStart!,
        label: '🔧 صيانة مجدولة تبدأ: ${store.maintenanceMessage}',
        icon: Icons.build,
      ));
    }
    if (store.scheduledMaintenanceEnd != null) {
      items.add((
        at: store.scheduledMaintenanceEnd!,
        label: '✅ صيانة مجدولة تنتهي',
        icon: Icons.check_circle,
      ));
    }
    if (store.maintenanceMode) {
      items.add((
        at: DateTime.now(),
        label: '🔧 الصيانة شغالة دلوقتي: ${store.maintenanceMessage}',
        icon: Icons.build,
      ));
    }
    items.sort((a, b) => a.at.compareTo(b.at));
    return _DarkCard(
      title: '📅 التقويم — المجدولة والصيانة الجاية',
      child: items.isEmpty
          ? Text(
              'مفيش حاجة مجدولة — جدّول رسالة أو صيانة من تبويب "المجدولة والصيانة".',
              style: TextStyle(color: _mutC(context)),
            )
          : Column(
              children: items.map((e) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(e.icon, color: _gold),
                  title:
                      Text(e.label, style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    '${e.at.day}/${e.at.month}/${e.at.year} — ${AppTheme.timeIsolate('${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')}')}',
                    style: TextStyle(color: _mutC(context)),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

// ================= المستخدمون =================

/// تبويب «المستخدمون»: بحث بالاسم/اليوزر + قايمة الأجهزة المحظورة
/// + كل الحظورات بين المستخدمين + إنشاء حسابات طاقم (سوبر أدمن بس)
/// + كارت لكل مستخدم يفتح صفحته (حظر/كتم/حظر جهاز/شارات...).
/// ⚠️ قيد النسخة التجريبية: الحظر والكتم محليين على الجهاز ده
/// وبيحتاجوا سيرفر عشان يسمعوا عند كل الأجهزة والمستخدمين.
class _UsersTab extends StatefulWidget {
  const _UsersTab({required this.store});

  final ChatStore store;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

/// حالة تبويب المستخدمين: نص البحث الحالي (بالاسم أو اليوزر).
class _UsersTabState extends State<_UsersTab> {
  String _q = '';

  ChatStore get store => widget.store;

  /// هل اللي داخل هو المالك؟ بيحدد ظهور كارت إنشاء حسابات الطاقم.
  bool get _isSuper => store.me.role == UserRole.superAdmin;

  @override
  Widget build(BuildContext context) {
    // القايمة من panelUsers (الحقيقيين + المفقودين) عشان اللوحة
    // تشوف كل الحسابات اللي السحابة تعرفها (1.5.3+46).
    final users = store.panelUsers.where((u) {
      if (_q.isEmpty) return true;
      return u.name.contains(_q) ||
          u.username.contains(_q) ||
          u.id.contains(_q);
    }).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            style: TextStyle(color: _txtC(context)),
            decoration: InputDecoration(
              hintText: 'ابحث عن مستخدم...',
              hintStyle: TextStyle(color: _mutC(context)),
              prefixIcon: const Icon(Icons.search, color: _gold),
              filled: true,
              fillColor: _cardC(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
        ),
        const SizedBox(height: 8),
        // استعادة قائمة المستخدمين (1.5.3+46 — المالك بس): بتعيد
        // بناء القايمة من سجلات الوصول وعضويات المحادثات وبتعرض
        // تقرير — قراءة بس، من غير حذف ولا كتابة.
        if (_isSuper)
          _DarkCard(
            title: '🔄 استعادة قائمة المستخدمين',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'بتعيد بناء القايمة من كل المصادر اللي التطبيق يقدر يقراها (البروفايلات + سجلات الوصول + عضويات المحادثات) — الحسابات اللي بروفايلها مفقود بتظهر كسطر «بروفايل مفقود»، وبيرجع بروفايلها لما صاحبها يدخل مرة واحدة من جهازه.',
                  style: TextStyle(color: _mutC(context)),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () => _restoreUsers(context),
                  icon: const Icon(Icons.refresh),
                  label: const Text('استعادة قائمة المستخدمين'),
                ),
              ],
            ),
          ),
        // حظر الجهاز الشامل: قائمة الأجهزة المحظورة + حظر الجهاز الحالي.
        // (حظر جهاز مستخدم معيّن بيتعمل من صفحة المستخدم نفسه تحت 👇).
        _DarkCard(
          title: '📱 الأجهزة المحظورة (حظر شامل)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'اختار أي مستخدم من تحت واضغط "حظر جهازه 📵" — جهازه مش هيقدر يفتح التطبيق تاني ولا يعمل حساب جديد، والسبب بيظهر له في شاشة الحظر.',
                style: TextStyle(color: _mutC(context)),
              ),
              const SizedBox(height: 8),
              if (store.deviceBans.where((b) => b.isActive).isEmpty)
                Text(
                  'مفيش أجهزة محظورة حالياً.',
                  style: TextStyle(color: _txtC(context)),
                )
              else
                ...store.deviceBans.where((b) => b.isActive).map((b) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.phonelink_erase,
                        color: Colors.red),
                    title: Text(
                      b.userName.isEmpty
                          ? 'جهاز محظور'
                          : 'جهاز ${b.userName}',
                      style: TextStyle(color: _txtC(context)),
                    ),
                    subtitle: Text(
                      '📌 ${b.reason}'
                      '${b.bannedUntil == null ? ' • دائم' : ' • حتى ${b.bannedUntil!.day}/${b.bannedUntil!.month}'}'
                      // بنعرض آخر 8 حروف بس من بصمة الجهاز — كفاية للتمييز
                      // بين الأجهزة من غير ما نكشف البصمة الكاملة.
                      ' • بصمة: ...${b.deviceId.length > 8 ? b.deviceId.substring(b.deviceId.length - 8) : b.deviceId}',
                      style: TextStyle(color: _mutC(context)),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        await store.unbanDeviceById(b.id);
                      },
                      child: const Text('فك الحظر',
                          style: TextStyle(color: _gold)),
                    ),
                  );
                }),
              const SizedBox(height: 8),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _banDeviceDialog(context),
                    icon: const Icon(Icons.phonelink_erase),
                    label: const Text('حظر الجهاز ده'),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  ),
                  const SizedBox(width: 8),
                  if (store.isDeviceCurrentlyBanned)
                    OutlinedButton(
                      onPressed: () => store.unbanDevice(),
                      child: Text('فك حظر الجهاز',
                          style: TextStyle(color: _txtC(context))),
                    ),
                ],
              ),
            ],
          ),
        ),
        // كل الحظورات بين المستخدمين.
        if (store.allUserBlocks.isNotEmpty)
          _DarkCard(
            title: '🔒 كل الحظورات بين المستخدمين',
            child: Column(
              children: store.allUserBlocks.map((b) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${b.blockerName} حظر ${b.blockedName}',
                    style: TextStyle(color: _txtC(context), fontSize: 13),
                  ),
                  subtitle:
                      Text(b.kind, style: TextStyle(color: _mutC(context))),
                  trailing: TextButton(
                    onPressed: () async {
                      await store.adminUnblockPair(b.blockerId, b.blockedId);
                    },
                    child:
                        const Text('فك الحظر', style: TextStyle(color: _gold)),
                  ),
                );
              }).toList(),
            ),
          ),
        // إنشاء حساب أدمن/مشرف (السوبر أدمن بس).
        if (_isSuper)
          _DarkCard(
            title: '👑 إنشاء حساب أدمن/مشرف جديد',
            child: _StaffCreateForm(store: store),
          ),
              ],
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _userCard(users[index]),
              childCount: users.length,
            ),
          ),
        ],
      ),
    );
  }

  /// كارت مستخدم واحد في تبويب المستخدمون — كسول (1.5.3+47):
  /// بيتبني لما يبان بس في السلايفر، مش كل الكروت دفعة واحدة.
  Widget _userCard(ChatUser u) {
    if (u.isProfileMissing) {
      return Card(
        color: _cardC(context),
        margin:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: ListTile(
          leading: const CircleAvatar(
            backgroundColor: Colors.orange,
            child: Icon(Icons.warning_amber,
                color: Colors.black),
          ),
          title: Text(
            '⚠️ بروفايل مفقود',
            style: TextStyle(color: _txtC(context)),
          ),
          subtitle: Text(
            'المعرّف: ${u.id} • ${roleLabel(u.role)}\nمحتاج يدخل مرة واحدة من جهازه عشان البروفايل يرجع.',
            style: TextStyle(color: _mutC(context)),
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_left, color: _gold),
          onTap: () => _missingProfileDialog(context, u),
        ),
      );
    }
    return Card(
      color: _cardC(context),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _gold,
          child: Text(u.initial,
              style: const TextStyle(color: Colors.black)),
        ),
        title: Text(
          '${u.name} ${u.isVerified ? '✅' : ''} '
          '${u.role == UserRole.superAdmin ? '👑' : ''}',
          style: TextStyle(color: _txtC(context)),
        ),
        subtitle: Text(
          '@${u.username} • ${roleLabel(u.role)}'
          '${u.isBanned ? ' • 🚫 محظور' : ''}'
          '${u.isBlocked ? ' • ⛔ مكتوم الإرسال' : ''}'
          '${store.userDeviceBan(u) != null ? ' • 📵 جهازه محظور' : ''}',
          style: TextStyle(color: _mutC(context)),
        ),
        trailing: const Icon(Icons.chevron_left, color: _gold),
        onTap: () => _userDialog(context, u),
      ),
    );
  }

  /// ديالوج حظر الجهاز الحالي (اللي اللوحة مفتوحة عليه): السبب
  /// والمدة (24 ساعة / 7 / 30 يوم / دائم) — وبعدها ديالوج تأكيد
  /// تاني بيحذّر صراحةً إن الحظر هيقفل التطبيق على الأدمن نفسه
  /// فوراً، وبعد التنفيذ SnackBar بالنتيجة ('ok'/'already'/'forbidden').
  /// ⚠️ حظر الجهاز هنا محلي: بصمة الجهاز متخزنة على الجهاز ده بس.
  /// استعادة قائمة المستخدمين (1.5.3+46): بيشغّل إعادة البناء
  /// من المتجر وبيعرض تقرير — عدد الكل، وعدد البروفايلات
  /// الكاملة، وعدد المفقودين ومعرّفاتهم.
  Future<void> _restoreUsers(BuildContext context) async {
    final report = await store.restoreUsersList();
    if (!context.mounted) return;
    final missingIds = (report['missingIds'] as List).cast<String>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استعادة قائمة المستخدمين'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('إجمالي الحسابات: ${report['total']}'),
            Text('ببروفايل كامل: ${report['withProfile']}'),
            Text('ببروفايل مفقود: ${report['missing']}'),
            if (missingIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('المفقودين (المعرّف):',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              ...missingIds.map((id) => Text('• $id')),
              const SizedBox(height: 8),
              const Text(
                'البروفايل المفقود بيرجع لما صاحبه يدخل مرة واحدة من جهازه — التطبيق بينشئ بروفايله تلقائياً عند الدخول (الإنشاء الذاتي مسموح في القواعد).',
              ),
            ] else
              const Text('مفيش بروفايلات مفقودة — القايمة كاملة ✅'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// ديالوج البروفايل المفقود: المعرّف + الدور + إيه اللي حصل
  /// وإيه اللي يرجّعه — من غير أي إجراء إداري (مفيش بروفايل
  /// يتعمل عليه إجراء أصلاً).
  Future<void> _missingProfileDialog(
      BuildContext context, ChatUser u) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('⚠️ بروفايل مفقود'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('المعرّف: ${u.id}'),
            Text('الدور: ${roleLabel(u.role)}'),
            const SizedBox(height: 8),
            const Text(
              'بروفايل المستخدم ده مش موجود في السحابة (اتمسح من قاعدة البيانات). حسابه لسه موجود (سجل الوصول وعضويات المحادثات شايفينه)، والبروفايل بيرجع لوحده لما يدخل مرة واحدة من جهازه — التطبيق بينشئ بروفايله تلقائياً عند الدخول.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  Future<void> _banDeviceDialog(BuildContext context) async {
    final reasonCtrl = TextEditingController();
    String duration = 'permanent';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: _cardC(context),
          title: const Text('حظر الجهاز الشامل 📱',
              style: TextStyle(color: _gold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade900,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '⚠️ ده الجهاز اللي اللوحة مفتوحة عليه — الحظر هيقفل التطبيق عليك فوراً ومش هتقدر ترجع غير بفك الحظر من جهاز تاني.',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'سبب الحظر',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButton<String>(
                value: duration,
                dropdownColor: _cardC(context),
                style: TextStyle(color: _txtC(context)),
                items: const [
                  DropdownMenuItem(value: 'permanent', child: Text('دائم')),
                  DropdownMenuItem(value: '24h', child: Text('24 ساعة')),
                  DropdownMenuItem(value: '7d', child: Text('7 أيام')),
                  DropdownMenuItem(value: '30d', child: Text('30 يوم')),
                ],
                onChanged: (v) => setState(() => duration = v ?? 'permanent'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حظر الجهاز'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      // تأكيد تاني صريح قبل ما نقفل التطبيق على نفسنا.
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _cardC(context),
          title: const Text('متأكد؟ ⚠️', style: TextStyle(color: _gold)),
          content: Text(
            'حظر الجهاز ده هيقفل التطبيق عليك فوراً — مش هتقدر تفتح اللوحة تاني من هنا. كمّل؟',
            style: TextStyle(color: _txtC(context)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('أيوه، احظر الجهاز'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final result = await store.banDevice(
        reason: reasonCtrl.text.trim().isEmpty
            ? 'حظر جهاز من الإدارة'
            : reasonCtrl.text.trim(),
        durationDays: duration == '7d'
            ? 7
            : duration == '30d'
                ? 30
                : null,
        durationHours: duration == '24h' ? 24 : null,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result == 'ok'
                  ? 'تم حظر الجهاز 📵 — التطبيق هيتقفل عليك'
                  : result == 'already'
                      ? 'الجهاز محظور أصلاً ⛔'
                      : 'مش مسموح لك تحظر أجهزة',
            ),
          ),
        );
      }
    }
  }

  /// حظر جهاز مستخدم معيّن (بصمة آخر جهاز دخل منه): جهازه مش هيقدر
  /// يفتح التطبيق تاني ولا يعمل حساب جديد، والسبب بيظهر له.
  Future<void> _banUserDeviceDialog(
      BuildContext context, ChatUser user) async {
    final reasonCtrl = TextEditingController();
    String duration = 'permanent';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: _cardC(context),
          title: Text('حظر جهاز ${user.name} 📵',
              style: const TextStyle(color: _gold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'جهازه مش هيقدر يفتح التطبيق تاني ولا يعمل حساب جديد من نفس الجهاز — حتى لو غيّر الحساب.',
                style: TextStyle(color: _mutC(context)),
              ),
              // في النسخة التجريبية كل المستخدمين على نفس الجهاز —
              // لو آخر جهاز للمستخدم فاضي أو هو الجهاز الحالي،
              // حظر جهازه هيحظر جهاز الأدمن نفسه كمان.
              if (user.lastDeviceId == null ||
                  user.lastDeviceId!.isEmpty ||
                  user.lastDeviceId == store.deviceId)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade900,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '⚠️ حظر الجهاز بيقفل التطبيق على جهاز المستخدم ده تماماً — حتى لو عمل حساب جديد.',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'سبب حظر الجهاز',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButton<String>(
                value: duration,
                dropdownColor: _cardC(context),
                style: TextStyle(color: _txtC(context)),
                items: const [
                  DropdownMenuItem(value: 'permanent', child: Text('دائم')),
                  DropdownMenuItem(value: '24h', child: Text('24 ساعة')),
                  DropdownMenuItem(value: '7d', child: Text('7 أيام')),
                  DropdownMenuItem(value: '30d', child: Text('30 يوم')),
                ],
                onChanged: (v) => setState(() => duration = v ?? 'permanent'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حظر جهازه'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final result = await store.banDeviceForUser(
        userId: user.id,
        reason: reasonCtrl.text.trim().isEmpty
            ? 'حظر جهاز من الإدارة'
            : reasonCtrl.text.trim(),
        durationDays: duration == '7d'
            ? 7
            : duration == '30d'
                ? 30
                : null,
        durationHours: duration == '24h' ? 24 : null,
      );
      if (context.mounted && result != 'ok') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result == 'already'
                  ? 'جهازه محظور أصلاً ⛔'
                  : result == 'self'
                      ? 'ما ينفعش تحظر جهازك أنت'
                      : result == 'admin'
                          ? 'ما ينفعش تحظر جهاز الأدمن الرئيسي'
                          : 'ما نفعش حظر الجهاز',
            ),
          ),
        );
      }
    }
  }

  /// صفحة المستخدم الكاملة (ديالوج): كل حاجة عن مستخدم واحد —
  /// حظر/فك حظر، كتم الإرسال، حظر جهازه، منحه/سحب شارة، تغيير دوره،
  /// تعديل نقاطه، وحذف حسابه. أخطر شاشة في اللوحة فكل زر فيها
  /// بيأكد قبل التنفيذ وبيتسجّل في سجل النشاط.
  Future<void> _userDialog(BuildContext context, ChatUser u) async {
    final isSuperTarget = u.role == UserRole.superAdmin;
    final isSelf = u.id == store.currentUserId;
    final reasonCtrl = TextEditingController();
    String duration = '7d';
    bool blockSupport = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: _cardC(context),
          title: Text(u.name, style: const TextStyle(color: _gold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الدور: ${roleLabel(u.role)}',
                    style: TextStyle(color: _txtC(context))),
                Text.rich(
                  TextSpan(
                    style: TextStyle(color: _mutC(context)),
                    children: [
                      const TextSpan(text: 'العضوية: '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(u.memberNumber,
                              style: TextStyle(color: _mutC(context))),
                        ),
                      ),
                      TextSpan(
                          text:
                              ' • انضم ${u.joinedAt.day}/${u.joinedAt.month}/${u.joinedAt.year}'),
                    ],
                  ),
                ),
                Text(
                    'دخل بدعوة: ${u.joinedViaInvite ? 'نعم (${u.inviteCodeUsed ?? ''})' : 'لا'}',
                    style: TextStyle(color: _mutC(context))),
                if (u.isBanned)
                  Text(
                    '🚫 محظور: ${u.banReason ?? ''} (${banLabel(u)})'
                    '${u.supportBlocked ? ' — الدعم مقفول عليه' : ''}',
                    style: const TextStyle(color: Colors.red),
                  ),
                const SizedBox(height: 10),
                const Text('سجل تغييرات الاسم:',
                    style:
                        TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                ...store.nameHistoryOf(u.id).map((r) => Text(
                      '• ${r.oldName} → ${r.newName} (${r.changedAt.day}/${r.changedAt.month}/${r.changedAt.year})',
                      style: TextStyle(color: _mutC(context)),
                    )),
                if (store.nameHistoryOf(u.id).isEmpty)
                  Text('مفيش تغييرات اسم.',
                      style: TextStyle(color: _mutC(context))),
                const SizedBox(height: 12),
                // تغيير اسم المستخدم (السوبر أدمن بس) — المستخدم
                // نفسه مبيقدرش يغيّره؛ اللي عايز تغيير بيتواصل مع الدعم.
                if (_isSuper)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('اسم المستخدم: @${u.username}',
                        style: TextStyle(color: _txtC(context))),
                    subtitle: Text('اضغط لتغييره (المالك بس)',
                        style: TextStyle(color: _mutC(context))),
                    trailing:
                        const Icon(Icons.edit, color: _gold, size: 20),
                    onTap: () async {
                      final ctrl =
                          TextEditingController(text: u.username);
                      final err = await showDialog<String?>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          backgroundColor: _cardC(context),
                          title: const Text('تغيير اسم المستخدم'),
                          content: TextField(
                            controller: ctrl,
                            decoration: const InputDecoration(
                              labelText: 'اسم المستخدم الجديد',
                              hintText: 'حروف إنجليزي وأرقام من غير مسافات',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dctx).pop(null),
                              child: const Text('إلغاء'),
                            ),
                            ElevatedButton(
                              onPressed: () async {
                                final e = await store.adminChangeUsername(
                                    u.id, ctrl.text.trim());
                                if (dctx.mounted) {
                                  // '' = نجح، نص = رسالة خطأ، null = إلغاء.
                                  Navigator.of(dctx).pop(e ?? '');
                                }
                              },
                              child: const Text('تغيير'),
                            ),
                          ],
                        ),
                      );
                      if (!context.mounted) return;
                      if (err == null) return;
                      if (err.isEmpty) {
                        setDialog(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('✅ اسم المستخدم اتغير')),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err)),
                        );
                      }
                    },
                  ),
                // الدور (السوبر أدمن بس) — القايمة فيها أدمن/مشرف/
                // مستخدم عادي بس؛ superAdmin مش فيها أصلاً عشان
                // مينفعش حد يترقّى لمالك (المالك واحد بس).
                if (_isSuper && !isSuperTarget)
                  DropdownButton<UserRole>(
                    value: u.role,
                    dropdownColor: _cardC(context),
                    style: TextStyle(color: _txtC(context)),
                    items: const [UserRole.admin, UserRole.moderator, UserRole.user]
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(roleLabel(r)),
                            ))
                        .toList(),
                    onChanged: (r) async {
                      if (r != null) {
                        await store.setUserRole(u.id, r);
                        setDialog(() {});
                      }
                    },
                  ),
                SwitchListTile(
                  title:
                      Text('موثّق ✅', style: TextStyle(color: _txtC(context))),
                  value: u.isVerified,
                  activeColor: _gold,
                  onChanged: (_) async {
                    await store.toggleVerified(u.id);
                    setDialog(() {});
                  },
                ),
                SwitchListTile(
                  title: Text('محظور من إرسال الرسايل',
                      style: TextStyle(color: _txtC(context))),
                  value: u.isBlocked,
                  activeColor: _gold,
                  onChanged: (_) async {
                    await store.toggleUserBlocked(u.id);
                    setDialog(() {});
                  },
                ),
                SwitchListTile(
                  title:
                      Text('مكتوم', style: TextStyle(color: _txtC(context))),
                  value: u.isMuted,
                  activeColor: _gold,
                  onChanged: (_) async {
                    await store.toggleUserMuted(u.id);
                    setDialog(() {});
                  },
                ),
                SwitchListTile(
                  title: Text('محظور من الشات العالمي',
                      style: TextStyle(color: _txtC(context))),
                  value: store.isGlobalBanned(u.id),
                  activeColor: _gold,
                  onChanged: (v) async {
                    if (v) {
                      await store.banFromGlobal(u.id);
                    } else {
                      await store.unbanFromGlobal(u.id);
                    }
                    setDialog(() {});
                  },
                ),
                if (u.isBanned)
                  SwitchListTile(
                    title: Text('الدعم مقفول عليه',
                        style: TextStyle(color: _txtC(context))),
                    subtitle: Text('ما يقدرش يعترض عند الدعم',
                        style: TextStyle(color: _mutC(context))),
                    value: u.supportBlocked,
                    activeColor: _gold,
                    onChanged: (v) async {
                      await store.setSupportBlocked(u.id, v);
                      setDialog(() {});
                    },
                  ),
                const Divider(color: Colors.white24),
                const Text('حظر كامل (مؤقت/دائم):',
                    style:
                        TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                TextField(
                  controller: reasonCtrl,
                  style: TextStyle(color: _txtC(context)),
                  decoration: InputDecoration(
                    labelText: 'سبب الحظر',
                    labelStyle: TextStyle(color: _mutC(context)),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButton<String>(
                        value: duration,
                        dropdownColor: _cardC(context),
                        style: TextStyle(color: _txtC(context)),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                              value: '24h', child: Text('24 ساعة')),
                          DropdownMenuItem(value: '7d', child: Text('7 أيام')),
                          DropdownMenuItem(value: '30d', child: Text('30 يوم')),
                          DropdownMenuItem(
                              value: 'permanent', child: Text('دائم')),
                        ],
                        onChanged: (v) => setDialog(() => duration = v ?? '7d'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: CheckboxListTile(
                        title: Text('اقفل الدعم',
                            style: TextStyle(color: _txtC(context), fontSize: 12)),
                        value: blockSupport,
                        activeColor: _gold,
                        onChanged: (v) =>
                            setDialog(() => blockSupport = v ?? false),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSuperTarget || isSelf
                            ? null
                            : () async {
                                // تأكيد قبل الحظر (زي تأكيد الحذف):
                                // الاسم والمدة والسبب والدعم.
                                final durLabel = duration == '24h'
                                    ? '24 ساعة'
                                    : duration == '7d'
                                        ? '7 أيام'
                                        : duration == '30d'
                                            ? '30 يوم'
                                            : 'دائم';
                                final reason = reasonCtrl.text.trim().isEmpty
                                    ? 'حظر من الإدارة'
                                    : reasonCtrl.text.trim();
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx2) => AlertDialog(
                                    backgroundColor: _cardC(context),
                                    title: const Text('تأكيد الحظر الكامل 🚫',
                                        style: TextStyle(color: _gold)),
                                    content: Text(
                                      'هتحظر ${u.name} ($durLabel)؟\nالسبب: $reason'
                                      '${blockSupport ? '\nوالدعم هيتقفل عليه 🚫🎧' : ''}',
                                      style:
                                          TextStyle(color: _txtC(context)),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx2).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.of(ctx2).pop(true),
                                        style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.red),
                                        child: const Text('أيوه، احظره'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok != true) return;
                                await store.banUser(
                                  u.id,
                                  reason: reason,
                                  durationDays: duration == '7d'
                                      ? 7
                                      : duration == '30d'
                                          ? 30
                                          : null,
                                  durationHours: duration == '24h' ? 24 : null,
                                  blockSupport: blockSupport,
                                );
                                if (context.mounted) {
                                  Navigator.of(ctx).pop();
                                }
                              },
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                        child: const Text('حظر كامل'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (u.isBanned)
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () async {
                            await store.unbanUser(u.id);
                            if (context.mounted) {
                              Navigator.of(ctx).pop();
                            }
                          },
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green),
                          child: const Text('فك الحظر'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // حظر الجهاز الشامل: بصمة آخر جهاز دخل منه المستخدم —
                // جهازه مش هيقدر يفتح التطبيق تاني ولا يعمل حساب جديد.
                const Text('حظر الجهاز الشامل 📵:',
                    style:
                        TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Builder(
                  builder: (ctx2) {
                    final deviceBan = store.userDeviceBan(u);
                    if (deviceBan != null) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '⛔ جهازه محظور: ${deviceBan.reason}'
                            '${deviceBan.bannedUntil == null ? ' (دائم)' : ' حتى ${deviceBan.bannedUntil!.day}/${deviceBan.bannedUntil!.month}'}',
                            style: TextStyle(color: _txtC(context)),
                          ),
                          const SizedBox(height: 6),
                          OutlinedButton(
                            onPressed: () async {
                              await store.unbanDeviceById(deviceBan.id);
                              if (context.mounted) {
                                Navigator.of(ctx).pop();
                              }
                            },
                            child: Text('فك حظر الجهاز',
                                style: TextStyle(color: _txtC(context))),
                          ),
                        ],
                      );
                    }
                    return SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: isSuperTarget || isSelf
                            ? null
                            : () async {
                                Navigator.of(ctx).pop();
                                await _banUserDeviceDialog(context, u);
                              },
                        icon: const Icon(Icons.phonelink_erase),
                        label: const Text('حظر جهازه 📵'),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                // صلاحيات المودريتور الفردية (المالك بس): إذن فتح
                // اللوحة + صلاحية واحدة واحدة. المودريتور ممنوع
                // من اللوحة افتراضياً لحد ما المالك يمنحه الإذن.
                if (_isSuper && u.role == UserRole.moderator) ...[
                  const SizedBox(height: 12),
                  const Text('صلاحيات المودريتور (منح/سحب واحدة واحدة):',
                      style: TextStyle(
                          color: _gold, fontWeight: FontWeight.bold)),
                  Text(
                      'المودريتور ممنوع من لوحة التحكم افتراضياً — افتح له اللوحة أولاً، وبعدين ادّيه الصلاحيات اللي محتاجها بس. السحب فوري وبيتقفل من القواعد مش الواجهة بس.',
                      style: TextStyle(
                          color: _mutC(context), fontSize: 12)),
                  SwitchListTile(
                    title: Text('فتح لوحة التحكم 🛡️',
                        style: TextStyle(color: _txtC(context))),
                    subtitle: Text('من غيرها ميشوفش اللوحة أصلاً',
                        style: TextStyle(
                            color: _mutC(context), fontSize: 12)),
                    value: u.panelAccess,
                    activeColor: _gold,
                    onChanged: (v) async {
                      await store.setPanelAccess(u.id, v);
                      setDialog(() {});
                    },
                  ),
                  ...ChatStore.modGrantablePermissions.map((p) {
                    final on = u.modPermissions[p] ?? false;
                    return SwitchListTile(
                      title: Text(Permissions.arabicNames[p] ?? p,
                          style: TextStyle(color: _txtC(context))),
                      value: on,
                      activeColor: _gold,
                      onChanged: (v) async {
                        await store.setModeratorPermission(u.id, p, v);
                        setDialog(() {});
                      },
                    );
                  }),
                ],
                const SizedBox(height: 8),
                // مزايا المستخدم (toggle لكل ميزة).
                const Text('مزايا المستخدم (فك/قفل واحدة واحدة):',
                    style:
                        TextStyle(color: _gold, fontWeight: FontWeight.bold)),
                ...AppConstants.allFeatures.map((f) {
                  final on = store.hasFeature(u, f);
                  return SwitchListTile(
                    title: Text(AppConstants.featureNames[f] ?? f,
                        style: TextStyle(color: _txtC(context))),
                    value: on,
                    activeColor: _gold,
                    onChanged: (v) async {
                      await store.setUserFeature(u.id, f, v);
                      setDialog(() {});
                    },
                  );
                }),
                if (_isSuper && !isSuperTarget && !isSelf)
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: ctx,
                        builder: (c2) => AlertDialog(
                          backgroundColor: _cardC(context),
                          title: const Text('حذف المستخدم؟',
                              style: TextStyle(color: Colors.red)),
                          content: Text('هيتحذف نهائياً مع تذاكره.',
                              style: TextStyle(color: _txtC(context))),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(c2).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(c2).pop(true),
                              child: const Text('حذف',
                                  style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await store.deleteUser(u.id);
                        if (context.mounted) Navigator.of(ctx).pop();
                      }
                    },
                    child: const Text('🗑️ حذف المستخدم نهائياً',
                        style: TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إغلاق', style: TextStyle(color: _gold)),
            ),
          ],
        ),
      ),
    );
  }
}

/// نموذج إنشاء حساب أدمن/مشرف (السوبر أدمن بس).
class _StaffCreateForm extends StatefulWidget {
  const _StaffCreateForm({required this.store});

  final ChatStore store;

  @override
  State<_StaffCreateForm> createState() => _StaffCreateFormState();
}

/// حالة نموذج إنشاء حساب طاقم: حقول الاسم واليوزر وكلمة السر
/// والدور، مع التحقق إن اليوزر مش متكرر قبل الإنشاء.
class _StaffCreateFormState extends State<_StaffCreateForm> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  UserRole _role = UserRole.moderator;
  String? _msg;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _name,
          style: TextStyle(color: _txtC(context)),
          decoration: InputDecoration(
            labelText: 'الاسم',
            labelStyle: TextStyle(color: _mutC(context)),
          ),
        ),
        TextField(
          controller: _username,
          style: TextStyle(color: _txtC(context)),
          decoration: InputDecoration(
            labelText: 'اسم مستخدم فريد',
            labelStyle: TextStyle(color: _mutC(context)),
          ),
        ),
        TextField(
          controller: _password,
          obscureText: true,
          style: TextStyle(color: _txtC(context)),
          decoration: InputDecoration(
            labelText: 'كلمة السر',
            labelStyle: TextStyle(color: _mutC(context)),
          ),
        ),
        DropdownButton<UserRole>(
          value: _role,
          dropdownColor: _cardC(context),
          style: TextStyle(color: _txtC(context)),
          items: const [
            DropdownMenuItem(value: UserRole.admin, child: Text('أدمن')),
            DropdownMenuItem(value: UserRole.moderator, child: Text('مشرف')),
          ],
          onChanged: (v) => setState(() => _role = v ?? _role),
        ),
        Row(
          children: [
            ElevatedButton(
              onPressed: () async {
                final err = await widget.store.createStaffAccount(
                  name: _name.text,
                  username: _username.text,
                  password: _password.text,
                  role: _role,
                );
                setState(() => _msg = err ?? '✅ تم إنشاء الحساب');
                if (err == null) {
                  _name.clear();
                  _username.clear();
                  _password.clear();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: _gold),
              child: const Text('إنشاء الحساب',
                  style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'أكواد الأدمن لمرة واحدة في تبويب «الدعوات» 👈',
            style: TextStyle(color: _mutC(context), fontSize: 12),
          ),
        ),
        if (_msg != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_msg!, style: const TextStyle(color: _goldLight)),
          ),
      ],
    );
  }
}

// ================= المجموعات =================

/// تبويب «المجموعات»: كارت لكل مجموعة فيه آخر رسالة وحالة القفل،
/// وتشغيل/قفل مزايا المجموعة (بتغلّب على إعداد الشخص)، وقفلها
/// بكلمة مرور، وحذفها. الشات العالمي مينفعش يتقفل بكلمة مرور
/// ولا يتحذف من هنا — زرار القفل والحذف مخفيين عنه.
class _GroupsTab extends StatelessWidget {
  const _GroupsTab({required this.store});

  final ChatStore store;

  /// قفل مجموعة بكلمة مرور (أو تغييرها/إزالتها) — أدمن بس.
  Future<void> _setGroupPasswordDialog(
      BuildContext context, Conversation conv) async {
    final ctrl = TextEditingController();
    final hasPassword =
        conv.groupPasswordHash != null && conv.groupPasswordHash!.isNotEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardC(context),
        title: Text(
            hasPassword
                ? 'تغيير كلمة مرور "${conv.title}"'
                : 'قفل "${conv.title}" بكلمة مرور',
            style: const TextStyle(color: _gold)),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          style: TextStyle(color: _txtC(context)),
          decoration: InputDecoration(
            labelText: 'كلمة المرور الجديدة',
            hintText: 'سيبها فاضية عشان تشيل القفل',
            labelStyle: TextStyle(color: _mutC(context)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: _gold),
            child: Text(hasPassword ? 'تغيير 🔐' : 'قفل المجموعة 🔐',
                style: const TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.setGroupPassword(conv.id, ctrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final groups = store.conversations.where((c) => c.isGroup).toList();
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final conv = groups[index];
        // أسماء الأعضاء (اللي ليهم حساب في القايمة) — عشان الأدمن
        // يشوف مين في كل جروب من غير ما يدوّر في تبويب المستخدمين.
        final memberNames = conv.memberIds.map((id) {
          final found = store.users.where((u) => u.id == id).toList();
          return found.isEmpty
              ? id
              : '${found.first.name} (@${found.first.username})';
        }).toList();
        return _DarkCard(
          title:
              '${conv.isGlobal ? '\u{1F30D} الشات العالمي' : '\u{1F465} ${conv.title}'} (${membersCountLabel(conv.memberIds.length)})',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('آخر رسالة: ${conv.lastMessage?.displayText ?? '—'}',
                  style: TextStyle(color: _mutC(context))),
              if (conv.groupPasswordHash != null && conv.groupPasswordHash!.isNotEmpty)
                const Text(
                  '\u{1F510} مقفولة بكلمة مرور — اللي مش فاتحها لازم يكتبها عشان يدخل',
                  style: TextStyle(color: Colors.amber),
                ),
              ExpansionTile(
                title: Text('الأعضاء (${conv.memberIds.length})',
                    style: TextStyle(color: _txtC(context))),
                children: [
                  for (var i = 0; i < conv.memberIds.length; i++)
                    ListTile(
                      dense: true,
                      title: Text(memberNames[i],
                          style: TextStyle(color: _txtC(context))),
                      // إزالة عضو (أدمن بس، مش الشات العالمي،
                      // ومش نفسك — شيل نفسك = مغادرة من شاشة الجروب).
                      trailing: (!conv.isGlobal &&
                              conv.memberIds[i] != store.currentUserId)
                          ? IconButton(
                              icon: const Icon(Icons.person_remove,
                                  color: Colors.red),
                              tooltip: 'إزالة العضو من الجروب',
                              onPressed: () async {
                                final ok = await store.removeGroupMember(
                                    conv.id, conv.memberIds[i]);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(ok
                                            ? 'تمت إزالة العضو من الجروب ✅'
                                            : 'مقدرتش أشيل العضو — حاول تاني')),
                                  );
                                }
                              },
                            )
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('مزايا المجموعة (تغلّب على إعداد الشخص):',
                  style: TextStyle(color: _goldLight)),
              ...AppConstants.allFeatures.map((f) {
                final override = conv.featureOverrides[f];
                // القيمة الفعلية: الـ override لو موجود، وإلا القيمة
                // العامة — السويتش كان بيعرض الـ override بس، فمجموعة
                // من غير override كانت بتبان مطفية حتى لو الميزة
                // مفتوحة عالمياً وفعّالة فيها فعلاً.
                final globalOn = store.globalFeatures[f] ?? true;
                final effective = (override ?? true) && globalOn;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: Text(
                        '${AppConstants.featureNames[f] ?? f}'
                        '${override == null ? ' (افتراضي)' : ''}',
                        style: TextStyle(color: _txtC(context)),
                      ),
                      subtitle: Text(
                        override == null
                            ? (globalOn
                                ? 'مفتوحة عالمياً ✅'
                                : 'مقفولة عالمياً 🔒')
                            : (effective ? 'مفتوحة هنا ✅' : 'مقفولة هنا 🔒'),
                        style: TextStyle(color: _mutC(context), fontSize: 12),
                      ),
                      value: effective,
                      activeColor: _gold,
                      onChanged: (v) async {
                        await store.setGroupFeatures(conv.id,
                            feature: f, value: v);
                      },
                    ),
                    // إعادة للافتراضي: بتمسح الـ override خالص فالمجموعة
                    // ترجع تتبع الإعداد العام — المسح بيتحفظ بـ saveOnly.
                    if (override != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 16, bottom: 4),
                        child: TextButton(
                          onPressed: () async {
                            conv.featureOverrides.remove(f);
                            await store.saveOnly();
                          },
                          child: const Text('إعادة للافتراضي ↩️',
                              style: TextStyle(color: _gold, fontSize: 12)),
                        ),
                      ),
                  ],
                );
              }),
              Row(
                children: [
                  if (!conv.isGlobal)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _setGroupPasswordDialog(context, conv);
                      },
                      icon: Icon(
                          conv.groupPasswordHash != null &&
                                  conv.groupPasswordHash!.isNotEmpty
                              ? Icons.lock
                              : Icons.lock_open,
                          color: Colors.amber),
                      label: Text(
                          conv.groupPasswordHash != null &&
                                  conv.groupPasswordHash!.isNotEmpty
                              ? 'مقفولة 🔐 — تغيير كلمة المرور'
                              : 'قفل بكلمة مرور 🔐',
                          style: const TextStyle(color: Colors.amber)),
                    ),
                  if (!conv.isGlobal) const SizedBox(width: 8),
                  // الشات العالمي محمي من الحذف نهائياً (مفيش طريقة
                  // ترجّعه غير مسح كل البيانات)، فزرار الحذف مخفي عنه.
                  if (!conv.isGlobal)
                    OutlinedButton(
                      onPressed: () async {
                        await store.deleteConversation(conv.id);
                      },
                      child: const Text('🗑️ حذف المجموعة',
                          style: TextStyle(color: Colors.red)),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ================= التذاكر =================

/// تبويب «التذاكر»: قايمة تذاكر الدعم كلها — المشرف يقدر يرد
/// عليها ويقفلها، والأدمن كمان يحوّلها لمشرف تاني. الضغطة على
/// تذكرة بتفتح تفاصيلها (شاشة مستقلة فيها المحادثة مع المستخدم).
class _TicketsTab extends StatelessWidget {
  const _TicketsTab({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final tickets = store.tickets;
    if (tickets.isEmpty) {
      return Center(
        child: Text('مفيش تذاكر دلوقتي.', style: TextStyle(color: _mutC(context))),
      );
    }
    // التذاكر المحوّلة ليّا أنا بالذات (مفتوحة) بتظهر في قسم
    // لوحدها فوق — عشان المحوَّل إليه يشوف طلبه ويرد عليه أو
    // يمنح الميزة أو يقفلها بسبب، من غير ما يدوّر في القايمة.
    final mine = tickets
        .where((t) =>
            t.assignedToId == store.currentUserId &&
            t.status != TicketStatus.closed)
        .toList();
    final rest = tickets.where((t) => !mine.contains(t)).toList();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (mine.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Text(
              '📥 محوّلة إليّ — مستنية ردك',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: _gold),
            ),
          ),
          for (final t in mine) _ticketCard(context, t),
        ],
        if (rest.isNotEmpty && mine.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text(
              'كل التذاكر',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: _gold),
            ),
          ),
        for (final t in rest) _ticketCard(context, t),
      ],
    );
  }

  /// كارت تذكرة واحدة: عنوانها وصاحبها وحالتها وتصنيفها
  /// واسم اللي اتحولت له (لو متحولة).
  Widget _ticketCard(BuildContext context, SupportTicket t) {
    final owner = store.userById(t.userId);
    return Card(
      color: _cardC(context),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: t.category == 'اعتراض على الحظر'
              ? Colors.red
              : t.category == 'طلب ميزة'
                  ? Colors.amber
                  : _gold,
          child: Icon(
            t.category == 'اعتراض على الحظر'
                ? Icons.block
                : t.category == 'طلب ميزة'
                    ? Icons.lock_open
                    : Icons.support_agent,
            color: Colors.black,
          ),
        ),
        title: Text(t.title, style: TextStyle(color: _txtC(context))),
        subtitle: Text(
          '${t.userName} • ${ticketStatusLabel(t.status)}'
          '${t.category != null ? ' • ${t.category}' : ''}'
          '${owner.isCurrentlyBanned ? ' • 🚫 صاحبها محظور' : ''}'
          '${t.assignedToName != null ? ' • عند: ${t.assignedToName}' : ''}',
          style: TextStyle(color: _mutC(context)),
        ),
        trailing: const Icon(Icons.chevron_left, color: _gold),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TicketDetailsScreen(store: store, ticket: t),
            ),
          );
        },
      ),
    );
  }
}

// ================= البلاغات =================

/// تبويب «البلاغات»: قايمة البلاغات المعلّقة على رسايل أو مستخدمين
/// — الحل بيكون حذف الرسالة أو حظر المُبلَّغ عنه أو «تمت المراجعة»،
/// ومع كل حل ممكن رد اختياري بيوصل للمُبلِّغ هو بس.
class _ReportsTab extends StatelessWidget {
  const _ReportsTab({required this.store});

  final ChatStore store;

  /// حل البلاغ مع رد اختياري للمُبلِّغ (بيظهر له هو بس في الإشعارات
  /// و"بلاغاتي") — مش لكل المستخدمين.
  Future<void> _resolveWithReply(
    BuildContext context,
    Report report,
    String decision, {
    String? banReason,
    Future<void> Function()? extraAction,
  }) async {
    final replyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
            'حل البلاغ — ${decision == 'delete' ? 'حذف الرسالة' : decision == 'ban' ? 'حظر المستخدم' : 'تمت المراجعة'}'),
        content: TextField(
          controller: replyCtrl,
          decoration: const InputDecoration(
            labelText: 'ردك للمُبلِّغ (اختياري — بيظهر له هو بس)',
            hintText: 'مثال: تم حذف الرسالة المخالفة، شكراً لإبلاغك 🙏',
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تأكيد الحل ✅'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (extraAction != null) await extraAction();
    await store.resolveReport(
      report.id,
      decision: decision,
      banReason: banReason,
      adminReply: replyCtrl.text,
    );
  }

  /// حوار كل إمكانيات الحظر من البلاغ نفسه: نوع الحظر (مؤقت على
  /// الحساب / دائم على الحساب / حظر جهاز شامل)، ومدة الحظر المؤقت،
  /// وسبب الحظر، وخيار قفل الدعم على المحظور، ورد اختياري للمُبلِّغ.
  /// بعد التأكيد بيتنفذ الحظر ويتحل البلاغ بنفس القرار.
  Future<void> _showBanOptionsDialog(BuildContext context, Report report) async {
    // نوع الحظر: 'temp' مؤقت على الحساب، 'perm' دائم على الحساب،
    // 'device' حظر شامل على جهاز المُبلَّغ عنه.
    String banKind = 'temp';
    // مدة الحظر بالأيام — null يعني دائم (متاحة للمؤقت ولحظر الجهاز).
    int? durDays = 7;
    bool blockSupport = false;
    final reasonCtrl =
        TextEditingController(text: 'بلاغ مقبول: ${report.reason}');
    final replyCtrl = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('حظر ${report.targetUserName} 🚫'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('نوع الحظر:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                RadioListTile<String>(
                  value: 'temp',
                  groupValue: banKind,
                  onChanged: (v) => setState(() => banKind = v!),
                  title: const Text('مؤقت على الحساب ⏱️'),
                  subtitle: const Text('الحساب يتقفل مدة ويرجع لوحده'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  value: 'perm',
                  groupValue: banKind,
                  onChanged: (v) => setState(() => banKind = v!),
                  title: const Text('دائم على الحساب 🔒'),
                  subtitle:
                      const Text('الحساب يتقفل نهائياً لحد ما تفكه يدوياً'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  value: 'device',
                  groupValue: banKind,
                  onChanged: (v) => setState(() => banKind = v!),
                  title: const Text('حظر جهاز شامل 📵'),
                  subtitle: const Text(
                      'الجهاز كله ما يفتحش التطبيق حتى بحساب جديد'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                if (banKind != 'perm') ...[
                  const SizedBox(height: 8),
                  const Text('مدة الحظر:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final d in <MapEntry<String, int?>>[
                        const MapEntry('24 ساعة', 1),
                        const MapEntry('7 أيام', 7),
                        const MapEntry('30 يوم', 30),
                        const MapEntry('دائم', null),
                      ])
                        ChoiceChip(
                          label: Text(d.key),
                          selected: durDays == d.value,
                          onSelected: (_) => setState(() => durDays = d.value),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'سبب الحظر',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                if (banKind != 'device')
                  CheckboxListTile(
                    value: blockSupport,
                    onChanged: (v) => setState(() => blockSupport = v ?? false),
                    title: const Text('امنعه من التواصل مع الدعم 🚫🎧'),
                    subtitle: const Text(
                        'المحظور ما يعرفش يكلّم الدعم ولا يبعت اعتراض'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: replyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ردك للمُبلِّغ (اختياري — بيظهر له هو بس)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(ctx).pop({
                'kind': banKind,
                'days': durDays,
                'reason': reasonCtrl.text,
                'blockSupport': blockSupport,
                'reply': replyCtrl.text,
              }),
              child: const Text('تأكيد الحظر 🚫'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    final kind = result['kind'] as String;
    final days = result['days'] as int?;
    await store.resolveReport(
      report.id,
      decision: 'ban',
      banReason: (result['reason'] as String).trim().isEmpty
          ? 'بلاغ مقبول من الأدمن'
          : (result['reason'] as String).trim(),
      adminReply: result['reply'] as String,
      banDurationDays: kind == 'perm' ? null : days,
      blockSupport: result['blockSupport'] as bool,
      banDevice: kind == 'device',
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = store.reports;
    if (reports.isEmpty) {
      return Center(
        child: Text('مفيش بلاغات دلوقتي.', style: TextStyle(color: _mutC(context))),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: reports.length,
      itemBuilder: (context, index) {
        final r = reports[index];
        final pending = r.status == 'pending';
        return _DarkCard(
          title:
              '🚩 بلاغ على ${r.targetUserName} (${r.targetType == 'message' ? 'رسالة' : r.targetType == 'general' ? 'مشكلة عامة' : 'مستخدم'})',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('من: ${r.reporterName}',
                  style: TextStyle(color: _txtC(context))),
              Text('السبب: ${r.reason}',
                  style: TextStyle(color: _txtC(context))),
              if (r.description != null && r.description!.isNotEmpty)
                Text('المشكلة: ${r.description}',
                    style: TextStyle(color: _txtC(context))),
              if (r.messageText != null)
                Text('نص الرسالة: "${r.messageText}"',
                    style: TextStyle(color: _mutC(context))),
              Text(
                'الحالة: ${pending ? 'معلّق ⏳' : 'تمت المراجعة — ${r.actionTaken ?? ''}'}',
                style: const TextStyle(color: _goldLight),
              ),
              if (!pending && r.adminReply != null)
                Text('ردك للمُبلِّغ: ${r.adminReply}',
                    style: TextStyle(color: _mutC(context))),
              if (pending)
                Row(
                  children: [
                    if (r.targetType == 'message')
                      ElevatedButton(
                        onPressed: () async {
                          await _resolveWithReply(context, r, 'delete');
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: _gold),
                        child: const Text('حذف الرسالة',
                            style: TextStyle(color: Colors.black)),
                      ),
                    if (r.targetType == 'message') const SizedBox(width: 6),
                    if (r.targetType != 'general')
                      ElevatedButton(
                        onPressed: () async {
                          // كل إمكانيات الحظر بتظهر من البلاغ نفسه:
                          // مؤقت/دائم على الحساب أو حظر جهاز شامل،
                          // مع سبب الحظر وخيار قفل الدعم على المحظور.
                          await _showBanOptionsDialog(context, r);
                        },
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                        child: const Text('حظر المستخدم'),
                      ),
                    if (r.targetType != 'general') const SizedBox(width: 6),
                    if (r.targetType == 'user')
                      OutlinedButton(
                        onPressed: () async {
                          await _resolveWithReply(context, r, 'dismiss',
                              extraAction: () async {
                            await store.banFromGlobal(r.targetUserId);
                          });
                        },
                        child: Text('حظر من العالمي',
                            style: TextStyle(color: _txtC(context))),
                      ),
                    if (r.targetType == 'user') const SizedBox(width: 6),
                    TextButton(
                      onPressed: () async {
                        await _resolveWithReply(context, r, 'dismiss');
                      },
                      child:
                          const Text('تجاهل', style: TextStyle(color: _gold)),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

// ================= الإشعارات (لوحة الأدمن) =================

/// كل إشعارات التطبيق في مكان واحد: الأدمن الرئيسي والأدمن يقدروا
/// يحذفوا أي إشعار أو يمسحوا الكل، ويحلّوا المشكلة المرتبطة
/// بإشعار (التذكرة بتتحول لـ «تم الحل»). المشرف بيشوف بس.
class _NotificationsTab extends StatefulWidget {
  const _NotificationsTab({required this.store});

  final ChatStore store;

  @override
  State<_NotificationsTab> createState() => _NotificationsTabState();
}

/// حالة تبويب الإشعارات: نموذج إرسال إشعار جديد (عنوان + نص +
/// المستلم) + تبويبا «إشعاراتي» و«إشعارات الإدارة».
class _NotificationsTabState extends State<_NotificationsTab> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  String? _targetUserId; // null = للتطبيق كله، '__staff__' = للطاقم بس
  String? _muteUserId; // المستخدم المختار في تحكم قفل الإشعارات
  bool _forced = false;

  ChatStore get store => widget.store;

  /// هل اللي داخل يقدر يحذف إشعارات؟ المالك والأدمن بس —
  /// المشرف بيشوف الإشعارات من غير حذف.
  bool get _canDelete => isAdminUser(store.me);

  /// هل اللي داخل يقدر يبعت بث (للكل) أو إشعار إجباري؟ المالك
  /// والأدمن بس — المشرف بيبعت لشخص محدد بس ومن غير إجباري.
  bool get _canBroadcast =>
      canBroadcast(store.effectiveRole, store.activePermissions);

  @override
  void initState() {
    super.initState();
    // اللي مش مسموح له بالبث (المشرف) ما يبعتش للكل أصلاً —
    // فالافتراضي عنده أول مستخدم بدل «للكل» (قيمة الـ Dropdown
    // لازم تكون من العناصر المعروضة).
    if (!_canBroadcast && store.users.isNotEmpty) {
      _targetUserId = store.users.first.id;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifications = store.notifications;
    final unread = notifications.where((n) => !n.isRead).length;
    // قيمة المستلم في القائمة: «للكل» (null) للبث بس، وأول مستخدم
    // للي مش مسموح له بالبث — عشان قيمة الـ Dropdown لازم تكون
    // من العناصر المعروضة.
    final targetValue = _targetUserId ??
        (_canBroadcast
            ? null
            : (store.users.isNotEmpty ? store.users.first.id : null));
    // التبويب كله بيسكرول (النماذج + القايمة) — قبل كده كان Column
    // ثابت بقايمة Expanded جواه، فعلى الشاشات القصيرة كان بيعمل
    // overflow والنماذج بتطلع برّه الشاشة.
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'الإشعارات: ${notifications.length} • غير مقروء: $unread',
                      style: TextStyle(
                          color: _txtC(context), fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton(
                    // التبويب بيعرض كل إشعارات التطبيق مش الشخصية بس،
                    // فالزرار بيعلم الكل (القديم كان بيعلم الشخصية بس
                    // والعداد بيفضل > 0 والزرار يبان مش شغال).
                    onPressed: () async =>
                        store.markAllAdminNotificationsRead(),
                    child: const Text('تعليم الكل كمقروء',
                        style: TextStyle(color: _gold)),
                  ),
                if (_canDelete)
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: _cardC(context),
                          title: const Text('حذف كل الإشعارات؟',
                              style: TextStyle(color: _gold)),
                          content: Text(
                            'هتمسح كل إشعارات التطبيق نهائياً.',
                            style: TextStyle(color: _txtC(context)),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('حذف الكل',
                                  style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        final done = await store.adminClearAllNotifications();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    done ? 'تم حذف كل الإشعارات ✅' : 'مش مسموح')),
                          );
                        }
                      }
                    },
                    child: const Text('حذف الكل 🗑️',
                        style: TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
          // --- إرسال إشعار جديد: لشخص واحد بس أو للتطبيق كله ---
          _DarkCard(
            title: '📣 إرسال إشعار جديد',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _titleCtrl,
                  style: TextStyle(color: _txtC(context)),
                  decoration: InputDecoration(
                    labelText: 'عنوان الإشعار',
                    labelStyle: TextStyle(color: _mutC(context)),
                  ),
                ),
                TextField(
                  controller: _bodyCtrl,
                  style: TextStyle(color: _txtC(context)),
                  decoration: InputDecoration(
                    labelText: 'نص الإشعار',
                    labelStyle: TextStyle(color: _mutC(context)),
                  ),
                ),
                const SizedBox(height: 8),
                if (targetValue != null || _canBroadcast)
                  DropdownButton<String?>(
                    value: targetValue,
                    dropdownColor: _cardC(context),
                    style: TextStyle(color: _txtC(context)),
                    isExpanded: true,
                    items: [
                      // «للكل» للبث بس — مخفي عن المشرف.
                      if (_canBroadcast)
                        const DropdownMenuItem(
                            value: null, child: Text('👥 للتطبيق كله')),
                      const DropdownMenuItem(
                          value: '__staff__',
                          child: Text('👑 للطاقم بس (المشرفين والمالك)')),
                      ...store.users.map((u) => DropdownMenuItem(
                            value: u.id,
                            child: Text('👤 ${u.name} (@${u.username})'),
                          )),
                    ],
                    onChanged: (v) => setState(() => _targetUserId = v),
                  )
                else
                  Text('مفيش مستخدمين تبعت لهم.',
                      style: TextStyle(color: _mutC(context))),
                // الإشعار الإجباري صلاحية بث — مخفي عن المشرف.
                if (_canBroadcast)
                  SwitchListTile(
                    title: Text('إشعار إجباري 📢',
                        style: TextStyle(color: _txtC(context))),
                    subtitle: Text(
                      'يظهر في نص الشاشة بملء الشاشة فوق أي حاجة لحد ما المستخدم يقراه ويأكّد.',
                      style: TextStyle(color: _mutC(context)),
                    ),
                    value: _forced,
                    activeColor: _gold,
                    onChanged: (v) => setState(() => _forced = v),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final wasForced = _forced;
                      final isStaffAudience = _targetUserId == '__staff__';
                      final ok = await store.sendNotification(
                        title: _titleCtrl.text,
                        body: _bodyCtrl.text,
                        targetUserId: isStaffAudience ? null : _targetUserId,
                        forced: _forced,
                        category: isStaffAudience ? 'staff' : 'personal',
                      );
                      if (!mounted) return;
                      if (ok) {
                        _titleCtrl.clear();
                        _bodyCtrl.clear();
                        setState(() => _forced = false);
                        messenger.showSnackBar(
                          SnackBar(
                              content: Text(wasForced
                                  ? 'تم إرسال الإشعار الإجباري 📢'
                                  : isStaffAudience
                                      ? 'تم إرسال الإشعار للطاقم 👑'
                                      : 'تم إرسال الإشعار ✅')),
                        );
                      } else {
                        messenger.showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'مش قادر أبعت الإشعار — اكتب العنوان والنص')),
                        );
                      }
                    },
                    icon: const Icon(Icons.send),
                    label: Text(_targetUserId == '__staff__'
                        ? 'إرسال للطاقم 👑'
                        : _targetUserId == null
                            ? 'إرسال للكل'
                            : 'إرسال للشخص ده بس'),
                    style: ElevatedButton.styleFrom(backgroundColor: _gold),
                  ),
                ),
              ],
            ),
          ),
          // --- التحكم في الإشعارات: قفل عن الكل أو عن شخص معين ---
          _DarkCard(
            title: '🔇 التحكم في الإشعارات (قفل/فتح)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  title: Text('قفل الإشعارات عن الكل 🔇',
                      style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    'محدش من المستخدمين هيوصله إشعارات عادية (الإجباري وإشعارات الإدارة بيوصلوا دايماً).',
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: store.adminNotificationsOff,
                  activeColor: _gold,
                  onChanged: _canDelete
                      ? (v) async {
                          await store.setAdminNotificationsOff(v);
                        }
                      : null,
                ),
                Divider(color: _mutC(context)),
                const Text('قفل الإشعارات عن شخص معين:',
                    style: TextStyle(
                        color: _goldLight, fontWeight: FontWeight.bold)),
                DropdownButton<String?>(
                  value: _muteUserId,
                  dropdownColor: _cardC(context),
                  style: TextStyle(color: _txtC(context)),
                  isExpanded: true,
                  hint: Text('اختار مستخدم...',
                      style: TextStyle(color: _mutC(context))),
                  items: store.users
                      .map((u) => DropdownMenuItem(
                            value: u.id,
                            child: Text(
                                '${u.name}${u.notificationsMuted ? ' (مقفولة عنه 🔇)' : ''}'),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _muteUserId = v),
                ),
                if (_muteUserId != null)
                  Builder(
                    builder: (context) {
                      final target = store.userById(_muteUserId!);
                      return SwitchListTile(
                        title: Text('قفل الإشعارات عن ${target.name}',
                            style: TextStyle(color: _txtC(context))),
                        subtitle: Text(
                          'الإشعارات العادية مش هتوصله (الإجباري بيوصل دايماً).',
                          style: TextStyle(color: _mutC(context)),
                        ),
                        value: target.notificationsMuted,
                        activeColor: _gold,
                        onChanged: _canDelete
                            ? (v) async {
                                await store.setUserNotificationsMuted(
                                    target.id, v);
                              }
                            : null,
                      );
                    },
                  ),
                if (!_canDelete)
                  Text(
                    'المشرف بيشوف بس — القفل والحذف للأدمن والمالك.',
                    style: TextStyle(color: _mutC(context)),
                  ),
              ],
            ),
          ),
          // القايمة سلايفر كسول (1.5.3+47): صفوف الإشعارات بتتبني
          // لما تبان بس، مش كلها دفعة واحدة (الـ shrinkWrap القديم
          // كان بيبني كل الصفوف حتى اللي تحت).
          if (notifications.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text('مفيش إشعارات دلوقتي.',
                    style: TextStyle(color: _mutC(context))),
              ),
            )
            ],
          ),
        ),
        if (notifications.isNotEmpty)
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final n = notifications[index];
                final isTicket =
                    n.targetType == 'ticket' && n.targetId != null;
                SupportTicket? ticket;
                if (isTicket) {
                  for (final t in store.tickets) {
                    if (t.id == n.targetId) ticket = t;
                  }
                }
                return _DarkCard(
                  title: '${_kindIcon(n.kind)} ${n.title}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.body,
                          style: TextStyle(color: _txtC(context))),
                      const SizedBox(height: 4),
                      Text(
                        '${n.time.day}/${n.time.month} '
                        '${AppTheme.timeIsolate('${n.time.hour.toString().padLeft(2, '0')}:${n.time.minute.toString().padLeft(2, '0')}')} • '
                        '${n.isRead ? 'مقروء' : 'غير مقروء 🔴'}'
                        ' • ${n.category == 'staff' ? 'للطاقم 👑' : n.targetUserId == null ? 'للكل 👥' : 'لـ: ${store.userName(n.targetUserId!)} 👤'}'
                        '${n.isForced ? ' • إجباري 📢' : ''}'
                        '${ticket != null ? ' • تذكرة: ${ticket.title} (${ticketStatusLabel(ticket.status)})' : ''}',
                        style: TextStyle(
                            color: _mutC(context), fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (ticket != null &&
                              ticket.status != TicketStatus.resolved &&
                              ticket.status != TicketStatus.closed)
                            ElevatedButton(
                              onPressed: () async {
                                final ok = await store
                                    .resolveNotificationTicket(n.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(
                                    SnackBar(
                                        content: Text(ok
                                            ? 'تم حل المشكلة ✅'
                                            : 'مش قادر أحل المشكلة دي')),
                                  );
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green),
                              child: const Text('حل المشكلة ✅',
                                  style: TextStyle(color: Colors.white)),
                            ),
                          if (ticket != null) const SizedBox(width: 6),
                          if (_canDelete)
                            OutlinedButton(
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: _cardC(context),
                                    title: const Text('حذف الإشعار؟',
                                        style: TextStyle(color: _gold)),
                                    content: Text(n.title,
                                        style: TextStyle(
                                            color: _txtC(context))),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: const Text('حذف',
                                            style: TextStyle(
                                                color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await store.adminDeleteNotification(n.id);
                                }
                              },
                              child: const Text('حذف 🗑️',
                                  style: TextStyle(color: Colors.red)),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
              childCount: notifications.length,
            ),
          ),
      ],
    );
  }

  /// أيقونة نوع الإشعار في قايمة إشعارات الأدمن — نوع مش معروف
  /// بياخد الجرس الافتراضي 🔔 بدل ما يقع.
  String _kindIcon(String kind) {
    switch (kind) {
      case 'ticket':
        return '🎫';
      case 'badge':
        return '🏅';
      case 'system':
        return '⚙️';
      case 'forced':
        return '📣';
      default:
        return '🔔';
    }
  }
}

// ================= الأرشيف =================

/// تبويب «الأرشيف»: كل الرسايل المحفوظة/المؤرشفة في التطبيق مع
/// بحث وفلاتر (بالمرسل أو بالمحادثة) — الأدمن يقدر يسترجع أي
/// رسالة اتأرشفت أو يحذفها نهائياً من هنا.
class _ArchiveTab extends StatefulWidget {
  const _ArchiveTab({required this.store});

  final ChatStore store;

  @override
  State<_ArchiveTab> createState() => _ArchiveTabState();
}

/// حالة تبويب الأرشيف: نص البحث + فلتر المرسل + فلتر المحادثة.
class _ArchiveTabState extends State<_ArchiveTab> {
  String _q = '';
  String? _senderId;
  String? _convId;

  ChatStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    var msgs = filterArchiveMessages(
      conversations: store.conversations,
      senderId: _senderId,
      conversationId: _convId,
      query: _q.isEmpty ? null : _q,
    );
    msgs = msgs.reversed.toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              TextField(
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  hintText: 'ابحث في كل الرسائل...',
                  hintStyle: TextStyle(color: _mutC(context)),
                  prefixIcon: const Icon(Icons.search, color: _gold),
                  filled: true,
                  fillColor: _cardC(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String?>(
                      value: _senderId,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      hint: Text('كل المستخدمين',
                          style: TextStyle(color: _mutC(context))),
                      items: [
                        const DropdownMenuItem(
                            value: null, child: Text('كل المستخدمين')),
                        ...store.users.map((u) => DropdownMenuItem(
                              value: u.id,
                              child: Text(u.name),
                            )),
                      ],
                      onChanged: (v) => setState(() => _senderId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String?>(
                      value: _convId,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      hint: Text('كل المحادثات',
                          style: TextStyle(color: _mutC(context))),
                      items: [
                        const DropdownMenuItem(
                            value: null, child: Text('كل المحادثات')),
                        ...store.conversations.map((c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(store.displayTitle(c)),
                            )),
                      ],
                      onChanged: (v) => setState(() => _convId = v),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, color: _gold),
                    tooltip: 'تصدير كل الرسائل (نسخ)',
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: store.exportAllText()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('تم نسخ تصدير كل الرسائل ✅')),
                        );
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: msgs.isEmpty
              ? Center(
                  child: Text('مفيش رسائل مطابقة.',
                      style: TextStyle(color: _mutC(context))),
                )
              : ListView.builder(
                  itemCount: msgs.length,
                  itemBuilder: (context, index) {
                    final m = msgs[index];
                    Conversation? conv;
                    for (final c in store.conversations) {
                      if (c.messages.any((x) => x.id == m.id)) conv = c;
                    }
                    return Card(
                      color: _cardC(context),
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      child: ListTile(
                        title: Text(
                          '${m.senderName ?? store.userName(m.senderId)}'
                          '${m.isAnonymous ? ' 🕶️ (مجهول)' : ''}: ${m.displayText}',
                          style: TextStyle(color: _txtC(context)),
                        ),
                        subtitle: Text(
                          '${conv == null ? '' : store.displayTitle(conv)} • '
                          '${m.time.day}/${m.time.month} ${AppTheme.timeIsolate('${m.time.hour.toString().padLeft(2, '0')}:${m.time.minute.toString().padLeft(2, '0')}')}',
                          style: TextStyle(color: _mutC(context)),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (conv != null)
                              IconButton(
                                icon:
                                    const Icon(Icons.open_in_new, color: _gold),
                                tooltip: 'عرض المحادثة كاملة',
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ChatScreen(
                                          store: store, conversation: conv!),
                                    ),
                                  );
                                },
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              tooltip: 'حذف الرسالة',
                              onPressed: () async {
                                if (conv != null) {
                                  await store.deleteMessage(conv.id, m.id);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ================= المزايا =================

/// تبويب «المزايا»: فتح/قفل كل ميزة على مستوى التطبيق كله أو
/// لمستخدم معيّن، وطلبات فتح المزايا المعلّقة من المستخدمين
/// (قبول/رفض)، وإعدادات إنشاء المجموعات والثيمات — أي تغيير
/// هنا بيسمع فوراً عند المستخدمين.
class _FeaturesTab extends StatelessWidget {
  const _FeaturesTab({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final pendingRequests =
        store.featureRequests.where((r) => r.status == 'pending').toList();
    final decidedRequests =
        store.featureRequests.where((r) => r.status != 'pending').toList();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        // طلبات تفعيل المزايا — الموافقة بتفتح الميزة فوراً وتبعت إشعار
        // للمستخدم، والرفض بيبعتله إشعار بالرفض.
        _DarkCard(
          title: '📥 طلبات تفعيل المزايا (${pendingRequests.length} معلّقة)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (pendingRequests.isEmpty)
                Text('مفيش طلبات معلّقة دلوقتي.',
                    style: TextStyle(color: _mutC(context))),
              ...pendingRequests.map((r) => ListTile(
                    title: Text(
                        '${r.userName} طلب "${AppConstants.featureNames[r.feature] ?? r.feature}"',
                        style: TextStyle(color: _txtC(context))),
                    subtitle: Text(
                        'من ${r.createdAt.day}/${r.createdAt.month} — مستني ردك — اضغط على الصف عشان تشوف التذكرة',
                        style: TextStyle(color: _mutC(context))),
                    // الضغط على الصف: يفتح تذكرة الدعم المرتبطة
                    // (فيها رسالة توضيحية كاملة وزر القرار).
                    onTap: () async {
                      if (r.ticketId == null) return;
                      final ticket = store.tickets
                          .where((t) => t.id == r.ticketId)
                          .firstOrNull;
                      if (ticket == null || !context.mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TicketDetailsScreen(
                              store: store, ticket: ticket),
                        ),
                      );
                    },
                    trailing: TextButton.icon(
                      onPressed: () async {
                        await showFeatureRequestDecisionDialog(
                            context, store, r);
                      },
                      icon: const Icon(Icons.reply, color: _gold),
                      label: const Text('الرد 💬',
                          style: TextStyle(color: _gold)),
                    ),
                  )),
              if (decidedRequests.isNotEmpty) ...[
                Divider(color: _mutC(context)),
                ...decidedRequests.take(5).map((r) => ListTile(
                      dense: true,
                      title: Text(
                          '${r.userName} — ${AppConstants.featureNames[r.feature] ?? r.feature}',
                          style:
                              TextStyle(color: _mutC(context), fontSize: 13)),
                      trailing: Text(
                          r.status == 'approved'
                              ? 'اتقبل ✅'
                              : r.status == 'ignored'
                                  ? 'اتجاهل ⏭️'
                                  : 'اترفض ❌',
                          style:
                              TextStyle(color: _mutC(context), fontSize: 12)),
                    )),
              ],
            ],
          ),
        ),
        // إنشاء المجموعات — تحكم مخصص: فتح/قفل للكل + مين يقدر ينشئ.
        _DarkCard(
          title: '👥 إنشاء المجموعات — تحكم مخصص',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                title: Text('إنشاء المجموعات مفتوح للكل',
                    style: TextStyle(color: _txtC(context))),
                subtitle: Text(
                  (store.globalFeatures[AppConstants.featureGroups] ?? true)
                      ? 'أي مستخدم يقدر ينشئ مجموعة ✅'
                      : 'مقفول للكل 🔒 — المستخدمين يقدروا يطلبوا التفعيل',
                  style: TextStyle(color: _mutC(context)),
                ),
                value: store.globalFeatures[AppConstants.featureGroups] ?? true,
                activeColor: _gold,
                onChanged: (v) async {
                  await store.setGlobalFeature(AppConstants.featureGroups, v);
                },
              ),
              Divider(color: _mutC(context)),
              const Text('مين يقدر ينشئ مجموعة؟',
                  style: TextStyle(
                      color: _goldLight, fontWeight: FontWeight.bold)),
              ...store.users.map((u) {
                final staff = isStaffUser(u);
                return SwitchListTile(
                  title: Text(u.name, style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    staff
                        ? 'طاقم — يقدر ينشئ مجموعات دايماً 👑'
                        : (store.hasFeature(u, AppConstants.featureGroups)
                            ? 'يقدر ينشئ مجموعات ✅'
                            : 'مقفول عنده 🔒'),
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: store.hasFeature(u, AppConstants.featureGroups),
                  activeColor: _gold,
                  onChanged: staff
                      ? null
                      : (v) async {
                          await store.setUserFeature(
                              u.id, AppConstants.featureGroups, v);
                        },
                );
              }),
            ],
          ),
        ),
        _DarkCard(
          title: '🔓 المزايا العامة (للتطبيق كله)',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        await store.setGlobalFeatures(value: true);
                      },
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green),
                      child: const Text('فك الكل ✅'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        await store.setGlobalFeatures(value: false);
                      },
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      child: const Text('قفل الكل 🔒'),
                    ),
                  ),
                ],
              ),
              ...AppConstants.allFeatures.map((f) {
                final on = store.globalFeatures[f] ?? true;
                return SwitchListTile(
                  title: Text(AppConstants.featureNames[f] ?? f,
                      style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    on ? 'مفتوحة للكل' : 'مقفولة — الأدمن يفتحها لواحد واحد',
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: on,
                  activeColor: _gold,
                  onChanged: (v) async {
                    await store.setGlobalFeature(f, v);
                  },
                );
              }),
            ],
          ),
        ),
        // متجر الثيمات — تحكم مخصص زي المجموعات: فتح/قفل للكل + لكل شخص.
        _DarkCard(
          title: '🎨 متجر الثيمات — تحكم مخصص',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                title: Text('متجر الثيمات مفتوح للكل',
                    style: TextStyle(color: _txtC(context))),
                subtitle: Text(
                  (store.globalFeatures[AppConstants.featureCustomTheme] ??
                          true)
                      ? 'كل المستخدمين يقدروا يغيّروا لون التطبيق وشكل الفقاعات ✅'
                      : 'مقفول للكل 🔒 — المستخدم بيشوف "مقفول" ويقدر يطلب التفعيل',
                  style: TextStyle(color: _mutC(context)),
                ),
                value: store.globalFeatures[AppConstants.featureCustomTheme] ??
                    true,
                activeColor: _gold,
                onChanged: (v) async {
                  await store.setGlobalFeature(
                      AppConstants.featureCustomTheme, v);
                },
              ),
              Divider(color: _mutC(context)),
              const Text('مين يقدر يستخدم المتجر؟',
                  style: TextStyle(
                      color: _goldLight, fontWeight: FontWeight.bold)),
              ...store.users.map((u) {
                final staff = isStaffUser(u);
                return SwitchListTile(
                  title: Text(u.name, style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    staff
                        ? 'طاقم — المتجر مفتوح ليه دايماً 👑'
                        : (store.hasFeature(u, AppConstants.featureCustomTheme)
                            ? 'يقدر يستخدم المتجر ✅'
                            : 'المتجر مقفول عنده 🔒'),
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: store.hasFeature(u, AppConstants.featureCustomTheme),
                  activeColor: _gold,
                  onChanged: staff
                      ? null
                      : (v) async {
                          await store.setUserFeature(
                              u.id, AppConstants.featureCustomTheme, v);
                        },
                );
              }),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '💡 للتحكم في ميزة لشخص معين أو مجموعة: من تبويب "المستخدمون" (مزايا المستخدم) أو "المجموعات" (مزايا المجموعة). أي تغيير بيسمع فوراً عند المستخدم مع رسالة وإشعار "اتفتحت لك ميزة كذا".',
            style: TextStyle(color: _mutC(context)),
          ),
        ),
      ],
    );
  }
}

// ================= الشارات =================

/// تبويب «الشارات»: إنشاء شارة جديدة (اسم/أيقونة/لون/إطار فخم
/// والمزايا اللي بتفتحها) وتعديل وحذف الشارات، ومنح شارة
/// لمستخدم أو سحبها منه.
class _BadgesTab extends StatefulWidget {
  const _BadgesTab({required this.store});

  final ChatStore store;

  @override
  State<_BadgesTab> createState() => _BadgesTabState();
}

/// حالة تبويب الشارات: نموذج إنشاء شارة جديدة (الاسم والأيقونة
/// واللون والإطار والمزايا اللي بتفتحها).
class _BadgesTabState extends State<_BadgesTab> {
  final _name = TextEditingController();
  final _conditionValueCtrl = TextEditingController();
  final _extraLimitCtrl = TextEditingController();
  final _scroll = ScrollController();
  String _icon = '🏅';
  int _color = 0xFFFFA000;
  String _shape = 'star';
  String _condition = 'manual';
  int _conditionValue = 0;
  // مزايا الشارة (اللي بتفتحها لصاحبها) + ستايل الاسم + حد الرسايل.
  Map<String, bool> _perks = {
    'sendImages': false,
    'createGroups': false,
    'voiceMessages': false,
    'prioritySupport': false,
  };
  String _nameStyle = 'normal';
  int _extraMessageLimit = 0;
  // معرّف الشارة اللي بتتعدل — null يعني وضع الإنشاء.
  String? _editingId;

  ChatStore get store => widget.store;

  /// ألوان الشارة (نفس فكرة منتقي الألوان في الإعدادات).
  static const _badgeColors = [
    0xFFFFA000,
    0xFFFFC107,
    0xFF1565C0,
    0xFF6A1B9A,
    0xFFC62828,
    0xFF2E7D32,
    0xFFE65100,
    0xFF00897B,
  ];

  /// أسامي مزايا الشارة بالعربي (مفاتيحها زي `BadgeDef.perks`).
  static const _perkLabels = {
    'sendImages': 'إرسال الصور 🖼️',
    'createGroups': 'إنشاء مجموعات 👥',
    'voiceMessages': 'رسايل صوتية 🎤',
    'prioritySupport': 'دعم ذو أولوية ⭐',
  };

  @override
  void dispose() {
    _name.dispose();
    _conditionValueCtrl.dispose();
    _extraLimitCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// بيبني `BadgeDef` من حقول النموذج الحالية (بنفس المعرّف
  /// لو في وضع التعديل، أو معرّف جديد لو في وضع الإنشاء).
  BadgeDef _badgeFromForm() => BadgeDef(
        id: _editingId ?? 'b_${DateTime.now().millisecondsSinceEpoch}',
        name: _name.text.trim(),
        icon: _icon,
        colorValue: _color,
        shape: _shape,
        conditionType: _condition,
        conditionValue: _conditionValue,
        perks: {..._perks},
        extraMessageLimit: _extraMessageLimit,
        nameStyle: _nameStyle,
      );

  /// بيملى النموذج ببيانات شارة موجودة (وضع التعديل) وبيطلع
  /// لأول القايمة عشان النموذج يبان.
  void _fillBadgeForm(BadgeDef b) {
    setState(() {
      _editingId = b.id;
      _name.text = b.name;
      _icon = b.icon;
      _color = b.colorValue;
      _shape = b.shape;
      _condition = b.conditionType;
      _conditionValue = b.conditionValue;
      _conditionValueCtrl.text = '${b.conditionValue}';
      _perks = {...b.perks};
      _nameStyle = b.nameStyle;
      _extraMessageLimit = b.extraMessageLimit;
      _extraLimitCtrl.text = '${b.extraMessageLimit}';
    });
    _scroll.animateTo(0,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  /// بيرجع النموذج لوضع الإنشاء الفاضي.
  void _resetBadgeForm() {
    setState(() {
      _editingId = null;
      _name.clear();
      _icon = '🏅';
      _color = 0xFFFFA000;
      _shape = 'star';
      _condition = 'manual';
      _conditionValue = 0;
      _conditionValueCtrl.clear();
      _perks = {
        'sendImages': false,
        'createGroups': false,
        'voiceMessages': false,
        'prioritySupport': false,
      };
      _nameStyle = 'normal';
      _extraMessageLimit = 0;
      _extraLimitCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: _editingId == null ? '➕ إنشاء شارة جديدة' : '✏️ تعديل شارة',
          child: Column(
            children: [
              TextField(
                controller: _name,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'اسم الشارة',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: _icon,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const ['🏅', '⭐', '👑', '🛡️', '🔥', '✅', '🎖️']
                          .map(
                              (e) => DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setState(() => _icon = v ?? '🏅'),
                    ),
                  ),
                  Expanded(
                    child: DropdownButton<String>(
                      value: _shape,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'star', child: Text('نجمة')),
                        DropdownMenuItem(value: 'crown', child: Text('تاج')),
                        DropdownMenuItem(value: 'shield', child: Text('درع')),
                        DropdownMenuItem(value: 'flame', child: Text('لهب')),
                      ],
                      onChanged: (v) => setState(() => _shape = v ?? 'star'),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: _condition,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                            value: 'manual', child: Text('منح يدوي من الأدمن')),
                        DropdownMenuItem(
                            value: 'messages', child: Text('عدد رسائل')),
                        DropdownMenuItem(
                            value: 'days', child: Text('مدة عضوية')),
                      ],
                      onChanged: (v) =>
                          setState(() => _condition = v ?? 'manual'),
                    ),
                  ),
                  if (_condition != 'manual')
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _conditionValueCtrl,
                        style: TextStyle(color: _txtC(context)),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'القيمة',
                          labelStyle: TextStyle(color: _mutC(context)),
                        ),
                        onChanged: (v) =>
                            _conditionValue = int.tryParse(v) ?? 0,
                      ),
                    ),
                ],
              ),
              // منتقي لون الشارة (دواير ملونة زي منتقي الإعدادات).
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Text('لون الشارة:',
                    style: TextStyle(color: _txtC(context))),
              ),
              Wrap(
                spacing: 8,
                children: _badgeColors.map((c) {
                  return GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: _color == c
                            ? Border.all(color: _gold, width: 3)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              // مزايا الشارة: اللي بتفتحها لصاحبها.
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('المزايا اللي بتفتحها الشارة:',
                    style: TextStyle(
                        color: _goldLight, fontWeight: FontWeight.bold)),
              ),
              ..._perkLabels.entries.map((e) => CheckboxListTile(
                    title: Text(e.value,
                        style: TextStyle(color: _txtC(context))),
                    value: _perks[e.key] ?? false,
                    activeColor: _gold,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) =>
                        setState(() => _perks[e.key] = v ?? false),
                  )),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: _nameStyle,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                            value: 'normal', child: Text('اسم عادي')),
                        DropdownMenuItem(
                            value: 'gold', child: Text('اسم ذهبي')),
                        DropdownMenuItem(
                            value: 'glow', child: Text('اسم متوهج')),
                      ],
                      onChanged: (v) =>
                          setState(() => _nameStyle = v ?? 'normal'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: _extraLimitCtrl,
                      style: TextStyle(color: _txtC(context)),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'رسايل إضافية/دقيقة',
                        labelStyle: TextStyle(color: _mutC(context)),
                      ),
                      onChanged: (v) =>
                          _extraMessageLimit = int.tryParse(v) ?? 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        if (_name.text.trim().isEmpty) return;
                        if (_editingId == null) {
                          await store.createBadge(_badgeFromForm());
                        } else {
                          await store.updateBadge(_badgeFromForm());
                        }
                        _resetBadgeForm();
                      },
                      style:
                          ElevatedButton.styleFrom(backgroundColor: _gold),
                      child: Text(
                        _editingId == null
                            ? 'إنشاء الشارة'
                            : 'حفظ التعديلات 💾',
                        style: const TextStyle(color: Colors.black),
                      ),
                    ),
                  ),
                  if (_editingId != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _resetBadgeForm,
                        child: Text('إلغاء التعديل',
                            style: TextStyle(color: _txtC(context))),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        ...store.badgeDefs.map((b) {
          return _DarkCard(
            title: '${b.icon} ${b.name} — ${b.conditionLabel}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المزايا المرتبطة: ${b.perks.entries.where((e) => e.value).map((e) => AppConstants.featureNames[e.key] ?? e.key).join('، ')}',
                  style: TextStyle(color: _mutC(context)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final userId = await showDialog<String>(
                            context: context,
                            builder: (ctx) => SimpleDialog(
                              backgroundColor: _cardC(context),
                              title: const Text('منح الشارة لـ...',
                                  style: TextStyle(color: _gold)),
                              children: store.users
                                  .map((u) => SimpleDialogOption(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(u.id),
                                        child: Text(u.name,
                                            style: TextStyle(
                                                color: _txtC(context))),
                                      ))
                                  .toList(),
                            ),
                          );
                          if (userId != null) {
                            await store.grantBadge(userId, b.id);
                          }
                        },
                        child: Text('منح لمستخدم',
                            style: TextStyle(color: _txtC(context))),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final userId = await showDialog<String>(
                            context: context,
                            builder: (ctx) => SimpleDialog(
                              backgroundColor: _cardC(context),
                              title: const Text('سحب الشارة من...',
                                  style: TextStyle(color: _gold)),
                              children: store.users
                                  .where((u) => u.badgeIds.contains(b.id))
                                  .map((u) => SimpleDialogOption(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(u.id),
                                        child: Text(u.name,
                                            style: TextStyle(
                                                color: _txtC(context))),
                                      ))
                                  .toList(),
                            ),
                          );
                          if (userId != null) {
                            await store.revokeBadge(userId, b.id);
                          }
                        },
                        child: Text('سحب من مستخدم',
                            style: TextStyle(color: _txtC(context))),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        // تعديل الشارة: بيملى النموذج اللي فوق ببياناتها
                        // والحفظ بيكون بـ updateBadge (نفس المعرّف).
                        onPressed: () => _fillBadgeForm(b),
                        child: Text('تعديل ✏️',
                            style: TextStyle(color: _txtC(context))),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => store.deleteBadge(b.id),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

// ================= النقاط والمكافآت =================

/// تبويب «النقاط والمكافآت»: قواعد كسب النقاط (رسالة/دخول يومي/
/// مجموعة/شارة + حد يومي)، ولوحة المتصدرين بالنقاط مع تعديل يدوي
/// لنقاط أي مستخدم (منح/خصم بسبب)، وإنشاء مكافآت (شارة أو ميزة)
/// بسعر بالنقاط يقدر المستخدم يستبدلها.
class _PointsRewardsTab extends StatefulWidget {
  const _PointsRewardsTab({required this.store});

  final ChatStore store;

  @override
  State<_PointsRewardsTab> createState() => _PointsRewardsTabState();
}

/// حالة تبويب النقاط والمكافآت: نموذج مكافأة جديدة + حقول
/// قواعد النقاط (بتتملي من إعدادات الـ `store` الحالية).
class _PointsRewardsTabState extends State<_PointsRewardsTab> {
  ChatStore get store => widget.store;

  // نموذج إنشاء مكافأة جديدة.
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _cost = TextEditingController();
  String _icon = '🎁';
  String _type = 'badge'; // 'badge' = شارة، 'feature' = ميزة
  String? _value; // معرّف الشارة أو مفتاح الميزة

  // إعدادات قواعد النقاط.
  late final TextEditingController _perMessage;
  late final TextEditingController _dailyLogin;
  late final TextEditingController _perGroup;
  late final TextEditingController _perBadge;
  late final TextEditingController _dailyCap;

  @override
  void initState() {
    super.initState();
    _perMessage = TextEditingController(text: '${store.pointsPerMessage}');
    _dailyLogin = TextEditingController(text: '${store.pointsDailyLogin}');
    _perGroup = TextEditingController(text: '${store.pointsPerGroup}');
    _perBadge = TextEditingController(text: '${store.pointsPerBadge}');
    _dailyCap =
        TextEditingController(text: '${store.pointsMessageDailyCap}');
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _cost.dispose();
    _perMessage.dispose();
    _dailyLogin.dispose();
    _perGroup.dispose();
    _perBadge.dispose();
    _dailyCap.dispose();
    super.dispose();
  }

  /// بيقرأ رقم من حقل نصي؛ لو الكتابة مش رقم بيرجّع `fallback`
  /// بدل ما يرمي استثناء — عشان حقل فاضي أو فيه حروف ما يكسرش الحفظ.
  int _num(TextEditingController c, int fallback) =>
      int.tryParse(c.text.trim()) ?? fallback;

  /// رسالة تأكيد/خطأ صغيرة تحت في الشاشة.
  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// وصف المكافأة اللي بتتفتح باستبدالها: اسم الشارة أو اسم الميزة
  /// — لو الشارة اتحذفت بعد إنشاء المكافأة بيقول كده بدل ما يقع.
  String _rewardValueLabel(Reward r) {
    if (r.rewardType == 'badge') {
      final badge =
          store.badgeDefs.where((b) => b.id == r.rewardValue).firstOrNull;
      return badge == null ? 'شارة (اتحذفت؟)' : 'شارة: ${badge.name}';
    }
    return 'ميزة: ${AppConstants.featureNames[r.rewardValue] ?? r.rewardValue}';
  }

  /// ديالوج تعديل نقاط مستخدم يدوياً: المقدار بالموجب منح وبالسالب
  /// خصم، والسبب بيتسجّل مع التعديل — مقدار صفر بيتجاهل من غير
  /// ما يعمل حاجة (ما يستهلش تسجيل).
  Future<void> _adjustDialog(ChatUser user) async {
    final amount = TextEditingController(text: '10');
    final reason = TextEditingController(text: 'منحة من الأدمن');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardC(context),
        title: Text(
          'تعديل نقاط ${user.name}',
          style: TextStyle(color: _txtC(context)),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              style: TextStyle(color: _txtC(context)),
              decoration: InputDecoration(
                labelText: 'المقدار (موجب = منح، سالب = خصم)',
                labelStyle: TextStyle(color: _mutC(context)),
              ),
            ),
            TextField(
              controller: reason,
              style: TextStyle(color: _txtC(context)),
              decoration: InputDecoration(
                labelText: 'السبب',
                labelStyle: TextStyle(color: _mutC(context)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تنفيذ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final delta = int.tryParse(amount.text.trim()) ?? 0;
    if (delta == 0) return;
    final why =
        reason.text.trim().isEmpty ? 'تعديل من الأدمن' : reason.text.trim();
    await store.adjustPoints(user.id, delta, why);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final sortedUsers = [...store.users]
      ..sort((a, b) => b.points.compareTo(a.points));
    final valueOptions = _type == 'badge'
        ? store.badgeDefs
            .map((b) => (value: b.id, label: b.name))
            .toList()
        : AppConstants.featureNames.entries
            .map((e) => (value: e.key, label: e.value))
            .toList();
    final effectiveValue =
        valueOptions.any((o) => o.value == _value) ? _value : null;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: '⚙️ قواعد النقاط',
          child: Column(
            children: [
              _numberField(_perMessage, 'نقاط كل رسالة'),
              _numberField(_dailyLogin, 'مكافأة الدخول اليومي'),
              _numberField(_perGroup, 'نقاط إنشاء مجموعة'),
              _numberField(_perBadge, 'نقاط الحصول على شارة'),
              _numberField(_dailyCap, 'أقصى نقاط رسايل في اليوم'),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    await store.setPointsSettings(
                      perMessage: _num(_perMessage, store.pointsPerMessage),
                      dailyLogin: _num(_dailyLogin, store.pointsDailyLogin),
                      perGroup: _num(_perGroup, store.pointsPerGroup),
                      perBadge: _num(_perBadge, store.pointsPerBadge),
                      dailyCap:
                          _num(_dailyCap, store.pointsMessageDailyCap),
                    );
                    _snack('قواعد النقاط اتحفظت ✅');
                  },
                  child: const Text('حفظ القواعد 💾'),
                ),
              ),
            ],
          ),
        ),
        _DarkCard(
          title: '➕ إنشاء مكافأة جديدة',
          child: Column(
            children: [
              TextField(
                controller: _title,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'اسم المكافأة',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              TextField(
                controller: _desc,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'وصف قصير (اختياري)',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cost,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: _txtC(context)),
                      decoration: InputDecoration(
                        labelText: 'التكلفة بالنقاط',
                        labelStyle: TextStyle(color: _mutC(context)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String>(
                      value: _icon,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const ['🎁', '⭐', '🏅', '👑', '🎤', '🖼️', '💎', '🔥']
                          .map((e) =>
                              DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setState(() => _icon = v ?? '🎁'),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: _type,
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'badge', child: Text('شارة 🏅')),
                        DropdownMenuItem(value: 'feature', child: Text('ميزة 🔓')),
                      ],
                      onChanged: (v) => setState(() {
                        _type = v ?? 'badge';
                        _value = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String>(
                      value: effectiveValue,
                      hint: Text(
                        'اختار...',
                        style: TextStyle(color: _mutC(context)),
                      ),
                      dropdownColor: _cardC(context),
                      style: TextStyle(color: _txtC(context)),
                      isExpanded: true,
                      items: valueOptions
                          .map((o) => DropdownMenuItem(
                              value: o.value, child: Text(o.label)))
                          .toList(),
                      onChanged: (v) => setState(() => _value = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final title = _title.text.trim();
                    final cost = int.tryParse(_cost.text.trim()) ?? 0;
                    if (title.isEmpty || cost <= 0 || _value == null) {
                      _snack('كمّل البيانات: الاسم والتكلفة والشارة/الميزة ⚠️');
                      return;
                    }
                    final ok = await store.createReward(
                      Reward(
                        id: 'r_${DateTime.now().millisecondsSinceEpoch}',
                        title: title,
                        description: _desc.text.trim(),
                        icon: _icon,
                        cost: cost,
                        rewardType: _type,
                        rewardValue: _value!,
                      ),
                    );
                    if (!ok) {
                      _snack('مش قادر أنشئ المكافأة — اتأكد من الصلاحية ⚠️');
                      return;
                    }
                    _title.clear();
                    _desc.clear();
                    _cost.clear();
                    setState(() => _value = null);
                    _snack('المكافأة اتضافت 🎁');
                  },
                  child: const Text('إنشاء المكافأة 🎁'),
                ),
              ),
            ],
          ),
        ),
        _DarkCard(
          title: '🎁 المكافآت (${store.rewards.length})',
          child: store.rewards.isEmpty
              ? Text(
                  'لسه مفيش مكافآت — أنشئ أول واحدة من فوق 👆',
                  style: TextStyle(color: _mutC(context)),
                )
              : Column(
                  children: [
                    for (final r in store.rewards)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Text(r.icon,
                            style: const TextStyle(fontSize: 26)),
                        title: Text(
                          r.title,
                          style: TextStyle(color: _txtC(context)),
                        ),
                        subtitle: Text(
                          '${r.cost} نقطة • ${_rewardValueLabel(r)}${r.isActive ? '' : ' • ⏸️ متوقفة'}',
                          style: TextStyle(color: _mutC(context)),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: r.isActive,
                              activeColor: _gold,
                              onChanged: (_) async {
                                await store.toggleReward(r.id);
                                if (mounted) setState(() {});
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete,
                                  color: Colors.red),
                              onPressed: () async {
                                // تأكيد قبل الحذف (كانت ضغطة واحدة
                                // بتمسح المكافأة من غير رجعة).
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: _cardC(context),
                                    title: const Text('حذف المكافأة؟',
                                        style: TextStyle(color: _gold)),
                                    content: Text(
                                      'هتتحذف "${r.title}" نهائياً — والمستخدمين مش هيقدروا يستبدلوها تاني.',
                                      style:
                                          TextStyle(color: _txtC(context)),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('إلغاء'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: const Text('حذف',
                                            style:
                                                TextStyle(color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await store.deleteReward(r.id);
                                  if (mounted) setState(() {});
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        _DarkCard(
          title: '👥 نقاط المستخدمين (المتصدرون أولاً)',
          child: Column(
            children: [
              for (final u in sortedUsers)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: _gold,
                    child: Text(
                      u.initial,
                      style: const TextStyle(color: Colors.black),
                    ),
                  ),
                  title: Text(
                    u.name,
                    style: TextStyle(color: _txtC(context)),
                  ),
                  subtitle: Text(
                    '${u.points} نقطة • مستوى ${pointsLevel(u.points).label} ${pointsLevel(u.points).icon}',
                    style: TextStyle(color: _mutC(context)),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Colors.green),
                        tooltip: '+10 نقاط',
                        onPressed: () async {
                          await store.adjustPoints(
                              u.id, 10, 'منحة سريعة من الأدمن');
                          if (mounted) setState(() {});
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle,
                            color: Colors.red),
                        tooltip: '-10 نقاط',
                        onPressed: () async {
                          await store.adjustPoints(
                              u.id, -10, 'خصم سريع من الأدمن');
                          if (mounted) setState(() {});
                        },
                      ),
                      IconButton(
                        icon:
                            Icon(Icons.edit, color: _mutC(context)),
                        tooltip: 'تعديل مخصص',
                        onPressed: () => _adjustDialog(u),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _DarkCard(
          title: '🧾 آخر الاستبدالات',
          child: store.redemptionLog.isEmpty
              ? Text(
                  'لسه محدش استبدل مكافأة.',
                  style: TextStyle(color: _mutC(context)),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in store.redemptionLog)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${store.userName(e.userId)}: ${e.reason} (${e.amount} نقطة)',
                          style: TextStyle(color: _txtC(context)),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  /// حقل رقم في نموذج إنشاء المكافأة (السعر بالنقاط مثلاً).
  Widget _numberField(TextEditingController c, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: c,
        keyboardType: TextInputType.number,
        style: TextStyle(color: _txtC(context)),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: _mutC(context)),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

// ================= الدعوات (صفحة كاملة مستقلة) =================

/// صفحة الدعوات الكاملة: كل حاجة عن الدعوات متجمعة هنا وبتتدار منفصلة:
/// 1) إعدادات الدخول بالدعوة: إجباري (لازم كود) أو مفتوح (أي حد ينشئ حساب).
/// 2) إنشاء كود دعوة جديد بمزايا وشارة وانتهاء وعدد استخدامات.
/// 3) كل أكواد الدعوة: تعديل/إيقاف/حذف/نسخ + مين استخدم كل كود.
/// 4) أكواد الأدمن لمرة واحدة (للسوبر أدمن بس): توليد وحذف ونسخ.
/// 5) المستخدمين اللي دخلوا بدعوة (بأي كود دخلوا).
/// الصفحة دي ظاهرة للمالك والأدمن والمشرف؛ المشرف يقدر يقلّب
/// إجبارية الدعوة ويشوف الأكواد، لكن إنشاء/تعديل/حذف الأكواد للأدمن بس.
class _InvitesTab extends StatefulWidget {
  const _InvitesTab({required this.store});

  final ChatStore store;

  @override
  State<_InvitesTab> createState() => _InvitesTabState();
}

/// حالة تبويب الدعوات: نموذج كود جديد (استخدامات/انتهاء/مزايا/
/// شارة) + الكود اللي اتولّد أخيراً عشان يتنسخ.
class _InvitesTabState extends State<_InvitesTab> {
  final _usesCtrl = TextEditingController(text: '10');
  int? _expiryDays; // null = من غير انتهاء
  final Map<String, bool> _perks = {};
  String? _badgeId;
  String? _createdCode;
  String? _createdAdminCode;
  // --- نموذج تصريح دخول مؤقت جديد ---
  final Map<String, bool> _grantPerms = {};
  int _grantUses = 1; // 1 | 5 | 0 (غير محدود)
  int? _grantExpiryHours; // null = علطول (لحد الإلغاء)
  String? _createdGrantCode;

  ChatStore get store => widget.store;
  bool get _isSuper => store.me.role == UserRole.superAdmin;
  /// هل الدور الحالي يقدر يدير الأكواد (إنشاء/تعديل/حذف)؟
  /// المشرف بيشوف الأكواد بس — الإدارة للأدمن والمالك بس.
  bool get _canManage =>
      canManageInvites(store.effectiveRole, store.activePermissions);

  @override
  void dispose() {
    _usesCtrl.dispose();
    super.dispose();
  }

  /// اسم الشارة المربوطة بكود من معرّفها — لو اتحذفت الشارة
  /// بعد كده بيقول «شارة محذوفة» بدل ما يعرض معرّف غريب.
  String _badgeName(String? id) {
    if (id == null) return 'من غير شارة';
    for (final b in store.badgeDefs) {
      if (b.id == id) return '${b.icon} ${b.name}';
    }
    return 'شارة محذوفة';
  }

  /// إنشاء كود دعوة جديد بالمزايا والشارة والانتهاء اللي الأدمن
  /// اختارهم — عدد الاستخدامات أقل من 1 بيتثبّت على 1، ولو الدور
  /// الحالي مش مسموح له بيرجع `null` وبنعرض «مش مسموح».
  Future<void> _createCode() async {
    final uses = int.tryParse(_usesCtrl.text.trim()) ?? 10;
    final code = await store.generateInviteCode(
      maxUses: uses < 1 ? 1 : uses,
      features: Map<String, bool>.from(_perks),
      badgeId: _badgeId,
      expiresAt: _expiryDays == null
          ? null
          : DateTime.now().add(Duration(days: _expiryDays!)),
    );
    if (!mounted) return;
    if (code == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مش مسموح — إدارة الأكواد للأدمن بس')),
      );
      return;
    }
    setState(() => _createdCode = code.code);
  }

  /// تعديل كود دعوة موجود: عدد الاستخدامات والمزايا والشارة
  /// والانتهاء — الانتهاء فيه 3 حالات: «زي ما هو» (بنسيب التاريخ
  /// القديم)، «من غير انتهاء» (بنمسحه)، أو عدد أيام من النهاردة.
  Future<void> _editCode(InviteCode c) async {
    final usesCtrl = TextEditingController(text: c.maxUses.toString());
    String expiryChoice = 'keep'; // keep | none | 7 | 30 | 90
    String? badgeId = c.badgeId;
    final perks = Map<String, bool>.from(c.features);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: _cardC(context),
          title: Text('تعديل ${c.code}', style: const TextStyle(color: _gold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: usesCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: _txtC(context)),
                  decoration: InputDecoration(
                    labelText: 'عدد الاستخدامات المسموح',
                    labelStyle: TextStyle(color: _mutC(context)),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: expiryChoice,
                  dropdownColor: _cardC(context),
                  style: TextStyle(color: _txtC(context)),
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                        value: 'keep', child: Text('الانتهاء: زي ما هو')),
                    DropdownMenuItem(
                        value: 'none', child: Text('الانتهاء: من غير انتهاء')),
                    DropdownMenuItem(
                        value: '7', child: Text('الانتهاء: بعد 7 أيام')),
                    DropdownMenuItem(
                        value: '30', child: Text('الانتهاء: بعد 30 يوم')),
                    DropdownMenuItem(
                        value: '90', child: Text('الانتهاء: بعد 90 يوم')),
                  ],
                  onChanged: (v) => setDlg(() => expiryChoice = v ?? 'keep'),
                ),
                DropdownButton<String?>(
                  value: badgeId,
                  dropdownColor: _cardC(context),
                  style: TextStyle(color: _txtC(context)),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('من غير شارة مبدئية')),
                    ...store.badgeDefs.map((b) => DropdownMenuItem(
                          value: b.id,
                          child: Text('${b.icon} ${b.name}'),
                        )),
                  ],
                  onChanged: (v) => setDlg(() => badgeId = v),
                ),
                const SizedBox(height: 8),
                Text('المزايا اللي الكود بيفتحها:',
                    style: TextStyle(
                        color: _txtC(context), fontWeight: FontWeight.bold)),
                ...AppConstants.featureNames.entries.map(
                  (e) => CheckboxListTile(
                    title:
                        Text(e.value, style: TextStyle(color: _txtC(context))),
                    value: perks[e.key] ?? false,
                    activeColor: _gold,
                    onChanged: (v) => setDlg(() => perks[e.key] = v ?? false),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: _gold),
              child: const Text('حفظ', style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final days = int.tryParse(expiryChoice);
      await store.updateInviteCode(
        c.id,
        features: perks,
        badgeId: badgeId,
        clearBadge: badgeId == null,
        maxUses: int.tryParse(usesCtrl.text.trim()) ?? c.maxUses,
        expiresAt:
            days == null ? null : DateTime.now().add(Duration(days: days)),
        clearExpiry: expiryChoice == 'none',
      );
      if (mounted) setState(() {});
    }
    usesCtrl.dispose();
  }

  /// ديالوج تأكيد عام قبل أي إجراء خطير في الدعوات (حذف/إيقاف
  /// كود مثلاً) — بيرجّع `true` بس لو الأدمن ضغط «تأكيد».
  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardC(context),
        title: Text(title, style: const TextStyle(color: _gold)),
        content: Text(body, style: TextStyle(color: _txtC(context))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تأكيد', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final usable = store.inviteCodes.where((c) => c.isUsable).length;
    final totalUses = store.inviteCodes.fold<int>(0, (s, c) => s + c.usesCount);
    final joinedViaInvite =
        store.users.where((u) => u.joinedViaInvite).toList();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: '📊 ملخص الدعوات',
          child: Text(
            'أكواد دعوة: ${store.inviteCodes.length} (صالح للاستخدام: $usable) • '
            'إجمالي الاستخدامات: $totalUses • '
            'دخلوا بدعوة: ${joinedViaInvite.length} • '
            'أكواد أدمن معلّقة: ${store.oneTimeAdminCodes.length}',
            style: TextStyle(color: _txtC(context)),
          ),
        ),
        // --- إجبارية كود الدعوة: للمالك والأدمن والمشرف ---
        _DarkCard(
          title: '🚪 الدخول بالدعوة: إجباري ولا مفتوح؟',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                title: Text('كود الدعوة إجباري لإنشاء حساب',
                    style: TextStyle(color: _txtC(context))),
                subtitle: Text(
                  store.inviteRequired
                      ? 'إجباري 🔒 — محدش يقدر ينشئ حساب من غير كود دعوة صالح.'
                      : 'مفتوح 🔓 — أي حد يقدر ينشئ حساب ويدخل من غير كود دعوة.',
                  style: TextStyle(color: _mutC(context)),
                ),
                value: store.inviteRequired,
                activeColor: _gold,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await store.setInviteRequired(v);
                  if (!mounted) return;
                  if (ok) {
                    setState(() {});
                    messenger.showSnackBar(
                      SnackBar(
                          content: Text(v
                              ? 'كود الدعوة بقى إجباري 🔒'
                              : 'الدخول بقى مفتوح لأي حد 🔓')),
                    );
                  }
                },
              ),
              Text(
                'التغيير بيسمع فوراً على شاشة التسجيل وبوابة الدخول، وبيتسجل في سجل النشاط.',
                style: TextStyle(color: _mutC(context), fontSize: 12),
              ),
            ],
          ),
        ),
        // --- إنشاء كود دعوة جديد ---
        if (_canManage)
          _DarkCard(
            title: '🎟️ إنشاء كود دعوة جديد',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _usesCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: _txtC(context)),
                  decoration: InputDecoration(
                    labelText: 'عدد الاستخدامات المسموح (مثال: 10)',
                    labelStyle: TextStyle(color: _mutC(context)),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButton<int?>(
                  value: _expiryDays,
                  dropdownColor: _cardC(context),
                  style: TextStyle(color: _txtC(context)),
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: null, child: Text('من غير انتهاء')),
                    DropdownMenuItem(value: 7, child: Text('ينتهي بعد 7 أيام')),
                    DropdownMenuItem(
                        value: 30, child: Text('ينتهي بعد 30 يوم')),
                    DropdownMenuItem(
                        value: 90, child: Text('ينتهي بعد 90 يوم')),
                  ],
                  onChanged: (v) => setState(() => _expiryDays = v),
                ),
                DropdownButton<String?>(
                  value: _badgeId,
                  dropdownColor: _cardC(context),
                  style: TextStyle(color: _txtC(context)),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('من غير شارة مبدئية')),
                    ...store.badgeDefs.map((b) => DropdownMenuItem(
                          value: b.id,
                          child: Text('${b.icon} ${b.name}'),
                        )),
                  ],
                  onChanged: (v) => setState(() => _badgeId = v),
                ),
                const SizedBox(height: 8),
                Text('المزايا اللي الكود بيفتحها:',
                    style: TextStyle(
                        color: _txtC(context), fontWeight: FontWeight.bold)),
                Wrap(
                  spacing: 6,
                  children: AppConstants.featureNames.entries.map((e) {
                    final selected = _perks[e.key] ?? false;
                    return FilterChip(
                      label: Text(e.value),
                      selected: selected,
                      selectedColor: _gold,
                      backgroundColor: _cardC(context),
                      labelStyle: TextStyle(
                          color: selected
                              ? Colors.black
                              : _txtC(context)),
                      onSelected: (v) => setState(() => _perks[e.key] = v),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _createCode,
                  icon: const Icon(Icons.add),
                  label: const Text('توليد الكود'),
                  style: ElevatedButton.styleFrom(backgroundColor: _gold),
                ),
                if (_createdCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            'الكود الجديد: $_createdCode',
                            style: const TextStyle(
                                color: _gold, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, color: _gold),
                          onPressed: () => Clipboard.setData(
                              ClipboardData(text: _createdCode!)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        // --- كل أكواد الدعوة ---
        ...store.inviteCodes.map((c) {
          final status = !c.isActive
              ? 'ملغي ⛔'
              : !c.isUsable
                  ? 'منتهي/خلص ⌛'
                  : 'صالح ✅';
          return _DarkCard(
            title: '🎟️ ${c.code} — $status',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'الاستخدامات: ${c.usesCount}/${c.maxUses} • ${c.scopeLabel} • '
                  'المميزات: ${c.features.entries.where((e) => e.value).map((e) => AppConstants.featureNames[e.key] ?? e.key).join('، ')}'
                  ' • الشارة: ${_badgeName(c.badgeId)}'
                  '${c.expiresAt != null ? ' • ينتهي ${c.expiresAt!.day}/${c.expiresAt!.month}/${c.expiresAt!.year}' : ''}'
                  ' • من: ${c.createdBy}',
                  style: TextStyle(color: _mutC(context)),
                ),
                if (c.usedByNames.isNotEmpty)
                  Text('استخدمه: ${c.usedByNames.join('، ')}',
                      style: TextStyle(color: _txtC(context))),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.copy, color: _gold),
                      tooltip: 'نسخ الكود',
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: c.code)),
                    ),
                    if (_canManage) ...[
                      TextButton(
                        onPressed: () => _editCode(c),
                        child:
                            const Text('تعديل', style: TextStyle(color: _gold)),
                      ),
                      TextButton(
                        onPressed: () => store.toggleInviteCode(c.id),
                        child: Text(c.isActive ? 'إيقاف الكود' : 'تفعيل الكود',
                            style: const TextStyle(color: _gold)),
                      ),
                      TextButton(
                        onPressed: () async {
                          final ok = await _confirm(
                              'حذف الكود؟', 'هيتمسح كود ${c.code} نهائياً.');
                          if (ok) await store.deleteInviteCode(c.id);
                        },
                        child: const Text('حذف',
                            style: TextStyle(color: Colors.red)),
                      ),
                    ] else
                      Text('المشرف يشوف الأكواد بس — الإدارة للأدمن.',
                          style: TextStyle(color: _mutC(context), fontSize: 12)),
                  ],
                ),
              ],
            ),
          );
        }),
        // --- أكواد الأدمن لمرة واحدة (سوبر أدمن بس) ---
        if (_isSuper)
          _DarkCard(
            title: '👑 أكواد الأدمن لمرة واحدة',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'كود لمرة واحدة: اللي معاه الكود ينشئ حساب أدمن/مشرف جديد من شاشة الدخول، والكود بيتلغي بعد الاستخدام.',
                  style: TextStyle(color: _mutC(context)),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () async {
                    final code = await store.generateAdminCode();
                    if (mounted) setState(() => _createdAdminCode = code);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('توليد كود أدمن جديد'),
                  style: ElevatedButton.styleFrom(backgroundColor: _gold),
                ),
                if (_createdAdminCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            'الكود الجديد: $_createdAdminCode',
                            style: const TextStyle(
                                color: _gold, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, color: _gold),
                          onPressed: () => Clipboard.setData(
                              ClipboardData(text: _createdAdminCode!)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                if (store.oneTimeAdminCodes.isEmpty)
                  Text('مفيش أكواد أدمن معلّقة دلوقتي.',
                      style: TextStyle(color: _mutC(context)))
                else
                  ...store.oneTimeAdminCodes.map((code) => Row(
                        children: [
                          Expanded(
                            child: SelectableText(code,
                                style: TextStyle(color: _txtC(context))),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, color: _gold),
                            onPressed: () =>
                                Clipboard.setData(ClipboardData(text: code)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () async {
                              final ok = await _confirm('حذف كود الأدمن؟',
                                  'هيتمسح كود $code نهائياً.');
                              if (ok) {
                                await store.deleteAdminCode(code);
                                if (mounted) setState(() {});
                              }
                            },
                          ),
                        ],
                      )),
              ],
            ),
          ),
        // --- تصاريح دخول مؤقتة للوحة (سوبر أدمن بس) ---
        if (_isSuper)
          _DarkCard(
            title: '🔑 تصاريح دخول مؤقتة للوحة',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'كود دخول مؤقت: اللي معاه الكود بيدخل لوحة التحكم بالصلاحيات اللي تحددها — من غير ما يبقى أدمن. حدد الصلاحيات وعدد المرات والمدة، والباقي بيبقى مقفول عنده.',
                  style: TextStyle(color: _mutC(context)),
                ),
                const SizedBox(height: 10),
                Text('الصلاحيات المسموحة:',
                    style: TextStyle(
                        color: _txtC(context), fontWeight: FontWeight.bold)),
                Wrap(
                  spacing: 6,
                  children: Permissions.grantable.map((key) {
                    final selected = _grantPerms[key] ?? false;
                    return FilterChip(
                      label: Text(Permissions.arabicNames[key] ?? key),
                      selected: selected,
                      selectedColor: _gold,
                      backgroundColor: _cardC(context),
                      labelStyle: TextStyle(
                          color: selected
                              ? Colors.black
                              : _txtC(context)),
                      onSelected: (v) =>
                          setState(() => _grantPerms[key] = v),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButton<int>(
                        value: _grantUses,
                        dropdownColor: _cardC(context),
                        style: TextStyle(color: _txtC(context)),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                              value: 1, child: Text('مرة واحدة')),
                          DropdownMenuItem(value: 5, child: Text('5 مرات')),
                          DropdownMenuItem(
                              value: 0, child: Text('مرات غير محدودة')),
                        ],
                        onChanged: (v) =>
                            setState(() => _grantUses = v ?? 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<int?>(
                        value: _grantExpiryHours,
                        dropdownColor: _cardC(context),
                        style: TextStyle(color: _txtC(context)),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                              value: 1, child: Text('ساعة واحدة')),
                          DropdownMenuItem(
                              value: 24, child: Text('24 ساعة')),
                          DropdownMenuItem(
                              value: 168, child: Text('7 أيام')),
                          DropdownMenuItem(
                              value: null,
                              child: Text('علطول (لحد الإلغاء)')),
                        ],
                        onChanged: (v) =>
                            setState(() => _grantExpiryHours = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () async {
                    final code = await store.createAccessGrant(
                      permissions: Map<String, bool>.from(_grantPerms),
                      maxUses: _grantUses,
                      expiresInHours: _grantExpiryHours,
                    );
                    if (!context.mounted) return;
                    if (code == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('مش مسموح — التصاريح للمالك بس')),
                      );
                      return;
                    }
                    setState(() => _createdGrantCode = code);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('توليد تصريح جديد'),
                  style: ElevatedButton.styleFrom(backgroundColor: _gold),
                ),
                if (_createdGrantCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            'التصريح الجديد: $_createdGrantCode',
                            style: const TextStyle(
                                color: _gold, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, color: _gold),
                          onPressed: () => Clipboard.setData(
                              ClipboardData(text: _createdGrantCode!)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                if (store.accessGrants.isEmpty)
                  Text('مفيش تصاريح دخول مؤقتة دلوقتي.',
                      style: TextStyle(color: _mutC(context)))
                else
                  ...store.accessGrants.map((g) {
                    final grantedCount =
                        g.permissions.values.where((v) => v).length;
                    final uses = g.maxUses == 0
                        ? 'مرات غير محدودة'
                        : 'استخدام ${g.usesCount}/${g.maxUses}';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SelectableText(g.code,
                                    style:
                                        TextStyle(color: _txtC(context))),
                                Text(
                                  '$grantedCount صلاحيات • $uses • ${g.validityLabel}',
                                  style: TextStyle(
                                      color: _mutC(context), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, color: _gold),
                            onPressed: () => Clipboard.setData(
                                ClipboardData(text: g.code)),
                          ),
                          if (!g.revoked)
                            IconButton(
                              icon: const Icon(Icons.block,
                                  color: Colors.orange),
                              tooltip: 'إلغاء التصريح',
                              onPressed: () async {
                                final ok = await _confirm(
                                    'إلغاء التصريح؟',
                                    'التصريح ${g.code} هيبقى غير صالح فوراً — حتى لو حد داخل بيه دلوقتي.');
                                if (ok) {
                                  await store.revokeAccessGrant(g.id);
                                  if (mounted) setState(() {});
                                }
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () async {
                              final ok = await _confirm('حذف التصريح؟',
                                  'هيتمسح تصريح ${g.code} نهائياً.');
                              if (ok) {
                                await store.deleteAccessGrant(g.id);
                                if (mounted) setState(() {});
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        // --- اللي دخلوا بدعوة ---
        _DarkCard(
          title: '👥 اللي دخلوا بدعوة (${joinedViaInvite.length})',
          child: joinedViaInvite.isEmpty
              ? Text('لسه محدش دخل بدعوة.',
                  style: TextStyle(color: _mutC(context)))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: joinedViaInvite
                      .map((u) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '${u.name} (@${u.username}) • الكود: ${u.inviteCodeUsed ?? '—'} • ${u.joinedAt.day}/${u.joinedAt.month}/${u.joinedAt.year}',
                              style: TextStyle(color: _txtC(context)),
                            ),
                          ))
                      .toList(),
                ),
        ),
      ],
    );
  }
}

// ================= المجدولة والصيانة =================

/// تبويب «المجدولة والصيانة»: إنشاء رسالة مجدولة (إعلان يتبعت
/// في وقت معين) + جدولة صيانة بتقفل التطبيق على المستخدمين
/// في وقتها، مع قايمة بالرسايل المجدولة والصيانات الجاية وحذفها.
/// ⚠️ قيد النسخة التجريبية: الإرسال في المعاد بيعتمد على فتح
/// التطبيق — مفيش سيرفر يبعتها لو التطبيق مقفول.
class _ScheduleTab extends StatefulWidget {
  const _ScheduleTab({required this.store});

  final ChatStore store;

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

/// حالة تبويب المجدولة والصيانة: نص الإعلان وعدد الساعات اللي
/// بعده يتبعت، ونص رسالة الصيانة.
class _ScheduleTabState extends State<_ScheduleTab> {
  final _msgCtrl = TextEditingController();
  final _maintCtrl = TextEditingController();
  int _hours = 1;

  ChatStore get store => widget.store;

  @override
  void dispose() {
    _msgCtrl.dispose();
    _maintCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: '📢 رسالة مجدولة (إعلان يتبعت في وقت معين)',
          child: Column(
            children: [
              TextField(
                controller: _msgCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'نص الإعلان',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              Row(
                children: [
                  Text('بعد:', style: TextStyle(color: _txtC(context))),
                  const SizedBox(width: 8),
                  DropdownButton<int>(
                    value: _hours,
                    dropdownColor: _cardC(context),
                    style: TextStyle(color: _txtC(context)),
                    items: const [1, 6, 12, 24, 48]
                        .map((h) =>
                            DropdownMenuItem(value: h, child: Text('$h ساعة')))
                        .toList(),
                    onChanged: (v) => setState(() => _hours = v ?? 1),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: () async {
                      if (_msgCtrl.text.trim().isEmpty) return;
                      await store.scheduleMessage(
                        text: _msgCtrl.text,
                        at: DateTime.now().add(Duration(hours: _hours)),
                      );
                      _msgCtrl.clear();
                      setState(() {});
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: _gold),
                    child: const Text('جدولة',
                        style: TextStyle(color: Colors.black)),
                  ),
                ],
              ),
              ...store.scheduledMessages.map((s) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title:
                        Text(s.text, style: TextStyle(color: _txtC(context))),
                    subtitle: Text(
                      s.isSent
                          ? '✅ اتبعتت'
                          : '⏳ ${s.scheduledAt.day}/${s.scheduledAt.month} ${AppTheme.timeIsolate('${s.scheduledAt.hour.toString().padLeft(2, '0')}:${s.scheduledAt.minute.toString().padLeft(2, '0')}')}',
                      style: TextStyle(color: _mutC(context)),
                    ),
                    trailing: s.isSent
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => store.deleteScheduledMessage(s.id),
                          ),
                  )),
            ],
          ),
        ),
        _DarkCard(
          title: '🔧 وضع الصيانة',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                store.maintenanceMode
                    ? '⚠️ الصيانة شغالة دلوقتي — المستخدمون العاديون شايفين شاشة الصيانة، والأدمن بس اللي بيدخل.'
                    : 'الصيانة متوقفة — التطبيق شغال عادي.',
                style: TextStyle(color: _txtC(context)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _maintCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'سبب الصيانة (يظهر للمستخدمين)',
                  labelStyle: TextStyle(color: _mutC(context)),
                  hintText: store.maintenanceMessage,
                  hintStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ElevatedButton(
                    onPressed: () async {
                      // تنبيه مسبق إجباري قبل الصيانة.
                      await store.sendForcedMessage(
                        '⚠️ تنبيه: التطبيق هيدخل صيانة بعد دقائق — خلّص اللي بتعمله واحفظ شغلك.',
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('تم إرسال التنبيه المسبق للكل ✅')),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange),
                    child: const Text('تنبيه مسبق (صيانة بعد دقائق)'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      await store.setMaintenance(
                        true,
                        _maintCtrl.text.isEmpty ? null : _maintCtrl.text,
                        DateTime.now().add(const Duration(hours: 2)),
                      );
                    },
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.red),
                    child: Text(store.maintenanceMode
                        ? 'الصيانة شغالة'
                        : 'تفعيل الصيانة فوراً'),
                  ),
                  if (store.maintenanceMode)
                    ElevatedButton(
                      onPressed: () async {
                        await store.setMaintenance(false);
                      },
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green),
                      child: const Text('إنهاء الصيانة فوراً ✅'),
                    ),
                  ElevatedButton(
                    onPressed: () async {
                      await store.scheduleMaintenance(
                        start: DateTime.now().add(const Duration(hours: 1)),
                        end: DateTime.now().add(const Duration(hours: 3)),
                        message: _maintCtrl.text.isEmpty
                            ? 'صيانة مجدولة — هنرجع قريب.'
                            : _maintCtrl.text,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'تم جدولة الصيانة بعد ساعة (لمدة ساعتين) ✅')),
                      );
                    },
                    child: const Text('جدولة صيانة (بعد ساعة)'),
                  ),
                  if (store.scheduledMaintenanceStart != null)
                    OutlinedButton(
                      onPressed: () => store.cancelScheduledMaintenance(),
                      child: Text('إلغاء الصيانة المجدولة',
                          style: TextStyle(color: _txtC(context))),
                    ),
                ],
              ),
              if (store.scheduledMaintenanceStart != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '📅 صيانة مجدولة: تبدأ ${store.scheduledMaintenanceStart!.day}/${store.scheduledMaintenanceStart!.month} ${store.scheduledMaintenanceStart!.hour}:${store.scheduledMaintenanceStart!.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(color: _goldLight),
                  ),
                ),
            ],
          ),
        ),
        _DarkCard(
          title: '📣 بث/إعلان فوري + رسالة إجبارية',
          child: _BroadcastForm(store: store),
        ),
      ],
    );
  }
}

/// نموذج الرسالة الإجبارية (broadcast): رسالة بتظهر غصب عن
/// المستخدم في نص الشاشة مهما كان بيعمل إيه، لشخص معيّن أو للكل —
/// بتتبعت مرة واحدة وبتتعلّم كمقروءة لما المستخدم يقفلها.
class _BroadcastForm extends StatefulWidget {
  const _BroadcastForm({required this.store});

  final ChatStore store;

  @override
  State<_BroadcastForm> createState() => _BroadcastFormState();
}

/// حالة نموذج الرسالة الإجبارية: نص الرسالة + المستلم
/// (مستخدم معيّن أو الكل).
class _BroadcastFormState extends State<_BroadcastForm> {
  final _ctrl = TextEditingController();
  String? _targetId;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _ctrl,
          style: TextStyle(color: _txtC(context)),
          decoration: InputDecoration(
            labelText: 'نص البث أو الرسالة الإجبارية',
            labelStyle: TextStyle(color: _mutC(context)),
          ),
        ),
        DropdownButton<String?>(
          value: _targetId,
          dropdownColor: _cardC(context),
          style: TextStyle(color: _txtC(context)),
          isExpanded: true,
          hint: Text('للكل', style: TextStyle(color: _mutC(context))),
          items: [
            const DropdownMenuItem(value: null, child: Text('للكل')),
            ...widget.store.users.map((u) => DropdownMenuItem(
                  value: u.id,
                  child: Text(u.name),
                )),
          ],
          onChanged: (v) => setState(() => _targetId = v),
        ),
        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: () async {
                  if (_ctrl.text.trim().isEmpty) return;
                  await widget.store.sendBroadcast(
                    _ctrl.text,
                    targetUserId: _targetId,
                  );
                  _ctrl.clear();
                },
                style: ElevatedButton.styleFrom(backgroundColor: _gold),
                child:
                    const Text('بث 📢', style: TextStyle(color: Colors.black)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton(
                onPressed: () async {
                  if (_ctrl.text.trim().isEmpty) return;
                  await widget.store.sendForcedMessage(
                    _ctrl.text,
                    targetUserId: _targetId,
                  );
                  _ctrl.clear();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'الرسالة الإجبارية اتبعتت — هتوقف شاشة المستلم لحد ما يأكد ✅')),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('رسالة إجبارية ⛔'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ================= الكلمات والسبام =================

/// تبويب «الكلمات والسبام»: قايمة الكلمات المحظورة (الرسالة اللي
/// فيها كلمة محظورة بتتمنع) + إعدادات حماية السبام (حد الرسايل
/// في الدقيقة) — أول خط دفاع ضد الإزعاج في الشات العام.
class _WordsTab extends StatefulWidget {
  const _WordsTab({required this.store});

  final ChatStore store;

  @override
  State<_WordsTab> createState() => _WordsTabState();
}

/// حالة تبويب الكلمات والسبام: حقل إضافة كلمة محظورة جديدة.
class _WordsTabState extends State<_WordsTab> {
  final _wordCtrl = TextEditingController();

  ChatStore get store => widget.store;

  @override
  void dispose() {
    _wordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: '🚫 الكلمات المحظورة',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wordCtrl,
                      style: TextStyle(color: _txtC(context)),
                      decoration: InputDecoration(
                        labelText: 'كلمة محظورة جديدة',
                        labelStyle: TextStyle(color: _mutC(context)),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add, color: _gold),
                    onPressed: () async {
                      await store.addBlockedWord(_wordCtrl.text);
                      _wordCtrl.clear();
                    },
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: store.blockedWords
                    .map((w) => Chip(
                          label: Text(w),
                          deleteIcon: const Icon(Icons.close, size: 16),
                          onDeleted: () => store.removeBlockedWord(w),
                        ))
                    .toList(),
              ),
            ],
          ),
        ),
        _DarkCard(
          title: '🛡️ حماية من السبام',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('حد الرسائل في الدقيقة:',
                        style: TextStyle(color: _txtC(context))),
                  ),
                  DropdownButton<int>(
                    value: store.maxMessagesPerMinute,
                    dropdownColor: _cardC(context),
                    style: TextStyle(color: _txtC(context)),
                    items: const [5, 10, 20, 30]
                        .map((n) =>
                            DropdownMenuItem(value: n, child: Text('$n')))
                        .toList(),
                    onChanged: (v) async {
                      if (v != null) {
                        await store.updateSpamSettings(maxPerMinute: v);
                        setState(() {});
                      }
                    },
                  ),
                ],
              ),
              SwitchListTile(
                title: Text('منع الروابط',
                    style: TextStyle(color: _txtC(context))),
                value: store.blockLinks,
                activeColor: _gold,
                onChanged: (v) async {
                  await store.updateSpamSettings(links: v);
                  setState(() {});
                },
              ),
              SwitchListTile(
                title: Text('منع تكرار نفس الرسالة',
                    style: TextStyle(color: _txtC(context))),
                value: store.blockDuplicates,
                activeColor: _gold,
                onChanged: (v) async {
                  await store.updateSpamSettings(duplicates: v);
                  setState(() {});
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ================= النشاط =================

/// تبويب «النشاط»: سجل النشاط الكامل — مين عمل إيه وامتى
/// (دخول لوحة، حظر، حل تذكرة...) — للمراجعة وكشف أي محاولة
/// دخول غير مصرح بيها للوحة.
class _ActivityTab extends StatelessWidget {
  const _ActivityTab({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    if (store.activityLog.isEmpty) {
      return Center(
        child:
            Text('لسه مفيش نشاط مسجّل.', style: TextStyle(color: _mutC(context))),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: store.activityLog.length,
      itemBuilder: (context, index) {
        final e = store.activityLog[index];
        return Card(
          color: _cardC(context),
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: ListTile(
            leading: const Icon(Icons.history, color: _gold),
            title: Text(e.action, style: TextStyle(color: _txtC(context))),
            subtitle: Text(
              '${e.actorName} • ${e.details}\n'
              '${e.time.day}/${e.time.month} ${e.time.hour}:${e.time.minute.toString().padLeft(2, '0')}',
              style: TextStyle(color: _mutC(context)),
            ),
            isThreeLine: true,
          ),
        );
      },
    );
  }
}

// ================= الإعدادات =================

/// تبويب «الإعدادات»: تخصيص التطبيق (الاسم ورسالة الترحيب واللون
/// الأساسي) + تغيير كلمة سر الأدمن + إخفاء المالك من قوايم
/// المستخدمين + النسخ الاحتياطي/الاستعادة — التخصيص هنا بيسمع
/// فوراً عند كل المستخدمين من غير تعديل كود.
class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.store});

  final ChatStore store;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

/// حالة تبويب الإعدادات: حقول التخصيص (الاسم والترحيب واللون)
/// وحقول تغيير كلمة سر الأدمن — بتتملي من إعدادات الـ `store`
/// الحالية أول ما التبويب يتفتح.
class _SettingsTabState extends State<_SettingsTab> {
  final _nameCtrl = TextEditingController();
  final _welcomeCtrl = TextEditingController();
  int _color = 0xFF00796B;

  /// أسامي الصلاحيات بالعربي (مفاتيحها زي `Permissions`) —
  /// manageRoles و changeSettings مش هنا: مقفولين على المالك
  /// بالتصميم ومش بيتعدلوا من المصفوفة.
  static const _permLabels = {
    'banUsers': 'حظر مستخدمين 🚫',
    'verifyUsers': 'توثيق مستخدمين ✅',
    'broadcast': 'بث وإشعارات 📣',
    'controlUsers': 'التحكم في المستخدمين 🎛️',
    'deleteAnyMessage': 'حذف أي رسالة 🗑️',
    'replyTickets': 'الرد على تذاكر الدعم 🎧',
    'manageFeatures': 'إدارة المزايا 🔓',
    'manageBadges': 'إدارة الشارات 🏅',
    'manageInvites': 'إدارة الدعوات ✉️',
    'viewArchive': 'عرض الأرشيف 🗄️',
    'manageReports': 'مراجعة البلاغات 🚩',
  };

  ChatStore get store => widget.store;
  bool get _isSuper => store.me.role == UserRole.superAdmin;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = store.appName;
    _welcomeCtrl.text = store.welcomeMessage;
    _color = store.primaryColorValue;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _welcomeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const colors = [
      0xFF00796B,
      0xFF1565C0,
      0xFF6A1B9A,
      0xFFE65100,
      0xFFC62828,
      0xFF2E7D32,
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _DarkCard(
          title: '🎨 تخصيص التطبيق (من غير تعديل كود)',
          child: Column(
            children: [
              TextField(
                controller: _nameCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'اسم التطبيق',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              TextField(
                controller: _welcomeCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'رسالة الترحيب',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child:
                    Text('اللون الأساسي:', style: TextStyle(color: _txtC(context))),
              ),
              Wrap(
                spacing: 8,
                children: colors.map((c) {
                  return GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: _color == c
                            ? Border.all(color: _gold, width: 3)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: Text('لوجو التطبيق 🖼️:',
                    style: TextStyle(color: _txtC(context))),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  AppLogo(
                      logoDataUrl: store.appLogoBase64,
                      size: 72,
                      radius: 16),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () async {
                            if (!logoPickerSupported) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'رفع اللوجو متاح على الويب بس حالياً 📱')),
                              );
                              return;
                            }
                            final dataUrl = await pickAppLogo();
                            if (dataUrl == null) return;
                            final result =
                                await store.setAppLogo(dataUrl);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(result == 'ok'
                                    ? 'تم رفع اللوجو ✅'
                                    : result == 'tooBig'
                                        ? 'الصورة كبيرة — اختار صورة أصغر ⚠️'
                                        : 'مش قادر أرفع اللوجو — اتأكد من الصلاحية ⚠️'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.upload, size: 18),
                          label: const Text('رفع لوجو 📤'),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: _gold),
                        ),
                        if (store.appLogoBase64 != null)
                          TextButton(
                            onPressed: () async {
                              await store.clearAppLogo();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content:
                                          Text('تم مسح اللوجو ✅')),
                                );
                              }
                            },
                            child: const Text('حذف اللوجو 🗑️'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'الصورة بتتصغّر لـ 256px تلقائياً وبتظهر في شاشة الترحيب وجنب اسم التطبيق.',
                style: TextStyle(color: _mutC(context), fontSize: 12),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () async {
                  await store.updateAppCustomization(
                    appName: _nameCtrl.text,
                    welcomeMessage: _welcomeCtrl.text,
                    primaryColorValue: _color,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('تم الحفظ — التغيير سمع فوراً ✅')),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: _gold),
                child: const Text('حفظ التخصيص',
                    style: TextStyle(color: Colors.black)),
              ),
            ],
          ),
        ),
        if (_isSuper)
          _DarkCard(
            title: '👑 ظهوري كأدمن رئيسي',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  title: Text('إخفاء نفسي من قائمة المستخدمين 👻',
                      style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    'لما تفعّلها بتختفي من قائمة «كل المستخدمين» واقتراح الأصدقاء وبدء محادثة جديدة عند المستخدمين العاديين — لكن رسايلك ومحادثاتك بتفضل ظاهرة عادي، وطاقم الإدارة بيفضل شايفك بعلامة «مخفي».',
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: store.me.isHiddenFromUsers,
                  activeColor: _gold,
                  onChanged: (v) async {
                    await store.setHideFromUsers(v);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(v
                                ? 'تم إخفاؤك من قائمة المستخدمين 👻'
                                : 'رجعت ظاهر في قائمة المستخدمين ✅')),
                      );
                    }
                  },
                ),
                SwitchListTile(
                  title: Text('إظهار مظهري الفخم 👑',
                      style: TextStyle(color: _txtC(context))),
                  subtitle: Text(
                    'إطاري الذهبي والتاج والـ 👑 في كل مكان — لو قفلتها ببان مستخدم عادي من غير أي تمييز.',
                    style: TextStyle(color: _mutC(context)),
                  ),
                  value: !store.me.hideLuxuryLook,
                  activeColor: _gold,
                  onChanged: (v) async {
                    await store.setHideLuxuryLook(!v);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(v
                                ? 'مظهرك الفخم ظاهر للكل 👑'
                                : 'مظهرك الفخم مخفي — بتبان مستخدم عادي 👤')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        if (_isSuper)
          _DarkCard(
            title: '🔐 صلاحيات الأدوار (المالك بس)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'عدّل صلاحيات الأدمن المعيّن — التغيير بيسمع فوراً في كل حاجة (الحظر، البث، البلاغات...). الترقيات وتغيير الإعدادات مقفولين على المالك دايماً ومش هنا. صلاحيات المودريتور مش من هنا: بتتحدد لكل مودريتور على حدة من صفحة المستخدم (قسم «صلاحيات المودريتور»).',
                  style: TextStyle(color: _mutC(context)),
                ),
                for (final role in [UserRole.admin]) ...[
                  const SizedBox(height: 10),
                  Text(roleLabel(role),
                      style: const TextStyle(
                          color: _gold, fontWeight: FontWeight.bold)),
                  ..._permLabels.entries.map((e) {
                    final value =
                        store.rolePermissions[role.name]?[e.key] ??
                            Permissions.defaults()[role.name]?[e.key] ??
                            false;
                    return SwitchListTile(
                      title: Text(e.value,
                          style: TextStyle(color: _txtC(context))),
                      value: value,
                      activeColor: _gold,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (v) async {
                        final ok = await store.updateRolePermission(
                            role, e.key, v);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('مش مسموح تعديل الصلاحية دي')),
                          );
                        }
                      },
                    );
                  }),
                ],
              ],
            ),
          ),
        _DarkCard(
          title: '💾 نسخة احتياطية وتصدير',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final json = store.exportBackupJson();
                        await Clipboard.setData(ClipboardData(text: json));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'تم نسخ النسخة الاحتياطية ✅ احتفظ بيها في مكان آمن')),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: _gold),
                      child: const Text('نسخ نسخة احتياطية',
                          style: TextStyle(color: Colors.black)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final ctrl = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: _cardC(context),
                            title: const Text('استرجاع نسخة احتياطية',
                                style: TextStyle(color: _gold)),
                            content: TextField(
                              controller: ctrl,
                              maxLines: 6,
                              style: TextStyle(
                                  color: _txtC(context), fontSize: 12),
                              decoration: InputDecoration(
                                hintText: 'الصق نص النسخة الاحتياطية هنا...',
                                hintStyle: TextStyle(color: _mutC(context)),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('إلغاء'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('استرجاع'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          final done = await store.restoreFromBackup(ctrl.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(done
                                      ? 'تم الاسترجاع ✅'
                                      : 'النسخة دي مش صالحة')),
                            );
                          }
                        }
                      },
                      child: Text('استرجاع نسخة',
                          style: TextStyle(color: _txtC(context))),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_isSuper)
                OutlinedButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: _cardC(context),
                        title: const Text('مسح كل البيانات؟',
                            style: TextStyle(color: Colors.red)),
                        content: Text(
                          'هيرجع التطبيق للحالة الأولية (حساب المالك بس) ويمسح كل حاجة.',
                          style: TextStyle(color: _txtC(context)),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('إلغاء'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('مسح الكل',
                                style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await store.clearAllData();
                    }
                  },
                  child: const Text('🗑️ مسح كل البيانات والرجوع للحالة الأولية',
                      style: TextStyle(color: Colors.red)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ================= الإغلاق الكامل =================

/// تبويب «الإغلاق الكامل» (للمالك بس): سويتش رئيسي يقفل الموقع
/// كله فوراً + إنشاء أكواد دخول (بمدة أو دائمة) + قايمة الأكواد
/// (الحالة/المستخدم المربوط/الانتهاء) مع إلغاء وحذف. الإلغاء
/// بيطرد صاحب الكود فوراً من كل أجهزته.
class _LockdownTab extends StatefulWidget {
  const _LockdownTab({required this.store});

  final ChatStore store;

  @override
  State<_LockdownTab> createState() => _LockdownTabState();
}

class _LockdownTabState extends State<_LockdownTab> {
  ChatStore get store => widget.store;

  String _expiryChoice = 'none'; // none | 1h | 6h | 1d | 3d | 7d
  final _noteCtrl = TextEditingController();
  List<String> _createdCodes = [];
  bool _busy = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Duration? get _expiryDuration {
    switch (_expiryChoice) {
      case '1h':
        return const Duration(hours: 1);
      case '6h':
        return const Duration(hours: 6);
      case '1d':
        return const Duration(days: 1);
      case '3d':
        return const Duration(days: 3);
      case '7d':
        return const Duration(days: 7);
      default:
        return null;
    }
  }

  String _fmtDateTime(DateTime d) =>
      '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _copy(String code) {
    Clipboard.setData(ClipboardData(text: code));
    _snack('اتنسخ 📋');
  }

  Future<void> _toggle(bool on) async {
    if (on) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _cardC(context),
          title: const Text(
            'تشغيل الإغلاق الكامل؟',
            style: TextStyle(color: _gold),
          ),
          content: Text(
            'هيطرد كل المستخدمين العاديين من الموقع فوراً — ومحدش هيدخل غير بكود دخول. المالك والمشرفين مستثنين.',
            style: TextStyle(color: _txtC(context)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(
                'اقفل الموقع 🔒',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    final done = await store.setLockdownEnabled(on);
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(done
        ? (on ? 'الموقع اتقفل 🔒' : 'الموقع اتفتح ✅')
        : 'فشل — جرّب تاني');
  }

  Future<void> _createOne() async {
    setState(() => _busy = true);
    final code = await store.createLockdownCode(
      expiresIn: _expiryDuration,
      note: _noteCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (code == null) {
      _snack(
          'فشل إنشاء الكود: ${store.lastLockdownError ?? 'جرّب تاني'}');
      return;
    }
    setState(() => _createdCodes = [code]);
    _noteCtrl.clear();
  }

  Future<void> _createBulk() async {
    setState(() => _busy = true);
    final codes = await store.createLockdownCodesBulk(
      5,
      expiresIn: _expiryDuration,
      note: _noteCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (codes.isEmpty) {
      _snack(
          'فشل إنشاء الأكواد: ${store.lastLockdownError ?? 'جرّب تاني'}');
      return;
    }
    setState(() => _createdCodes = codes);
    _noteCtrl.clear();
  }

  Future<void> _revoke(LockdownCode c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardC(context),
        title: Text(
          'إلغاء الكود ${c.code}؟',
          style: const TextStyle(color: _gold),
        ),
        content: Text(
          'صاحب الكود هيتطرد من الموقع فوراً — حتى لو في جلسة شغالة — ومش هيرجع غير بكود جديد.',
          style: TextStyle(color: _txtC(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إلغاء الكود 🚫',
                style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await store.revokeLockdownCode(c.code);
    if (!mounted) return;
    _snack(done ? 'الكود اتلغى وصاحبه اتطرد 🚫' : 'فشل — جرّب تاني');
  }

  Future<void> _delete(LockdownCode c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardC(context),
        title: Text(
          'حذف الكود ${c.code} نهائياً؟',
          style: const TextStyle(color: _gold),
        ),
        content: Text(
          'الكود هيتمسح خالص، واللي مربوط بيه هيتطرد (منحته هتبقى بلا كود).',
          style: TextStyle(color: _txtC(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف 🗑️',
                style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await store.deleteLockdownCode(c.code);
    if (!mounted) return;
    _snack(done ? 'الكود اتحذف 🗑️' : 'فشل — جرّب تاني');
  }

  @override
  Widget build(BuildContext context) {
    final enabled = store.lockdownState?.enabled == true;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _DarkCard(
          title: 'الإغلاق الكامل 🔒',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'لما الإغلاق يشتغل، كل المستخدمين العاديين من غير كود دخول صالح هيتطردوا من الموقع فوراً — حتى لو في جلسة شغالة. المالك والمشرفين مستثنين. الحماية في قواعد السيرفر، مش الواجهة بس.',
                style: TextStyle(color: _txtC(context)),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: Text(
                  enabled ? 'الموقع مقفول 🔒' : 'الموقع مفتوح ✅',
                  style: TextStyle(
                    color: _txtC(context),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  enabled ? 'الدخول بكود بس' : 'الكل يقدر يدخل عادي',
                  style: TextStyle(color: _mutC(context)),
                ),
                value: enabled,
                activeColor: Colors.red,
                onChanged: _busy ? null : _toggle,
              ),
            ],
          ),
        ),
        _DarkCard(
          title: 'إنشاء كود دخول 🔑',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الكود لشخص واحد: أول استخدام بيربطه بالمستخدم فمينفعش حد تاني يستخدمه، ونفس المستخدم يقدر يستخدمه على كل أجهزته.',
                style: TextStyle(color: _mutC(context)),
              ),
              const SizedBox(height: 8),
              DropdownButton<String>(
                value: _expiryChoice,
                dropdownColor: _cardC(context),
                style: TextStyle(color: _txtC(context)),
                isExpanded: true,
                items: const [
                  DropdownMenuItem(
                      value: 'none', child: Text('دائم (من غير انتهاء)')),
                  DropdownMenuItem(
                      value: '1h', child: Text('ينتهي بعد ساعة')),
                  DropdownMenuItem(
                      value: '6h', child: Text('ينتهي بعد 6 ساعات')),
                  DropdownMenuItem(
                      value: '1d', child: Text('ينتهي بعد يوم')),
                  DropdownMenuItem(
                      value: '3d', child: Text('ينتهي بعد 3 أيام')),
                  DropdownMenuItem(
                      value: '7d', child: Text('ينتهي بعد أسبوع')),
                ],
                onChanged: (v) =>
                    setState(() => _expiryChoice = v ?? 'none'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteCtrl,
                style: TextStyle(color: _txtC(context)),
                decoration: InputDecoration(
                  labelText: 'ملاحظة (اختياري — لمين الكود)',
                  labelStyle: TextStyle(color: _mutC(context)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy ? null : _createOne,
                      child: const Text('إنشاء كود 🔑'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _createBulk,
                      child: const Text('إنشاء 5 أكواد ✋'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_createdCodes.isNotEmpty)
          _DarkCard(
            title: 'الأكواد الجديدة ✨',
            child: Column(
              children: [
                for (final code in _createdCodes)
                  ListTile(
                    title: SelectableText(
                      code,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.copy),
                      tooltip: 'نسخ الكود',
                      onPressed: () => _copy(code),
                    ),
                  ),
                Text(
                  'ابعت الكود لصاحبه — الكود نفسه هو السر، ومحدش يقدر يشوفه من غير اللوحة.',
                  style: TextStyle(color: _mutC(context), fontSize: 13),
                ),
              ],
            ),
          ),
        _DarkCard(
          title: 'الأكواد',
          child: StreamBuilder(
            stream: FirebaseBackend.firestore
                .collection('lockdownCodes')
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) {
                return Text(
                  'تعذّر تحميل الأكواد: ${snap.error}',
                  style: TextStyle(color: _mutC(context)),
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final codes = snap.data!.docs
                  .map((d) =>
                      LockdownCode.fromJson({...d.data(), 'id': d.id}))
                  .toList();
              if (codes.isEmpty) {
                return Text(
                  'مفيش أكواد — اعمل كود أول ما تقفل الموقع.',
                  style: TextStyle(color: _mutC(context)),
                );
              }
              return Column(
                children: codes.map(_codeRow).toList(),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _codeRow(LockdownCode c) {
    final boundName = c.boundUserId == null
        ? null
        : (store.users.any((u) => u.id == c.boundUserId)
            ? store.userName(c.boundUserId!)
            : c.boundUserId);
    return Card(
      color: _cardC(context),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    c.code,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 20),
                  tooltip: 'نسخ الكود',
                  onPressed: () => _copy(c.code),
                ),
              ],
            ),
            Text(
              c.statusLabel,
              style: TextStyle(
                color: c.revoked
                    ? Colors.red
                    : (c.isExpired ? Colors.orange : Colors.green),
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              c.expiresAt == null
                  ? 'دائم (من غير انتهاء)'
                  : 'ينتهي: ${_fmtDateTime(c.expiresAt!)}',
              style: TextStyle(color: _mutC(context)),
            ),
            if (boundName != null)
              Text(
                'مربوط بـ: $boundName',
                style: TextStyle(color: _mutC(context)),
              ),
            if (c.note.isNotEmpty)
              Text(
                'ملاحظة: ${c.note}',
                style: TextStyle(color: _mutC(context)),
              ),
            Row(
              children: [
                if (!c.revoked)
                  TextButton(
                    onPressed: () => _revoke(c),
                    child: const Text(
                      'إلغاء 🚫',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                TextButton(
                  onPressed: () => _delete(c),
                  child: const Text(
                    'حذف 🗑️',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
