// leaderboard_screen.dart — شاشة "المتصدرون 🏆":
// ترتيب المستخدمين حسب النقاط (الأعلى أولاً) مع ميداليات للمراكز
// التلاتة الأولى، ومستوى كل واحد، وصفي مميز لو أنا في القائمة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../widgets/user_avatar.dart';

/// شاشة "المتصدرون 🏆": ترتيب المستخدمين حسب النقاط (الأعلى أولاً)
/// مع ميداليات للمراكز التلاتة الأولى ومستوى كل واحد، وصفي مميز
/// لو أنا في القائمة. الترتيب نفسه جاي من `store.leaderboard`
/// (من غير المخفيين — المالك لو خفى نفسه مبيظهرش لغير الطاقم).
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key, required this.store});

  /// مخزن الشات: منه قائمة المتصدرين وعدد رسايل كل مستخدم.
  final ChatStore store;

  /// ميدالية المركز (🥇🥈🥉 للتلاتة الأولى) أو رقم المركز بعد كده.
  String _medal(int rank) {
    switch (rank) {
      case 1:
        return '🥇';
      case 2:
        return '🥈';
      case 3:
        return '🥉';
      default:
        return '#$rank';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المتصدرون 🏆')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final board = store.leaderboard;
          final counts = store.messageCountByUser;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'النقاط بتتجمع من الرسايل 💬 والدخول اليومي 🎁 وإنشاء المجموعات 👥 والشارات 🏅 — ابعت وشارك واطلع الأول! 🚀',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (board.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('لسه مفيش متصدرين.'),
                  ),
                )
              else
                ...board.asMap().entries.map((e) {
                  // المركز = ترتيب العنصر في القائمة + 1.
                  final rank = e.key + 1;
                  final user = e.value;
                  final isMe = user.id == store.currentUserId;
                  // المستوى من النقاط (برونزي/فضي/ذهبي) — مش من عدد الرسايل.
                  final level = pointsLevel(user.points);
                  return Card(
                    color: isMe
                        ? AppTheme.primary.withOpacity(0.12)
                        : null,
                    shape: isMe
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(
                              color: AppTheme.primary,
                              width: 1.5,
                            ),
                          )
                        : null,
                    child: ListTile(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text(
                              _medal(rank),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                          // إطار الأفاتار هنا من عدد الرسايل (userLevel)،
                          // أما لقب "مستوى ..." فمن النقاط (pointsLevel).
                          UserAvatar(
                            user: user,
                            radius: 20,
                            messageCount: counts[user.id] ?? 0,
                          ),
                        ],
                      ),
                      title: Text(
                        '${user.name}${isMe ? ' (أنت)' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        'مستوى ${level.label} ${level.icon}',
                      ),
                      trailing: Text(
                        '${user.points} ⭐',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
