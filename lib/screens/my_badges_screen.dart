// my_badges_screen.dart — شاشة "شاراتي":
// شاراتي الحالية + المزايا اللي اتفتحت لي بسبب كل شارة،
// والشارات اللي لسه مقفولة وشروطها، ورسائل الاحتفال بالشارات.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../widgets/badge_chip.dart';

class MyBadgesScreen extends StatelessWidget {
  const MyBadgesScreen({super.key, required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final me = store.me;
    final myBadges = store.userBadges(me);
    final myIds = me.badgeIds.toSet();
    final locked =
        store.badgeDefs.where((b) => !myIds.contains(b.id)).toList();
    final counts = store.messageCountByUser;
    // رسائل الاحتفال بالشارات (من مركز الإشعارات).
    final awardNotes = store.notifications
        .where((n) => n.kind == 'badge')
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('شاراتي 🎖️')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'شاراتي الحالية',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (myBadges.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'لسه مفيش شارات — حقق شروط أي شارة تحت عشان تاخدها، أو استنى الأدمن يمنحك واحدة.'),
                  ),
                )
              else
                ...myBadges.map((badge) {
                  final perks = badge.perks.entries
                      .where((e) => e.value)
                      .map((e) => e.key)
                      .toList();
                  return Card(
                    color: Color(badge.colorValue).withOpacity(0.08),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(badge.icon,
                                  style: const TextStyle(fontSize: 28)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  badge.name,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: Color(badge.colorValue),
                                  ),
                                ),
                              ),
                              BadgeChip(badge: badge, small: true),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('الشرط: ${badge.conditionLabel}'),
                          const SizedBox(height: 6),
                          const Text(
                            'المزايا اللي اتفتحت لك بسبب الشارة دي:',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (perks.isEmpty)
                            const Text('• شارة شرفية (من غير مزايا إضافية)')
                          else
                            ...perks.map((p) => Text(
                                  '• ${BadgeChip(badge: badge).toString().isEmpty ? '' : ''}${_perkName(p)} ✅',
                                )),
                          if (badge.extraMessageLimit > 0)
                            Text(
                                '• +${badge.extraMessageLimit} رسالة في الدقيقة'),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 20),
              const Text(
                'شارات لسه مقفولة — حقق شرطها عشان تاخدها',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (locked.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('مبروك! خدت كل الشارات المتاحة 🎉'),
                  ),
                )
              else
                ...locked.map((badge) {
                  final eligible = badgeEligible(
                    badge: badge,
                    messageCount: counts[me.id] ?? 0,
                    joinedAt: me.joinedAt,
                  );
                  return Card(
                    child: ListTile(
                      leading: Text(
                        badge.icon,
                        style: TextStyle(
                          fontSize: 28,
                          color: Colors.grey.withOpacity(0.6),
                        ),
                      ),
                      title: Text('${badge.name} 🔒'),
                      subtitle: Text(
                        'الشرط: ${badge.conditionLabel}\n'
                        '${eligible ? 'حققت الشرط — هتاخدها تلقائياً!' : 'لسه ما حققتش الشرط.'}',
                      ),
                      isThreeLine: true,
                    ),
                  );
                }),
              if (awardNotes.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text(
                  'رسائل حصولي على الشارات 🎉',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                ...awardNotes.map((n) => Card(
                      child: ListTile(
                        leading: const Icon(Icons.celebration,
                            color: Colors.amber),
                        title: Text(n.title),
                        subtitle: Text(n.body),
                      ),
                    )),
              ],
            ],
          );
        },
      ),
    );
  }

  String _perkName(String key) {
    switch (key) {
      case 'sendImages':
        return 'إرسال الصور';
      case 'createGroups':
        return 'إنشاء المجموعات';
      case 'voiceMessages':
        return 'الرسائل الصوتية';
      case 'prioritySupport':
        return 'أولوية في خدمة العملاء';
      case 'customTheme':
        return 'تخصيص الشكل والألوان والوضع الليلي';
      case 'savedMessages':
        return 'حفظ الرسائل المهمة';
      case 'statuses':
        return 'نزول الحالات';
      case 'pinMessages':
        return 'تثبيت الرسائل';
      case 'ephemeralMessages':
        return 'الرسائل المؤقتة';
      default:
        return key;
    }
  }
}
