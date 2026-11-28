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
import '../widgets/user_avatar.dart';
import 'chat_screen.dart';
import 'my_badges_screen.dart';
import 'support_screen.dart';
import 'theme_store_screen.dart';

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

  int get _friendsCount => store.users.length - 1;

  int get _groupsCount => store.conversations
      .where((c) => c.isGroup && c.memberIds.contains(user.id))
      .length;

  int get _messagesCount => store.messageCountByUser[user.id] ?? 0;

  String get _lastActivity {
    DateTime? last;
    for (final conv in store.conversations) {
      for (final msg in conv.messages) {
        if (msg.senderId == user.id &&
            (last == null || msg.time.isAfter(last))) {
          last = msg.time;
        }
      }
    }
    if (last == null) return 'لسه مفيش نشاط';
    final diff = DateTime.now().difference(last);
    if (diff.inMinutes < 60) return 'من ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'من ${diff.inHours} ساعة';
    return 'من ${diff.inDays} يوم';
  }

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

  Future<void> _editProfile() async {
    final nameCtrl = TextEditingController(text: user.name);
    final bioCtrl = TextEditingController(text: user.bio);
    var color = user.avatarColorValue;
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
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _changePassword() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تغيير كلمة سر حسابي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة السر الحالية'),
            ),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة السر الجديدة'),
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
            child: const Text('تغيير'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final done = await store.changeAccountPassword(
        oldCtrl.text,
        newCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(done
                ? '✅ كلمة السر اتغيرت'
                : 'كلمة السر الحالية غلط أو الجديدة قصيرة'),
          ),
        );
      }
    }
  }

  Future<void> _reportUser() async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('الإبلاغ عن ${user.name}'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(labelText: 'سبب البلاغ'),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إرسال البلاغ'),
          ),
        ],
      ),
    );
    if (ok == true && reasonCtrl.text.trim().isNotEmpty && mounted) {
      await store.createReport(
        targetType: 'user',
        targetId: user.id,
        targetUserId: user.id,
        reason: reasonCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ البلاغ اتبعت للأدمن')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = userLevel(_messagesCount);
    final badges = store.userBadges(user);
    final topBadge = store.topBadge(user);
    // إطار صورة البروفايل: المالك بإطار ذهبي فخم دايماً،
    // وباقي المستخدمين بلون أعلى شارة عندهم.
    final isOwner = user.role == UserRole.superAdmin;
    final frameColor = isOwner
        ? const Color(0xFFFFA000)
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
                        border: frameColor == null
                            ? null
                            : Border.all(color: frameColor, width: 4),
                        boxShadow: topBadge?.nameStyle == 'gold' || isOwner
                            ? [
                                BoxShadow(
                                  color: Colors.amber.withOpacity(0.6),
                                  blurRadius: 16,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: UserAvatar(user: user, radius: 56),
                    ),
                    if (isOwner)
                      Positioned(
                        top: -10,
                        right: -6,
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFA000),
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
              // باسم وشكل مميزين عن باقي المستخدمين.
              if (isStaffUser(user)) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: user.role == UserRole.moderator
                          ? const [Color(0xFFF3E5F5), Color(0xFFE1BEE7)]
                          : const [Color(0xFFFFF8E1), Color(0xFFFFECB3)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: roleAccent(user.role), width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        user.role == UserRole.moderator
                            ? Icons.shield
                            : Icons.admin_panel_settings,
                        color: roleAccent(user.role),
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
                      _infoRow('رقم العضوية',
                          user.memberNumber.isEmpty ? '—' : user.memberNumber),
                      _infoRow('تاريخ الانضمام',
                          '${user.joinedAt.day}/${user.joinedAt.month}/${user.joinedAt.year}'),
                      _infoRow('عدد الأصدقاء', '$_friendsCount'),
                      _infoRow('المجموعات', '$_groupsCount'),
                      _infoRow('الرسائل', '$_messagesCount'),
                      _infoRow('آخر نشاط', _lastActivity),
                      _infoRow('الحالة',
                          user.isOnline ? 'متصل الآن 🟢' : 'غير متصل'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!_isMe) ...[
                // أزرار التعامل مع المستخدم ده.
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isPairBlocked(store.me, user) ||
                            isUserBanned(user)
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
                              'sent' => '✅ طلب المراسلة اتبعت — استنى قبوله',
                              'exists' => 'فيه طلب مراسلة بعتته قبل كده',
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
                  value: store.darkMode,
                  onChanged: (v) async {
                    await store.setDarkMode(v);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.palette, color: AppTheme.primary),
                  title: const Text('متجر الثيمات 🎨'),
                  subtitle: const Text('غيّر لون التطبيق وشكل الفقاعات'),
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
                ListTile(
                  leading: const Icon(Icons.lock),
                  title: const Text('تغيير كلمة سر حسابي'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _changePassword,
                ),
                ListTile(
                  leading: const Icon(Icons.alternate_email),
                  title: Text('اسم المستخدم: @${store.me.username}'),
                  subtitle: const Text('اضغط لتغييره — الاسم لازم يكون فريد'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    final ctrl = TextEditingController(text: store.me.username);
                    final err = await showDialog<String?>(
                      context: context,
                      builder: (ctx) => AlertDialog(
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
                            onPressed: () => Navigator.of(ctx).pop(null),
                            child: const Text('إلغاء'),
                          ),
                          ElevatedButton(
                            onPressed: () async {
                              final e =
                                  await store.changeUsername(ctrl.text.trim());
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop(e);
                              }
                            },
                            child: const Text('تغيير'),
                          ),
                        ],
                      ),
                    );
                    if (!context.mounted) return;
                    if (err == null) {
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('✅ اسم المستخدم اتغير')),
                      );
                    } else {
                      final suggestions =
                          store.suggestUsernames(ctrl.text.trim());
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '$err\nجرّب: ${suggestions.join('، ')}',
                          ),
                          duration: const Duration(seconds: 5),
                        ),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('تسجيل الخروج / تبديل مستخدم'),
                  subtitle: const Text('جرّب حساب تاني من الحسابات التجريبية'),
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
                _sectionTitle('المميزات المقفولة عندي 🔒'),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'المزايا دي مقفولة افتراضياً لحد ما الأدمن يفتحها — '
                    'اضغط "اطلب التفعيل" وهيتبعت طلب للأدمن.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                ...AppConstants.allFeatures.map((feature) {
                  final enabled = store.hasFeature(store.me, feature);
                  return ListTile(
                    leading: Icon(
                      enabled ? Icons.lock_open : Icons.lock,
                      color: enabled ? Colors.green : Colors.grey,
                    ),
                    title: Text(AppConstants.featureNames[feature] ?? feature),
                    subtitle: Text(enabled
                        ? 'مفعّلة ✅'
                        : 'مقفولة 🔒 — اطلب التفعيل من الأدمن'),
                    trailing: enabled
                        ? null
                        : TextButton(
                            onPressed: () async {
                              await store.createTicket(
                                'طلب تفعيل ميزة: ${AppConstants.featureNames[feature]}',
                                'لو سمحت فعّل لي ميزة "${AppConstants.featureNames[feature]}" عشان محتاجها.',
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content:
                                        Text('✅ الطلب اتبعت للأدمن كتذكرة'),
                                  ),
                                );
                              }
                            },
                            child: const Text('اطلب التفعيل'),
                          ),
                  );
                }),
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
                      leading: UserAvatar(user: blocked, radius: 18),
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
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async {
                    await store.createReport(
                      targetType: 'user',
                      targetId: 'general',
                      targetUserId: store.currentUserId,
                      reason: 'بلاغ عام عن التطبيق',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('✅ البلاغ اتبعت للأدمن')),
                      );
                    }
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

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
