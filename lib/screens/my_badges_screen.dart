// my_badges_screen.dart — شاشة "شاراتي":
// شاراتي الحالية + المزايا اللي اتفتحت لي بسبب كل شارة،
// والشارات اللي لسه مقفولة وشروطها، ورسائل الاحتفال بالشارات.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../widgets/badge_chip.dart';

/// شاشة «شاراتي 🎖️»: شاراتي الحالية (والأعلى منها بإطار
/// ذهبي مميز) مع المزايا اللي اتفتحت بسبب كل شارة، والشارات
/// المقفولة وشروطها، ورسائل الاحتفال لما آخد شارة جديدة.
class MyBadgesScreen extends StatelessWidget {
  const MyBadgesScreen({super.key, required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final me = store.me;
    final myBadges = store.userBadges(me);
    final myIds = me.badgeIds.toSet();
    final topBadge = store.topBadge(me);
    final locked = store.badgeDefs.where((b) => !myIds.contains(b.id)).toList();
    final counts = store.messageCountByUser;
    // رسائل الاحتفال بالشارات (من إشعاراتي أنا بس).
    final awardNotes =
        store.notificationsForMe.where((n) => n.kind == 'badge').toList();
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
                  // الشارة الحالية (الأعلى): مربع/إطار ذهبي مميز حوالينها.
                  final isCurrent = topBadge?.id == badge.id;
                  final badgeColor = Color(badge.colorValue);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCurrent ? Colors.amber : badgeColor,
                        width: isCurrent ? 2.5 : 1.5,
                      ),
                      boxShadow: isCurrent
                          ? [
                              BoxShadow(
                                color: Colors.amber.withOpacity(0.35),
                                blurRadius: 10,
                              ),
                            ]
                          : null,
                    ),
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
                                    color: badgeTextColor(badgeColor),
                                  ),
                                ),
                              ),
                              // ختم "حصلت عليها ✅" على كل شارة خدتها.
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.green,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'حصلت عليها ✅',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (isCurrent) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.amberChipFor(
                                    Theme.of(context).brightness),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amber),
                              ),
                              child: Text(
                                '👑 دي شارتك الحالية — اللي ظاهرة جنب اسمك',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.amber.shade100
                                      : Colors.brown,
                                ),
                              ),
                            ),
                          ],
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
                                  '• ${_perkName(p)} ✅',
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
              // قسم الشارات المقفولة: باهتة وبعلامة 🔒 — واللي حقق
              // شرطها بيتقاله إنها هتتضاف تلقائياً.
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
                  return Opacity(
                    opacity: 0.6,
                    child: Card(
                      color: AppTheme.deletedBubbleFor(
                          Theme.of(context).brightness),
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
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade400,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'لسه مخدتهاش',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        isThreeLine: true,
                      ),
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
                        leading:
                            const Icon(Icons.celebration, color: Colors.amber),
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

  /// الاسم العربي المعروض لمفتاح ميزة من مزايا الشارة
  /// (المفاتيح إنجليزي في البيانات — زي sendImages).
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
