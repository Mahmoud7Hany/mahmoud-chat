// users_screen.dart — قائمة كل المستخدمين: بحث وفلترة، صورة واسم
// وشارة وحالة متصل. الضغط على أي مستخدم يفتح بروفايله ومنه بدء محادثة
// (حسب صلاحيات الحظر بين المستخدمين).
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../widgets/badge_chip.dart';
import '../widgets/user_avatar.dart';
import 'profile_screen.dart';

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
    final users = store.users.where((u) {
      if (u.id == store.currentUserId) return false; // أنا مش في القائمة
      if (q.isNotEmpty && !u.name.toLowerCase().contains(q)) {
        return false;
      }
      switch (_filter) {
        case 'online':
          if (!u.isOnline) return false;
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
                fillColor: Colors.white,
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
                      final pairBlocked =
                          isPairBlocked(store.me, user);
                      return ListTile(
                        leading: UserAvatar(user: user, showOnline: true),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                user.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (user.isVerified)
                              const Icon(Icons.verified,
                                  size: 16, color: Colors.blue),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${roleLabel(user.role)} • '
                              '${user.isOnline ? 'متصل الآن 🟢' : 'غير متصل'}'
                              '${isUserBanned(user) ? ' • محظور' : ''}'
                              '${pairBlocked ? ' • محظور تكلمه' : ''}',
                            ),
                            if (badges.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: 4),
                                child: BadgeRow(
                                    badges: badges, small: true),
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
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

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
