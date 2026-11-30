// home_screen.dart — الشاشة الرئيسية للمستخدم العادي:
// فوق: بحث + أيقونة إشعارات. تحتها: قائمة المحادثات (صورة واسم وآخر
// رسالة والوقت وعلامة مقروءة/غير مقروءة وعدد الرسائل الجديدة + الشارات).
// شريط تنقل سفلي من 4 أقسام: المحادثات، المجموعات، الإشعارات، حسابي.
// زر عائم لبدء محادثة جديدة. المستخدم العادي ما بيشوفش أي زر أدمن.
// تنبيهات الأدمن البارزة والبث بيظهروا فوق القائمة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../widgets/app_logo.dart';
import '../widgets/user_avatar.dart';
import 'admin_login_screen.dart';
import 'chat_screen.dart';
import 'groups_directory_screen.dart';
import 'new_chat_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'statuses_screen.dart';
import 'support_screen.dart';
import 'users_screen.dart';

/// الشاشة الرئيسية: 4 تبويبات سفلية (المحادثات / المجموعات /
/// الإشعارات / حسابي) + بحث وتنبيهات الأدمن والبث فوق القايمة.
/// أي تغيير من الأدمن (حظر/ميزة/شارة/بث) بيسمّع هنا فوراً
/// من غير إعادة تشغيل — عن طريق ChangeNotifier.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0; // 0 = المحادثات، 1 = المجموعات، 2 = الإشعارات، 3 = حسابي
  String _query = '';

  ChatStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAskNotifications());
  }

  /// طلب إذن إشعارات المتصفح أول مرة يدخل فيها المستخدم —
  /// مرة واحدة بس؛ لو قال «مش دلوقتي» ما نسألوش تاني إلا
  /// من الإعدادات (بروفايلي ← إشعارات المتصفح).
  /// مهلة 600 مللي بعد أول إطار عشان انتقال الدخول يستقر
  /// قبل ما يطلع الحوار — من غيرها ممكن الحوار يتفتح ويتقفل
  /// مع إعادة بناء شاشة الدخول (اتلاحظ حياً إنه ما بيظهرش).
  Future<void> _maybeAskNotifications() async {
    if (!mounted) return;
    if (store.notificationPermissionAsked) return;
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    if (store.notificationPermissionAsked) return;
    // barrierDismissible: false — الخروج من الحوار لازم يكون
    // من الزرارين بس (والاتنين بيسجّلوا «اتسأل»): الخروج
    // بالضغط برّه كان بيرجّع null من غير ما يسجّل، فالحوار
    // بيرجع تاني (عطل حي 1.5.2).
    // IgnorePointer على نص الزرارين: محرك الويب بيوقّع hit-test
    // النص العربي جوه الزرار («Invalid argument» بأرقام عشرية
    // زي 510.71) وبيبلع الضغطة أحياناً — النص متجاهل والزرار
    // نفسه لسه بيستقبل الضغطة عادي.
    final enable = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('فعّل الإشعارات 🔔'),
        content: const Text(
            'عشان توصلك الرسايل وردود الدعم والشارات حتى وأنت في تبويب تاني — هنطلب إذن المتصفح مرة واحدة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const IgnorePointer(child: Text('مش دلوقتي')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const IgnorePointer(child: Text('تفعيل الإشعارات')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (enable == true) {
      await store.requestBrowserNotifications();
    } else if (enable == false) {
      await store.dismissNotificationPermission();
    }
  }

  // زر اللوحة بيظهر للي يقدر يدخلها: الأدمن/المشرف، أو
  // صاحب تصريح دخول مؤقت نشط (المستخدم العادي من غير
  // تصريح ما بيشوفوش إطلاقاً).
  bool get _isStaff => store.canAccessAdminPanel;

  /// قائمة المحادثات المعروضة في التبويب: بتستبعد الأرشيف
  /// (الأرشيف في «حسابي» بس)، وبتفصل الشات العالمي عن
  /// المجموعات — الشات العالمي بيظهر في تبويب المحادثات
  /// مش المجموعات — وبتطبّق البحث (عنوان أو نص رسالة).
  /// ولو الأدمن خفى قسم المجموعات عني، تبويب المجموعات
  /// بيبقى فاضي.
  List<Conversation> _filtered(bool groupsOnly) {
    final q = _query.trim().toLowerCase();
    return store.conversations.where((conv) {
      if (conv.isArchived) return false; // الأرشيف في "حسابي" بس
      // الشات العالمي بيظهر في تبويب المحادثات (مش المجموعات).
      if (groupsOnly) {
        if (!conv.isGroup || conv.isGlobal) return false;
      } else {
        if (conv.isGroup && !conv.isGlobal) return false;
      }
      if (groupsOnly && store.isSectionHiddenForMe('groups')) {
        return false;
      }
      if (q.isEmpty) return true;
      if (store.displayTitle(conv).toLowerCase().contains(q)) return true;
      return conv.messages.any((m) => m.text.toLowerCase().contains(q));
    }).toList();
  }

  /// ترحيب شخصي حسب الوقت: صباح الخير / مساء الخير يا {الاسم}.
  String get _greeting {
    final hour = DateTime.now().hour;
    final name = store.me.name;
    if (hour < 12) return 'صباح الخير يا $name ☀️';
    if (hour < 18) return 'مساء الخير يا $name 🌤️';
    return 'مساء النور يا $name 🌙';
  }

  /// اقتراح أصدقاء جدد: مستخدمين لسه مفيش شات خاص بيني وبينهم.
  List<ChatUser> get _friendSuggestions {
    return visibleUsersFor(store.users, store.me)
        .where((u) {
          if (u.id == store.currentUserId) return false;
          if (u.isBanned) return false;
          if (store.dmWith(u.id) != null) return false;
          if (isPersonallyBlocked(store.me, u)) return false;
          return true;
        })
        .take(5)
        .toList();
  }

  /// الشارة الجاية: (اسم الشارة، فاضل كام رسالة، نسبة التقدم).
  ({String name, int remaining, double progress})? get _nextBadge {
    final count = store.messageCountByUser[store.currentUserId] ?? 0;
    const thresholds = [
      (5, 'البرونزية 🥉'),
      (20, 'الفضية 🥈'),
      (50, 'الذهبية ⭐'),
      (100, 'الأسطورية 👑'),
    ];
    for (final (need, name) in thresholds) {
      if (count < need) {
        final prev = thresholds
            .where((t) => t.$1 < need)
            .map((t) => t.$1)
            .fold(0, (a, b) => b > a ? b : a);
        return (
          name: name,
          remaining: need - count,
          progress: (count - prev) / (need - prev),
        );
      }
    }
    return null; // خدت كل الشارات حسب الرسائل
  }

  /// وقت آخر رسالة في القايمة: الساعة (ص/م) لو من النهاردة،
  /// والتاريخ الكامل لو من يوم تاني.
  String _timeLabel(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    if (day == today) return AppTheme.timeLabel(time);
    return '${time.day}/${time.month}/${time.year}';
  }

  /// بيفتح شاشة المحادثة — وبعد الرجوع منها بيحدّث القايمة
  /// (عدادات المقروءة وحالات الرسايل) فوراً.
  Future<void> _openChat(Conversation conv) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(store: store, conversation: conv),
      ),
    );
    if (mounted) setState(() {});
  }

  /// فتح محادثة — لو المجموعة مقفولة بكلمة مرور ولست فاتحها قبل كده،
  /// بيطلب كلمة المرور الأول (نافذة فخمة)، ولو صح بتتفتح وبتتحفظ
  /// إنها اتفتحت فمش هيطلبها تاني.
  Future<void> _openChatWithLockCheck(Conversation conv) async {
    if (!store.isGroupLockedForMe(conv)) {
      await _openChat(conv);
      return;
    }
    final ctrl = TextEditingController();
    var wrong = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.amberChipFor(Theme.of(ctx).brightness),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock, color: Colors.amber),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('🔐 "${store.displayTitle(conv)}" مقفولة'),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'المجموعة دي مقفولة بكلمة مرور من الأدمن — اكتبها عشان تدخل.'),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'كلمة المرور',
                  errorText: wrong ? 'كلمة المرور غلط — جرّب تاني' : null,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final unlocked = await store.unlockGroup(conv.id, ctrl.text);
                if (!context.mounted) return;
                if (unlocked) {
                  Navigator.of(ctx).pop(true);
                } else {
                  setDialogState(() => wrong = true);
                }
              },
              child: const Text('دخول 🔓'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _openChat(conv);
  }

  /// أيقونة شريط سفلي بعدّاد أحمر (عدد الرسائل أو الإشعارات
  /// غير المقروءة) — زي التطبيقات الشهيرة: الرقم على المكان نفسه.
  Widget _badgedIcon(IconData icon, int count) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon),
        if (count > 0)
          Positioned(
            top: -4,
            left: -6,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$count',
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
            ),
          ),
      ],
    );
  }

  // ================= الواجهة: الشريط العلوي + التبويبات =================
  @override
  Widget build(BuildContext context) {
    // التحديث الفوري: أي تغيير من الأدمن (حظر/ميزة/شارة/بث) بيسمّع هنا
    // في نفس اللحظة من غير إعادة تشغيل — عن طريق ChangeNotifier.
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final titles = [
          store.appName,
          'المجموعات 👥',
          'الإشعارات',
          'حسابي',
        ];
        return Scaffold(
          // تبويب «حسابي» ليه AppBar خاص بيه (عنوان + زرار تعديل) —
          // فالشريط الخارجي بيتشال فيه عشان العنوان ميتكررش.
          appBar: _tab == 3
              ? null
              : AppBar(
            title: _tab == 0
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppLogo(
                          logoDataUrl: store.appLogoBase64,
                          size: 28,
                          radius: 8),
                      const SizedBox(width: 8),
                      Text(titles[_tab]),
                    ],
                  )
                : Text(titles[_tab]),
            actions: [
              if (_tab == 0 || _tab == 1)
                IconButton(
                  icon: const Icon(Icons.people),
                  tooltip: 'كل المستخدمين',
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => UsersScreen(store: store),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              if (_tab == 0 || _tab == 1)
                IconButton(
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.notifications),
                      if (store.unreadNotifications > 0)
                        Positioned(
                          top: -4,
                          left: -6,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${store.unreadNotifications}',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 10),
                            ),
                          ),
                        ),
                    ],
                  ),
                  tooltip: 'الإشعارات',
                  onPressed: () => setState(() => _tab = 2),
                ),
              // زر لوحة التحكم بيظهر للأدمن والمشرف بس —
              // المستخدم العادي ما بيشوفوش إطلاقاً.
              if (_isStaff)
                IconButton(
                  icon: const Icon(Icons.admin_panel_settings),
                  tooltip: 'لوحة التحكم',
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AdminLoginScreen(store: store),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
          body: _tab == 0
              ? _buildListTab(groupsOnly: false)
              : _tab == 1
                  ? _buildListTab(groupsOnly: true)
                  : _tab == 2
                      ? NotificationsScreen(store: store)
                      : ProfileScreen(store: store, user: store.me),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _tab,
            selectedItemColor: AppTheme.primary,
            unselectedItemColor: Colors.grey,
            type: BottomNavigationBarType.fixed,
            onTap: (i) => setState(() => _tab = i),
            items: [
              BottomNavigationBarItem(
                icon: _badgedIcon(Icons.chat, store.totalUnreadMessages),
                label: 'المحادثات',
              ),
              BottomNavigationBarItem(
                icon: _badgedIcon(Icons.group, store.totalUnreadGroups),
                label: 'المجموعات',
              ),
              BottomNavigationBarItem(
                icon: _badgedIcon(
                    Icons.notifications, store.unreadNotifications),
                label: 'الإشعارات',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.person),
                label: 'حسابي',
              ),
            ],
          ),
          floatingActionButton:
              (_tab == 0 || _tab == 1) && !store.isSectionHiddenForMe('newChat')
                  ? FloatingActionButton(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => NewChatScreen(store: store),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      child: const Icon(Icons.add),
                    )
                  : null,
        );
      },
    );
  }

  /// تبويب المحادثات أو المجموعات: هيدر بيتمرر مع الصفحة
  /// (بحث + دعم + ترحيب + اقتراح أصدقاء + حالات + تقدّم
  /// الشارة + طلبات المراسلة + تنبيهات الأدمن + البث)،
  /// وتحتها قائمة المحادثات — الضغط المطوّل كتم/أرشفة سريعة.
  Widget _buildListTab({required bool groupsOnly}) {
    final convs = _filtered(groupsOnly);
    final notices = store.noticesForMe;
    final broadcasts = store.broadcastsForMe;
    // الصفحة كلها بتتمرر (مش بس قائمة المحادثات): الهيدر
    // (بحث/ترحيب/حالات/شارة) بيطلع لفوق مع التمرير، وقائمة
    // الأشخاص/المحادثات بتاخد الشاشة كلها — بدل ما كانت
    // مزنوقة في حتة صغيرة تحت كومة كروت ثابتة.
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              if (groupsOnly)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                GroupsDirectoryScreen(store: store),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.explore),
                      label: const Text('اكتشف جروبات 👥'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'ابحث في المحادثات والرسايل...',
                          prefixIcon: const Icon(Icons.search),
                          filled: true,
                          fillColor: AppTheme.inputFillFor(
                              Theme.of(context).brightness),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // زر الدعم 🎧 — خدمة العملاء بضغطة واحدة من الرئيسية
                    // (المساعد الذكي + تذاكري)، بدل ما تبقى مستخبية في البروفايل.
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.primary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primary.withOpacity(0.3),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: IconButton(
                        tooltip: 'خدمة العملاء 🎧',
                        icon: const Icon(Icons.support_agent,
                            color: Colors.white),
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => SupportScreen(store: store),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
              ),
              // ترحيب شخصي حسب الوقت + اقتراح أصدقاء جدد.
              if (_tab == 0 && !groupsOnly)
                Container(
                  width: double.infinity,
                  margin:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.softTintFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _greeting,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF80CBC4)
                              : AppTheme.primary,
                        ),
                      ),
                      if (_friendSuggestions.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('👥 اقتراح أصدقاء جدد:',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 88,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _friendSuggestions.length,
                            itemBuilder: (context, i) {
                              final u = _friendSuggestions[i];
                              return GestureDetector(
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ProfileScreen(store: store, user: u),
                                    ),
                                  );
                                  if (mounted) setState(() {});
                                },
                                child: Container(
                                  width: 76,
                                  margin: const EdgeInsets.only(left: 8),
                                  child: Column(
                                    children: [
                                      UserAvatar(
                                        user: u,
                                        radius: 24,
                                        messageCount:
                                            store.messageCountByUser[u.id] ?? 0,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        u.name.split(' ').first,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              // شريط الحالات فوق (دوائر) — اضغط لمشاهدة الحالة.
              // الارتفاع 80 (مش 76) عشان إطار الصورة الفخم بيزوّد
              // قطر الصورة كام بكسل، فمن غير الـ 4 بكسل الزيادة
              // ممكن يحصل فيض (overflow) 1 بكسل في بعض الخطوط.
              if (_tab == 0 && !groupsOnly)
                Container(
                  height: 80,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: store.activeStatuses.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return GestureDetector(
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => StatusesScreen(store: store),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                          child: Container(
                            width: 64,
                            margin: const EdgeInsets.only(left: 8),
                            child: Column(
                              children: [
                                Stack(
                                  children: [
                                    UserAvatar(
                                      user: store.me,
                                      radius: 24,
                                      messageCount: store.messageCountByUser[
                                              store.me.id] ??
                                          0,
                                    ),
                                    Positioned(
                                      bottom: 0,
                                      left: 0,
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          color: AppTheme.primary,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.add,
                                            size: 16, color: Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                const Text('حالتي',
                                    style: TextStyle(fontSize: 11)),
                              ],
                            ),
                          ),
                        );
                      }
                      final status = store.activeStatuses[index - 1];
                      return GestureDetector(
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => StatusesScreen(store: store),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                        child: Container(
                          width: 64,
                          margin: const EdgeInsets.only(left: 8),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: AppTheme.primary, width: 2),
                                ),
                                child: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Color(status.colorValue),
                                  child: Text(
                                    String.fromCharCode(
                                        status.userName.runes.first),
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                status.userName.split(' ').first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              // شريط تقدّم للشارة الجاية.
              if (_tab == 0 && !groupsOnly && _nextBadge != null)
                Container(
                  width: double.infinity,
                  margin:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.amberSoftFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: Theme.of(context).brightness ==
                                Brightness.dark
                            ? Colors.amber.shade800
                            : Colors.amber.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '🏅 فاضلك ${_nextBadge!.remaining} رسائل للشارة ${_nextBadge!.name}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: _nextBadge!.progress,
                        backgroundColor: AppTheme.amberChipFor(
                            Theme.of(context).brightness),
                        color: Colors.amber,
                      ),
                    ],
                  ),
                ),
              // طلبات مراسلة وصلتني (قبول أو حظر).
              if (_tab == 0)
                ...store.pendingRequestsToMe.map((req) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.blueSoftFor(
                            Theme.of(context).brightness),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.blue),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '💬 طلب مراسلة من ${req.fromUserName}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const Text('عايز يكلّمك في شات خاص — اقبل أو احظر.'),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              ElevatedButton(
                                onPressed: () async {
                                  await store.respondChatRequest(req.id,
                                      accept: true);
                                  if (mounted) setState(() {});
                                },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green),
                                child: const Text('قبول ✅'),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () async {
                                  await store.respondChatRequest(req.id,
                                      accept: false);
                                  if (mounted) setState(() {});
                                },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red),
                                child: const Text('حظر 🚫'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )),
              // تنبيهات الأدمن البارزة (بتظهر فوق كل حاجة).
              ...notices.map((n) => Container(
                    width: double.infinity,
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.redSoftFor(
                          Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '📢 تنبيه من الإدارة: ${n.text}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )),
              // بث/إعلانات الأدمن (شكل مميز ذهبي) — بتظهر مرة واحدة بس:
              // الضغط عليها بيفتح خدمة العملاء وبيقفلها، وزر ✕ بيقفلها
              // من غير ما يفتح حاجة (زي رسالة "أي مشكلة كلّموا الدعم").
              ...broadcasts.map((b) => Container(
                    width: double.infinity,
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.goldSoftFor(
                          Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFA000)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        await store.dismissBroadcast(b.id);
                        if (!mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SupportScreen(store: store),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Icon(Icons.campaign,
                                color: Color(0xFFFFA000)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '📢 ${b.text}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            IconButton(
                              tooltip: 'إخفاء الإعلان',
                              icon: const Icon(Icons.close, size: 18),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () async {
                                await store.dismissBroadcast(b.id);
                                if (mounted) setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
              if (_tab == 0)
                Container(
                  width: double.infinity,
                  margin:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.softTintFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '👋 ${store.welcomeMessage}',
                    style: TextStyle(
                        color: Theme.of(context).brightness ==
                                Brightness.dark
                            ? const Color(0xFF80CBC4)
                            : AppTheme.primary),
                  ),
                ),
            ],
          ),
        ),
        if (convs.isEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 240,
              child: Center(
                child: Text(
                  groupsOnly
                      ? (store.isSectionHiddenForMe('groups')
                          ? 'المجموعات مخفية عنك من الأدمن'
                          : 'مفيش مجموعات لسه — أنشئ واحدة من زر +')
                      : 'مفيش محادثات مطابقة — جرّب كلمة تانية',
                ),
              ),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final conv = convs[index];
                final last = conv.lastMessage;
                final unread = store.unreadCount(conv.id);
                final otherId = conv.isGroup
                    ? null
                    : conv.memberIds.firstWhere(
                        (id) => id != store.currentUserId,
                        orElse: () => '',
                      );
                final other = otherId == null || otherId.isEmpty
                    ? null
                    : store.userById(otherId);
                final otherBadges =
                    other == null ? <BadgeDef>[] : store.userBadges(other);
                final lastIsMine = last?.senderId == store.currentUserId;
                // المجموعة المقفولة بكلمة مرور: معاينة الرسايل مخفية
                // لحد ما يكتب كلمة المرور (الأدمن بيدخل من غيرها).
                final groupLocked = store.isGroupLockedForMe(conv);
                // بادئة آخر رسالة: 👑 قبل اسم المالك عشان رسايله
                // تبان مميزة في قائمة المحادثات كمان.
                final lastPrefix = last == null
                    ? ''
                    : lastIsMine
                        ? 'أنت: '
                        : (last.isAnonymous &&
                                last.senderId != store.currentUserId &&
                                !store.isAdminViewer)
                            ? 'مجهول: '
                            : '${ownerLuxuryVisible(store.userById(last.senderId)) ? '👑 ' : ''}${store.userName(last.senderId)}: ';
                return ListTile(
                  leading: conv.isGroup
                      ? const CircleAvatar(
                          backgroundColor: AppTheme.primary,
                          child: Icon(Icons.group, color: Colors.white),
                        )
                      : UserAvatar(
                          user: other ?? store.me,
                          showOnline: true,
                          messageCount: store
                                  .messageCountByUser[(other ?? store.me).id] ??
                              0,
                        ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          store.displayTitle(conv),
                          style: TextStyle(
                            fontWeight: unread > 0
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (conv.isGlobal)
                        const Text('🌍', style: TextStyle(fontSize: 14)),
                      if (groupLocked)
                        const Icon(Icons.lock, size: 14, color: Colors.amber),
                      if (other != null && other.isVerified)
                        const Icon(Icons.verified,
                            size: 16, color: Colors.blue),
                      if (other != null && ownerLuxuryVisible(other))
                        const Text('👑', style: TextStyle(fontSize: 14)),
                      if (otherBadges.isNotEmpty)
                        Text(
                          otherBadges.first.icon,
                          style: const TextStyle(fontSize: 14),
                        ),
                    ],
                  ),
                  subtitle: Row(
                    children: [
                      if (last != null && lastIsMine)
                        Icon(
                          last.status == MessageStatus.read
                              ? Icons.done_all
                              : last.status == MessageStatus.delivered
                                  ? Icons.done_all
                                  : Icons.check,
                          size: 16,
                          color: last.status == MessageStatus.read
                              ? AppTheme.readBlue
                              : Colors.grey,
                        ),
                      if (last != null && lastIsMine) const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          last == null
                              ? 'ابدأ المحادثة...'
                              : groupLocked
                                  ? '🔒 مجموعة مقفولة — اضغط واكتب كلمة المرور'
                                  : '$lastPrefix${last.displayText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: unread > 0
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (last != null)
                        AppTheme.timeText(
                          _timeLabel(last.time),
                          fontSize: 12,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: AppTheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$unread',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else if (last != null && lastIsMine)
                        Text(
                          last.status == MessageStatus.read
                              ? 'مقروءة ✓✓'
                              : last.status == MessageStatus.delivered
                                  ? 'تم التسليم ✓✓'
                                  : 'تم الإرسال ✓',
                          style:
                              const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      if (conv.isMuted)
                        const Icon(Icons.volume_off,
                            size: 14, color: Colors.grey),
                    ],
                  ),
                  onTap: () => _openChatWithLockCheck(conv),
                  onLongPress: () async {
                    // أرشفة/كتم سريع بالضغط المطوّل.
                    final action = await showDialog<String>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: Text(store.displayTitle(conv)),
                        children: [
                          SimpleDialogOption(
                            onPressed: () => Navigator.of(ctx).pop('mute'),
                            child: Text(conv.isMuted
                                ? 'إلغاء كتم الإشعارات'
                                : 'كتم إشعارات المحادثة'),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.of(ctx).pop('archive'),
                            child: const Text('أرشفة المحادثة'),
                          ),
                        ],
                      ),
                    );
                    if (action == 'mute') {
                      await store.toggleConversationMute(conv.id);
                    } else if (action == 'archive') {
                      await store.toggleConversationArchive(conv.id);
                      if (mounted) setState(() {});
                    }
                  },
                );
              },
              childCount: convs.length,
            ),
          ),
      ],
    );
  }
}
