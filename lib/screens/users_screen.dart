// users_screen.dart — قائمة كل المستخدمين: بحث وفلترة، صورة واسم
// وشارة وحالة متصل. الضغط على أي مستخدم يفتح بروفايله ومنه بدء محادثة
// (حسب صلاحيات الحظر بين المستخدمين).
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../core/app_theme.dart';
import '../widgets/badge_chip.dart';
import '../widgets/user_avatar.dart';
import 'profile_screen.dart';

/// شاشة «كل المستخدمين»: دليل شامل فيه بحث نصي وفلترة
/// (الكل / متصل / موثّق / الإدارة والمشرفين) — الضغط على أي
/// مستخدم بيفتح بروفايله، ومنه بدء محادثة أو حظر أو بلاغ.
/// المالك المخفي ما بيظهرش هنا إلا لنفسه ولطاقم الإدارة.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  String _query = '';
  String _filter = 'all'; // all | online | verified | staff

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final q = _query.trim().toLowerCase();
    final users = visibleUsersFor(store.users, store.me).where((u) {
      // القايمة دي دليل شامل: المستخدم يشوف نفسه فيها عشان يعرف
      // شكله وظهوره للناس (المالك بيشوف بطاقته الفخمة بنفسه).
      // المالك المخفي (isHiddenFromUsers) بيظهر لنفسه بس، وباقي
      // المستخدمين العاديين ما يشوفوهوش — ده بيتظبط في visibleUsersFor.
      if (q.isNotEmpty && !u.name.toLowerCase().contains(q)) {
        return false;
      }
      switch (_filter) {
        case 'online':
          if (!isActuallyOnline(presenceAt: u.presenceAt)) return false;
          break;
        case 'verified':
          if (!u.isVerified) return false;
          break;
        case 'staff':
          if (u.role == UserRole.user) return false;
          break;
      }
      return true;
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('كل المستخدمين 👥')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'ابحث عن مستخدم...',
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _filterChip('الكل', 'all'),
                _filterChip('متصل الآن', 'online'),
                _filterChip('موثّق ✅', 'verified'),
                _filterChip('الإدارة والمشرفين', 'staff'),
              ],
            ),
          ),
          Expanded(
            child: users.isEmpty
                ? const Center(child: Text('مفيش مستخدمين مطابقين'))
                : ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      final badges = store.userBadges(user);
                      final pairBlocked = isPairBlocked(store.me, user);
                      // عضو الطاقم (مشرف/أدمن) بياخد بطاقة فخمة مميزة —
                      // والمالك بطاقة ذهبية أرقى من الكل (إلا لو خفى مظهره).
                      final isOwner = user.role == UserRole.superAdmin;
                      final luxuryOwner = ownerLuxuryVisible(user);
                      final staff =
                          isStaffUser(user) && (!isOwner || luxuryOwner);
                      final staffColor = roleAccentFor(
                          Theme.of(context).brightness, user.role);
                      return Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: staff
                            ? BoxDecoration(
                                gradient: LinearGradient(
                                  // في الليلي التدرّجات غامقة عشان النص
                                  // الفاتح (لون الدور) يبان عليها.
                                  colors: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? (user.role == UserRole.moderator
                                          ? const [
                                              Color(0xFF2D1B3D),
                                              Color(0xFF3D2350),
                                            ]
                                          : luxuryOwner
                                              ? const [
                                                  Color(0xFF5A4300),
                                                  Color(0xFF3E2F00),
                                                ]
                                              : const [
                                                  Color(0xFF0D2B45),
                                                  Color(0xFF123A5C),
                                                ])
                                      : (user.role == UserRole.moderator
                                          ? const [
                                              Color(0xFFF3E5F5),
                                              Color(0xFFE1BEE7),
                                            ]
                                          : luxuryOwner
                                              ? const [
                                                  Color(0xFFFFECB3),
                                                  Color(0xFFFFD54F),
                                                ]
                                              // الأدمن المعيّن: أزرق فولاذي
                                              // فاتح — مش ذهبي (الذهبي للمالك بس).
                                              : const [
                                                  Color(0xFFE3F2FD),
                                                  Color(0xFFBBDEFB),
                                                ]),
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: staffColor,
                                    width: luxuryOwner ? 2 : 1.5),
                                boxShadow: luxuryOwner
                                    ? [
                                        BoxShadow(
                                          color: Colors.amber.withOpacity(0.4),
                                          blurRadius: 10,
                                          spreadRadius: 1,
                                        ),
                                      ]
                                    : null,
                              )
                            : null,
                        child: ListTile(
                          leading: UserAvatar(
                              user: user,
                              radius: luxuryOwner ? 30 : 24,
                              showOnline: true,
                              messageCount:
                                  store.messageCountByUser[user.id] ?? 0),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  // (أنت) جنب اسمك — لو الاسم نفسه فيه
                                  // «(أنت)» (زي اسم المالك التجريبي) ما نكررهاش.
                                  '${user.name}${user.id == store.currentUserId && !user.name.contains('(أنت)') ? ' (أنت)' : ''}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    // اسم عضو الطاقم بلون مميز عن الباقي.
                                    color: staff ? staffColor : null,
                                  ),
                                ),
                              ),
                              if (user.isVerified)
                                const Icon(Icons.verified,
                                    size: 16, color: Colors.blue),
                              if (staff) ...[
                                const SizedBox(width: 4),
                                RoleTag(role: user.role, small: true),
                              ],
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${roleLabel(user.role)} • '
                                '${isActuallyOnline(presenceAt: user.presenceAt) ? 'متصل الآن 🟢' : 'غير متصل'}'
                                '${isUserBanned(user) ? ' • محظور' : ''}'
                                '${pairBlocked ? ' • محظور تكلمه' : ''}'
                                '${user.isHiddenFromUsers ? ' • مخفي من القائمة 👻' : ''}',
                              ),
                              if (user.role == UserRole.moderator)
                                const Text(
                                  '🛡️ مشرف التطبيق — بيساعد الأدمن وبيرد على الدعم',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold),
                                ),
                              if (luxuryOwner)
                                const Text(
                                  '👑 مالك التطبيق — صاحب التطبيق، بيتحكم في كل حاجة',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold),
                                ),
                              if (badges.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: BadgeRow(badges: badges, small: true),
                                ),
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ProfileScreen(
                                  store: store,
                                  user: user,
                                ),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// زر فلتر واحد في الشريط الأفقي فوق القايمة — المختار
  /// بيبقى مميز، والضغط عليه بيصفّي القايمة فوراً.
  Widget _filterChip(String label, String value) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }
}
