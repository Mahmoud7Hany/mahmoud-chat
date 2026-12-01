// profile_screen.dart — البروفايل الكامل + صفحة "حسابي":
// صورة كبيرة، الاسم والشارات (اضغط على أي شارة لشرحها)، نبذة/حالة،
// رقم العضوية وتاريخ الانضمام، عدد الأصدقاء والمجموعات والرسائل، آخر نشاط.
// "حسابي": تعديل الاسم والصورة والحالة، إعدادات الخصوصية (مين يشوف
// صورتي وحالتي وآخر ظهور)، إعدادات الإشعارات لكل محادثة، تغيير كلمة السر،
// قائمة المحظورين عندي، الأرشيف، المميزات المقفولة، خدمة العملاء، البلاغ.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../widgets/badge_chip.dart';
import '../widgets/report_dialog.dart';
import '../widgets/user_avatar.dart';
import 'chat_screen.dart';
import 'leaderboard_screen.dart';
import 'locked_features_screen.dart';
import 'my_badges_screen.dart';
import 'my_reports_screen.dart';
import 'points_screen.dart';
import 'support_screen.dart';
import 'theme_store_screen.dart';

/// شاشة البروفايل: بتعرض بروفايل أي مستخدم (صورة كبيرة
/// بإطار مميز حسب الشارة/الدور، شارات، إحصائيات، آخر نشاط)،
/// ولو بروفايلي أنا بتتحول لصفحة «حسابي» — تعديل البروفايل
/// وكلمة السر واسم المستخدم، إعدادات (ليلي/ثيمات/إشعارات)،
/// خصوصية، إشعارات كل محادثة، نقاطي، مزاياي، محظوريني،
/// الأرشيف، وخدمة العملاء والبلاغات.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.store, required this.user});

  final ChatStore store;
  final ChatUser user;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  ChatStore get store => widget.store;
  ChatUser get user => widget.user;
  bool get _isMe => user.id == store.currentUserId;

  // «الأصدقاء» هنا = كل المستخدمين التانيين (مفيش قائمة أصدقاء منفصلة).
  int get _friendsCount => store.users.length - 1;

  int get _groupsCount => store.conversations
      .where((c) => c.isGroup && c.memberIds.contains(user.id))
      .length;

  int get _messagesCount => store.messageCountByUser[user.id] ?? 0;

  /// سطر «آخر نشاط» في بطاقة الإحصائيات — من آخر رسالة
  /// بعتها (احتياطي لو مفيش «آخر ظهور» مسجّل)، أو «متصل
  /// الآن» لو فاتح دلوقتي، أو «مخفي» لو قافل آخر ظهوره عني.
  String get _lastActivity {
    // آخر رسالة بعتها (احتياطي لو مفيش "آخر ظهور" مسجّل).
    DateTime? lastMsg;
    for (final conv in store.conversations) {
      for (final msg in conv.messages) {
        if (msg.senderId == user.id &&
            (lastMsg == null || msg.time.isAfter(lastMsg))) {
          lastMsg = msg.time;
        }
      }
    }
    // لو فاتح دلوقتي بيبان "متصل الآن" مش آخر وقت قديم؛
    // ولو قافل آخر ظهوره عن غيره بيبان "مخفي".
    return lastActivityLabel(
      lastSeenAt: user.lastSeenAt,
      lastMessageAt: lastMsg,
      hidden: !_isMe && user.whoCanSeeLastSeen == 'nobody',
      presenceAt: user.presenceAt,
    );
  }

  /// نافذة شرح شارة (أو صح التوثيق): إيه الشارة دي وبتتاخد إزاي.
  void _showBadgeInfo(String badgeKey) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الشارة'),
        content: Text(badgeExplanation(badgeKey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// نافذة تعديل بروفايلي: الاسم والنبذة ولون الصورة —
  /// وشكل الإطار الفخم للمالك وحده (الأدمن والمشرف ليهم
  /// لون دورهم ومش بيختاروا).
  Future<void> _editProfile() async {
    final nameCtrl = TextEditingController(text: user.name);
    final bioCtrl = TextEditingController(text: user.bio);
    var color = user.avatarColorValue;
    var frame = user.avatarFrame; // شكل الإطار الفخم (للطاقم)
    const colors = [
      0xFF00796B,
      0xFF1565C0,
      0xFF6A1B9A,
      0xFFE65100,
      0xFFC62828,
      0xFF2E7D32,
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('تعديل البروفايل'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'الاسم'),
              ),
              TextField(
                controller: bioCtrl,
                decoration: const InputDecoration(labelText: 'النبذة / الحالة'),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('لون الصورة:'),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: colors.map((c) {
                  return GestureDetector(
                    onTap: () => setDialog(() => color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: color == c
                            ? Border.all(color: Colors.black, width: 3)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              // شكل الإطار الفخم حوالين الصورة (للمالك وحده 👑 —
              // الأدمن المعيّن والمشرف ليهم لون دورهم ومش بيختاروا).
              if (user.role == UserRole.superAdmin) ...[
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text('شكل الإطار الفخم:'),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: avatarFrameOptions.map((opt) {
                    final look = avatarFrameLook(
                      // المعاينة بصورة المالك عشان توري شكله الفخم فعلاً.
                      ChatUser(
                          id: 'preview',
                          name: 'X',
                          role: UserRole.superAdmin,
                          avatarFrame: opt.key),
                    );
                    final selected = frame == opt.key;
                    return GestureDetector(
                      onTap: () => setDialog(() => frame = opt.key),
                      child: Column(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: look.gradient,
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                              border: selected
                                  ? Border.all(color: Colors.black, width: 3)
                                  : null,
                            ),
                            child: const Icon(Icons.workspace_premium,
                                size: 18, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(opt.label, style: const TextStyle(fontSize: 10)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await store.updateMyProfile(
        name: nameCtrl.text,
        bio: bioCtrl.text,
        avatarColorValue: color,
        avatarFrame: frame,
      );
      if (mounted) setState(() {});
    }
  }

  /// تغيير كلمة سر حسابي: الحالية + الجديدة + تأكيد الجديدة —
  /// كل فشل برسالة عربية مميزة (1.5.3+44)، ومفيش أي تغيير
  /// بيحصل على أي فشل. كل حقل فيه زرار عين (إظهار/إخفاء).
  Future<void> _changePassword() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var obscureOld = true;
    var obscureNew = true;
    var obscureConfirm = true;
    String? error;
    String messageFor(String code) {
      final min = ChatStore.minPasswordLength;
      switch (code) {
        case 'empty':
          return 'املا كل الحقول الأول';
        case 'too-short':
          return 'كلمة السر الجديدة لازم تكون $min حروف على الأقل';
        case 'same':
          return 'كلمة السر الجديدة لازم تختلف عن الحالية';
        case 'mismatch':
          return 'تأكيد كلمة السر مش مطابق للجديدة';
        case 'wrong-current':
          return 'كلمة السر الحالية غلط';
        case 'network':
          return 'مشكلة في الاتصال — اتأكد من النت وحاول تاني';
        case 'too-many':
          return 'محاولات كتير — استنى شوية وحاول تاني';
        case 'recent-login':
          return 'لازم تدخل تاني من الأول (الدخول الحالي قديم) — سجّل خروج وادخل تاني وبعدين غيّر الباسورد';
        default:
          return 'حصلت مشكلة — حاول تاني';
      }
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('تغيير كلمة سر حسابي'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldCtrl,
                obscureText: obscureOld,
                decoration: InputDecoration(
                  labelText: 'كلمة السر الحالية',
                  suffixIcon: IconButton(
                    icon: Icon(obscureOld
                        ? Icons.visibility_off
                        : Icons.visibility),
                    tooltip: 'إظهار/إخفاء كلمة السر',
                    onPressed: () =>
                        setDialog(() => obscureOld = !obscureOld),
                  ),
                ),
              ),
              TextField(
                controller: newCtrl,
                obscureText: obscureNew,
                decoration: InputDecoration(
                  labelText: 'كلمة السر الجديدة',
                  suffixIcon: IconButton(
                    icon: Icon(obscureNew
                        ? Icons.visibility_off
                        : Icons.visibility),
                    tooltip: 'إظهار/إخفاء كلمة السر',
                    onPressed: () =>
                        setDialog(() => obscureNew = !obscureNew),
                  ),
                ),
              ),
              TextField(
                controller: confirmCtrl,
                obscureText: obscureConfirm,
                decoration: InputDecoration(
                  labelText: 'تأكيد كلمة السر الجديدة',
                  suffixIcon: IconButton(
                    icon: Icon(obscureConfirm
                        ? Icons.visibility_off
                        : Icons.visibility),
                    tooltip: 'إظهار/إخفاء كلمة السر',
                    onPressed: () =>
                        setDialog(() => obscureConfirm = !obscureConfirm),
                  ),
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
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
                final min = ChatStore.minPasswordLength;
                String? code;
                if (oldCtrl.text.isEmpty ||
                    newCtrl.text.isEmpty ||
                    confirmCtrl.text.isEmpty) {
                  code = 'empty';
                } else if (newCtrl.text.trim().length < min) {
                  code = 'too-short';
                } else if (newCtrl.text.trim() == oldCtrl.text) {
                  code = 'same';
                } else if (confirmCtrl.text != newCtrl.text) {
                  code = 'mismatch';
                }
                if (code != null) {
                  setDialog(() => error = messageFor(code!));
                  return;
                }
                final result = await store.changeAccountPassword(
                  oldCtrl.text,
                  newCtrl.text,
                );
                if (result == 'ok') {
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } else {
                  setDialog(() => error = messageFor(result));
                }
              },
              child: const Text('تغيير'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ كلمة السر اتغيرت')),
      );
    }
  }

  /// الإبلاغ عن المستخدم ده: السبب + وصف المشكلة بيروحوا
  /// للدعم، والرد بيوصلني أنا بس في الإشعارات.
  Future<void> _reportUser() async {
    final form = await showReportForm(
      context,
      title: 'الإبلاغ عن ${user.name}',
    );
    if (form == null || !mounted) return;
    await store.createReport(
      targetType: 'user',
      targetId: user.id,
      targetUserId: user.id,
      reason: form.reason,
      description: form.description,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('✅ البلاغ اتبعت للدعم — هيرد عليك في الإشعارات')),
      );
    }
  }

  /// بلاغ عن مشكلة عامة (مش عن شخص أو رسالة): السبب + إيه المشكلة،
  /// بيروح للدعم والرد بيظهر ليا أنا بس.
  Future<void> _reportGeneralProblem() async {
    final form = await showReportForm(
      context,
      title: 'الإبلاغ عن مشكلة عامة',
    );
    if (form == null || !mounted) return;
    await store.createReport(
      targetType: 'general',
      targetId: 'general',
      targetUserId: '',
      reason: form.reason,
      description: form.description,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('✅ البلاغ اتبعت للدعم — هيرد عليك في الإشعارات')),
      );
    }
  }

  // ================= واجهة البروفايل =================
  // فوق: الصورة الكبيرة + الاسم + الشارات + بانر الطاقم +
  // شارة المستوى + بطاقة الإحصائيات.
  // لو بروفايل حد تاني: بانر الحظر + أزرار مراسلة/حظر/بلاغ.
  // لو «حسابي»: أقسام الإعدادات (مظهري/شاراتي/الإعدادات/
  // الخصوصية/إشعارات المحادثات/النقاط/المزايا/المحظورين/
  // الأرشيف/الدعم والبلاغ).
  @override
  Widget build(BuildContext context) {
    final level = userLevel(_messagesCount);
    final badges = store.userBadges(user);
    final topBadge = store.topBadge(user);
    // إطار صورة البروفايل: الطاقم بإطار فخم حسب الشكل المختار
    // (افتراضياً ذهبي للمالك والأدمن وبنفسجي للمشرف)،
    // وباقي المستخدمين بلون أعلى شارة عندهم.
    final isOwner = user.role == UserRole.superAdmin;
    final showLuxury =
        user.role != UserRole.user && !(isOwner && user.hideLuxuryLook);
    final frameLook = avatarFrameLook(user);
    final frameColor = showLuxury
        ? null
        : topBadge == null
            ? null
            : Color(topBadge.colorValue);
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(_isMe ? 'حسابي' : user.name),
            actions: [
              if (_isMe)
                IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: 'تعديل البروفايل',
                  onPressed: _editProfile,
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // البروفايل: صورة كبيرة بإطار مميز حسب أعلى شارة —
              // والمالك بإطار ذهبي فخم وتاج ذهبي فوق الصورة.
              Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: showLuxury
                            ? LinearGradient(
                                colors: frameLook.gradient,
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              )
                            : null,
                        border: frameColor == null
                            ? null
                            : Border.all(color: frameColor, width: 4),
                        boxShadow: topBadge?.nameStyle == 'gold' || showLuxury
                            ? [
                                BoxShadow(
                                  color: (showLuxury
                                          ? frameLook.glow
                                          : Colors.amber)
                                      .withOpacity(0.6),
                                  blurRadius: 16,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: UserAvatar(
                        user: user,
                        radius: 56,
                        messageCount: _messagesCount,
                      ),
                    ),
                    if (ownerLuxuryVisible(user))
                      Positioned(
                        top: -10,
                        right: -6,
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: frameLook.badge,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.workspace_premium,
                              color: Colors.white, size: 24),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // الاسم بلون مميز حسب الشارة + صح التوثيق.
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      user.name,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: topBadge?.nameStyle == 'gold'
                            ? const Color(0xFFFFA000)
                            : null,
                      ),
                    ),
                    if (user.isVerified) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => _showBadgeInfo('verified'),
                        child: const Icon(Icons.verified,
                            color: Colors.blue, size: 24),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  '${roleLabel(user.role)} • ${user.bio.isEmpty ? 'من غير نبذة' : user.bio}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: BadgeRow(badges: badges)),
              // بانر فخم لطاقم الإدارة: المشرف والأدمن بيظهروا
              // باسم وشكل مميزين عن باقي المستخدمين — والمالك
              // بس لو مظهره الفخم مش مخفي.
              if (isStaffUser(user) &&
                  !(user.role == UserRole.superAdmin &&
                      user.hideLuxuryLook)) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: Theme.of(context).brightness == Brightness.dark
                          ? (user.role == UserRole.moderator
                              ? const [Color(0xFF2D1B3D), Color(0xFF3D2350)]
                              : const [Color(0xFF3E2F00), Color(0xFF4A3400)])
                          : (user.role == UserRole.moderator
                              ? const [Color(0xFFF3E5F5), Color(0xFFE1BEE7)]
                              : const [
                                  Color(0xFFFFF8E1),
                                  Color(0xFFFFECB3)
                                ]),
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(
                            color: roleAccentFor(
                                Theme.of(context).brightness, user.role),
                            width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        user.role == UserRole.moderator
                            ? Icons.shield
                            : Icons.admin_panel_settings,
                        color: roleAccentFor(
                            Theme.of(context).brightness, user.role),
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RoleTag(role: user.role),
                            const SizedBox(height: 4),
                            Text(
                              staffDescription(user.role),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              // شارة المستوى (اضغط لشرحها).
              Center(
                child: GestureDetector(
                  onTap: () => showLevelExplanation(context, level.tier),
                  child: Chip(
                    avatar: Text('⭐' * level.stars),
                    label: Text('${level.label} • مستوى ${level.tier}'),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // إحصائيات البروفايل.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _infoRow(
                          'رقم العضوية',
                          user.memberNumber.isEmpty ? '—' : user.memberNumber,
                          ltrValue: true),
                      _infoRow('تاريخ الانضمام',
                          '${user.joinedAt.day}/${user.joinedAt.month}/${user.joinedAt.year}'),
                      _infoRow('عدد الأصدقاء', '$_friendsCount'),
                      _infoRow('المجموعات', '$_groupsCount'),
                      _infoRow('الرسائل', '$_messagesCount'),
                      _infoRow('آخر نشاط', _lastActivity),
                      _infoRow(
                          'الحالة',
                          isActuallyOnline(presenceAt: user.presenceAt)
                              ? 'متصل الآن 🟢'
                              : 'غير متصل'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!_isMe) ...[
                // بانر حالة الحظر — واضح للمستخدم لما يفتح بروفايل حد:
                // أنا حظرته / هو حظرني / الأدمن منع المحادثة / محظور من التطبيق.
                Builder(
                  builder: (context) {
                    final iBlockedHim =
                        store.me.personalBlockedIds.contains(user.id);
                    final heBlockedMe =
                        user.personalBlockedIds.contains(store.me.id);
                    final pairBlocked = isPairBlocked(store.me, user);
                    final banned = isUserBanned(user);
                    String? banner;
                    Color bannerColor = Colors.red;
                    if (banned) {
                      banner = '⛔ ${user.name} محظور من التطبيق حالياً';
                    } else if (iBlockedHim) {
                      banner =
                          '🚫 أنت حظرت ${user.name} — مش هيقدر يكلمك. فك الحظر من الزرار تحت عشان ترجع تكلمه.';
                    } else if (heBlockedMe) {
                      banner = '🚫 ${user.name} حظرك — مش هتقدر تبعتله رسايل.';
                    } else if (pairBlocked) {
                      banner = '⛔ الأدمن منع المحادثة بينكم.';
                      bannerColor = Colors.amber;
                    }
                    if (banner == null) return const SizedBox.shrink();
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: bannerColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: bannerColor),
                      ),
                      child: Text(
                        banner,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: bannerColor == Colors.amber
                              ? Colors.brown
                              : Colors.red,
                        ),
                      ),
                    );
                  },
                ),
                // أزرار التعامل مع المستخدم ده.
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isPairBlocked(store.me, user) ||
                            isUserBanned(user) ||
                            isPersonallyBlocked(store.me, user) ||
                            store.chatRequests.any((r) =>
                                r.fromUserId == store.me.id &&
                                r.toUserId == user.id &&
                                r.status == ChatRequestStatus.pending)
                        ? null
                        : () async {
                            // لو فيه شات خاص موجود: افتحه. لو مفيش:
                            // ابعت طلب مراسلة (قبول أو حظر).
                            final existing = store.dmWith(user.id);
                            if (existing != null) {
                              if (!context.mounted) return;
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                      store: store, conversation: existing),
                                ),
                              );
                              return;
                            }
                            final result = await store.sendChatRequest(user.id);
                            if (!context.mounted) return;
                            final msg = switch (result) {
                              'ok' => '✅ طلب المراسلة اتبعت — استنى قبوله',
                              'exists' => 'فيه طلب مراسلة بعتته قبل كده',
                              'alreadySent' =>
                                'فيه طلب مراسلة بعتته قبل كده',
                              'blocked' => '🚫 المستخدم ده محظور عندك أو حظرك',
                              'self' => 'مش هينفع تبعت لنفسك',
                              _ => 'حصلت مشكلة، جرّب تاني',
                            };
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          },
                    icon: const Icon(Icons.chat),
                    label: Text(
                      isUserBanned(user)
                          ? 'المستخدم ده محظور'
                          : isPairBlocked(store.me, user)
                              ? 'الأدمن منع المحادثة بينكم'
                              : store.me.personalBlockedIds.contains(user.id)
                                  ? 'أنت حظرت ${user.name} 🚫'
                                  : user.personalBlockedIds
                                          .contains(store.me.id)
                                      ? '${user.name} حظرك 🚫'
                                      : store.chatRequests.any((r) =>
                                              r.fromUserId == store.me.id &&
                                              r.toUserId == user.id &&
                                              r.status ==
                                                  ChatRequestStatus.pending)
                                          ? '⏳ طلبك اتبعت — مستني القبول'
                                          : 'ابعت رسالة 💬',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          // حصانة الأدمن: محدش يقدر يحظر الأدمن إطلاقاً.
                          final result = await store.blockUser(user.id);
                          if (!context.mounted) return;
                          if (result == 'admin') {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('⛔ لا يمكن حظر الأدمن'),
                              ),
                            );
                            return;
                          }
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.block),
                        label: Text(
                          store.me.personalBlockedIds.contains(user.id)
                              ? 'فك حظري ليه'
                              : 'حظر الشخص ده',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reportUser,
                        icon: const Icon(Icons.flag, color: Colors.red),
                        label: const Text('الإبلاغ عنه'),
                      ),
                    ),
                  ],
                ),
              ],
              if (_isMe) ...[
                if (user.role == UserRole.superAdmin) ...[
                  _sectionTitle('مظهري كمالك 👑'),
                  SwitchListTile(
                    title: const Text('إظهار مظهري الفخم 👑'),
                    subtitle: const Text(
                        'إطاري الذهبي والتاج والـ 👑 في كل مكان — لو قفلتها هبان مستخدم عادي'),
                    value: !user.hideLuxuryLook,
                    activeColor: AppTheme.primary,
                    onChanged: (v) async {
                      await store.setHideLuxuryLook(!v);
                      if (mounted) setState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('ظاهر للجميع 👑'),
                    subtitle: const Text(
                        'لما تكون ظاهر، كل المستخدمين يشوفوك في «كل المستخدمين» و«محادثة جديدة» بشكل فخم 👑 — ولما تخفي نفسك، محدش يشوفك في القوائم (لكن رسايلك ومحادثاتك بتفضل ظاهرة، وطاقم الإدارة بيفضل شايفك بعلامة «مخفي»).'),
                    value: !user.isHiddenFromUsers,
                    activeColor: AppTheme.primary,
                    onChanged: (v) async {
                      await store.setHideFromUsers(!v);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
                _sectionTitle('شاراتي'),
                ListTile(
                  leading: const Icon(Icons.emoji_events, color: Colors.amber),
                  title: const Text('شاراتي والمزايا'),
                  subtitle: Text(
                      '${badges.length} شارة — اضغط عشان تشوف المقفول وشروطه'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MyBadgesScreen(store: store),
                      ),
                    );
                  },
                ),
                _sectionTitle('الإعدادات'),
                SwitchListTile(
                  title: const Text('الوضع الليلي 🌙'),
                  subtitle: Text(store.darkMode
                      ? 'مفعّل ✅ — ألوان غامقة مريحة للعين'
                      : 'مطفي — ألوان فاتحة'),
                  value: store.darkMode,
                  onChanged: (v) async {
                    await store.setDarkMode(v);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.palette, color: AppTheme.primary),
                  title: const Text('متجر الثيمات 🎨'),
                  subtitle: Text(store.hasFeature(
                          store.me, AppConstants.featureCustomTheme)
                      ? 'غيّر لون التطبيق وشكل الفقاعات'
                      : 'مقفول 🔒 — اضغط عشان تطلب التفعيل'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ThemeStoreScreen(store: store),
                      ),
                    );
                  },
                ),
                SwitchListTile(
                  title: const Text('الإشعارات داخل التطبيق 🔔'),
                  value: store.notificationsEnabled,
                  onChanged: (v) async {
                    await store.setNotificationsEnabled(v);
                  },
                ),
                SwitchListTile(
                  title: const Text('إشعارات المتصفح 🔔'),
                  subtitle: const Text(
                      'إشعار نظام لما توصلك رسالة وأنت في تبويب تاني — بيطلب إذن المتصفح أول مرة.'),
                  value: store.browserNotificationsEnabled,
                  onChanged: (v) async {
                    await store.setBrowserNotificationsEnabled(v);
                    if (mounted) setState(() {});
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.lock),
                  title: const Text('تغيير كلمة سر حسابي'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _changePassword,
                ),
                ListTile(
                  leading: const Icon(Icons.alternate_email),
                  title: Text('اسم المستخدم: @${store.me.username}'),
                  subtitle:
                      const Text('لتغيير اسم المستخدم تواصل مع الدعم'),
                  trailing: const Icon(Icons.support_agent),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SupportScreen(store: store),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('تسجيل الخروج / تبديل مستخدم'),
                  subtitle: const Text('سجّل خروج وادخل بحساب تاني'),
                  onTap: () async {
                    await store.logout();
                  },
                ),
                _sectionTitle('الخصوصية — مين يشوف بياناتي؟'),
                _privacyTile(
                  'صورتي',
                  store.me.whoCanSeePhoto,
                  (v) => store.setPrivacy(photo: v),
                ),
                _privacyTile(
                  'حالتي / النبذة',
                  store.me.whoCanSeeStatus,
                  (v) => store.setPrivacy(status: v),
                ),
                _privacyTile(
                  'آخر ظهور',
                  store.me.whoCanSeeLastSeen,
                  (v) => store.setPrivacy(lastSeen: v),
                ),
                _sectionTitle('إشعارات كل محادثة'),
                ...store.conversations.map((conv) {
                  return SwitchListTile(
                    title: Text('إشعارات: ${conv.title}'),
                    subtitle: Text(conv.isMuted ? 'مكتومة 🔕' : 'شغالة 🔔'),
                    value: !conv.isMuted,
                    onChanged: (v) async {
                      await store.toggleConversationMute(conv.id);
                    },
                  );
                }),
                _sectionTitle('النقاط والمكافآت ⭐'),
                ListTile(
                  leading: const Icon(Icons.stars, color: Colors.amber),
                  title: const Text('نقاطي ⭐'),
                  subtitle: Text(
                      'عندك ${store.me.points} نقطة • مستوى ${pointsLevel(store.me.points).label} ${pointsLevel(store.me.points).icon} — شوف المكافآت واستبدل'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PointsScreen(store: store),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                ListTile(
                  leading:
                      const Icon(Icons.emoji_events, color: Colors.amber),
                  title: const Text('المتصدرون 🏆'),
                  subtitle: const Text(
                      'ترتيب المستخدمين حسب النقاط — مين الأول؟'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LeaderboardScreen(store: store),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _sectionTitle('المزايا 🔓'),
                ListTile(
                  leading: const Icon(Icons.lock, color: Colors.amber),
                  title: const Text('المزايا المقفولة عندي 🔒'),
                  subtitle: Text(
                      'عندك ${AppConstants.allFeatures.where((f) => !store.hasFeature(store.me, f)).length} ميزة مقفولة من ${AppConstants.allFeatures.length} — شوفهم كلهم منظمين واطلب التفعيل'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LockedFeaturesScreen(store: store),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _sectionTitle('قائمة المحظورين عندي 🚫'),
                if (store.me.personalBlockedIds.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('مفيش حد محظور عندك',
                        style: TextStyle(color: Colors.grey)),
                  )
                else
                  ...store.me.personalBlockedIds.map((id) {
                    final blocked = store.userById(id);
                    return ListTile(
                      leading: UserAvatar(
                        user: blocked,
                        radius: 18,
                        messageCount: store.messageCountByUser[blocked.id] ?? 0,
                      ),
                      title: Text(blocked.name),
                      trailing: TextButton(
                        onPressed: () async {
                          await store.togglePersonalBlock(id);
                        },
                        child: const Text('فك الحظر'),
                      ),
                    );
                  }),
                _sectionTitle('الأرشيف 🗄️'),
                if (store.archivedConversations.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('مفيش محادثات مؤرشفة',
                        style: TextStyle(color: Colors.grey)),
                  )
                else
                  ...store.archivedConversations.map((conv) {
                    return ListTile(
                      leading: const Icon(Icons.archive),
                      title: Text(conv.title),
                      trailing: TextButton(
                        onPressed: () async {
                          await store.toggleConversationArchive(conv.id);
                        },
                        child: const Text('إلغاء الأرشفة'),
                      ),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChatScreen(store: store, conversation: conv),
                          ),
                        );
                      },
                    );
                  }),
                _sectionTitle('خدمة العملاء والبلاغ'),
                ListTile(
                  leading:
                      const Icon(Icons.support_agent, color: AppTheme.primary),
                  title: const Text('تواصل مع خدمة العملاء'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SupportScreen(store: store),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.flag, color: Colors.red),
                  title: const Text('الإبلاغ عن مشكلة عامة'),
                  subtitle: const Text(
                      'حدد السبب واشرح المشكلة — بيروح للدعم والرد بيظهر لك أنت بس'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _reportGeneralProblem,
                ),
                ListTile(
                  leading:
                      const Icon(Icons.outgoing_mail, color: AppTheme.primary),
                  title: const Text('بلاغاتي 🚩'),
                  subtitle: Text(
                      'بلاغاتك وحالتها ورد الأدمن عليها (${store.reports.where((r) => r.reporterId == store.currentUserId).length})'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MyReportsScreen(store: store),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// صف إحصائية واحد في بطاقة البروفايل (التسمية رمادي
  /// والقيمة عريضة على الطرف التاني).
  Widget _infoRow(String label, String value, {bool ltrValue = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value,
              textDirection: ltrValue ? TextDirection.ltr : null,
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  /// عنوان قسم في صفحة «حسابي» (شاراتي / الإعدادات / الخصوصية...).
  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppTheme.primary,
        ),
      ),
    );
  }

  /// صف خصوصية واحد (صورتي / حالتي / آخر ظهور) بقائمة
  /// منسدلة: الكل / جهات اتصالي بس / لا أحد.
  Widget _privacyTile(
    String label,
    String current,
    Future<void> Function(String) onChanged,
  ) {
    const options = {
      'everyone': 'الكل',
      'contacts': 'جهات اتصالي بس',
      'nobody': 'لا أحد',
    };
    return ListTile(
      title: Text(label),
      trailing: DropdownButton<String>(
        value: current,
        items: options.entries
            .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
