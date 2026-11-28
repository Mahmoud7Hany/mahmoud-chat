// points_screen.dart — شاشة "نقاطي ⭐":
// رصيدي الحالي + مستواي (جديد/نشط/مميز/خبير/أسطورة) مع شريط تقدّم
// للمستوى الجاي، ازاي تجمع نقاط، المكافآت المتاحة للاستبدال، وسجل نقاطي.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';

/// شاشة «نقاطي ⭐»: رصيد النقاط والمستوى الحالي مع شريط التقدّم
/// للمستوى الجاي، مصادر تجميع النقاط، المكافآت المتاحة للاستبدال،
/// وسجل النقاط (زيادة/خصم) — كلها بتتحدّث لحظياً من المتجر.
class PointsScreen extends StatelessWidget {
  const PointsScreen({super.key, required this.store});

  final ChatStore store;

  /// هل المكافأة دي عندي أصلاً؟ الشارة بتتفحص من شاراتي، والميزة
  /// من المزايا المفعّلة عندي — عشان الزرار يبقى «عندك ✅» بدل استبدال.
  bool _owns(Reward r) {
    if (r.rewardType == 'badge') return store.me.badgeIds.contains(r.rewardValue);
    return store.hasFeature(store.me, r.rewardValue);
  }

  /// سطر توضيحي تحت اسم المكافأة: اسم الشارة أو الميزة اللي هتتفتح
  /// بالاستبدال — عشان المستخدم يعرف هياخد إيه بالظبط قبل ما يبدّل.
  String _rewardValueLabel(Reward r) {
    if (r.rewardType == 'badge') {
      final badge =
          store.badgeDefs.where((b) => b.id == r.rewardValue).firstOrNull;
      return badge == null ? 'شارة' : 'شارة: ${badge.name}';
    }
    return 'ميزة: ${AppConstants.featureNames[r.rewardValue] ?? r.rewardValue}';
  }

  /// استبدال مكافأة بنقاطي: بيبعت الطلب للمتجر وبيعرّفني بالنتيجة
  /// (تم / نقاط مش كفاية / عندي أصلاً / المكافأة متوقفة) في تنبيه.
  Future<void> _redeem(BuildContext context, Reward r) async {
    final result = await store.redeemReward(r.id);
    final msg = switch (result) {
      'ok' => 'مبروك 🎉 استبدلت "${r.title}"!',
      'notEnough' => 'نقاطك مش كفاية — محتاج ${r.cost} نقطة ⚠️',
      'alreadyOwned' => 'دي عندك أصلاً ✅',
      'inactive' => 'المكافأة دي متوقفة حالياً ⏸️',
      _ => 'حصلت مشكلة — حاول تاني',
    };
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('نقاطي ⭐')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final me = store.me;
          final level = pointsLevel(me.points);
          final activeRewards =
              store.rewards.where((r) => r.isActive).toList();
          final log = store.myPointsLog;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // بطاقة الرصيد والمستوى.
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Text(
                      '${me.points} نقطة',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'مستواك: ${level.label} ${level.icon}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: level.progress,
                        minHeight: 10,
                        backgroundColor: Colors.black26,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      level.progress >= 1.0
                          ? 'وصلت لأعلى مستوى 👑'
                          : 'فاضل ${level.nextAt - me.points} نقطة لمستوى أعلى ⬆️',
                      style: const TextStyle(color: Colors.black87),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // قسم «ازاي تجمع نقاط؟» — مصادر النقاط وقيمها
              // من إعدادات المتجر (رسالة / دخول يومي / مجموعة / شارة).
              const Text(
                'ازاي تجمع نقاط؟ 💡',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('💬 كل رسالة تبعتها: +${store.pointsPerMessage} نقطة (لحد ${store.pointsMessageDailyCap} في اليوم)'),
                      const SizedBox(height: 4),
                      Text('🎁 الدخول اليومي: +${store.pointsDailyLogin} نقاط (مرة في اليوم)'),
                      const SizedBox(height: 4),
                      Text('👥 إنشاء مجموعة جديدة: +${store.pointsPerGroup} نقاط'),
                      const SizedBox(height: 4),
                      Text('🏅 الحصول على شارة: +${store.pointsPerBadge} نقطة'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // قسم المكافآت: المتفعّلة بس اللي بتظهر هنا —
              // والمكافأة اللي الأدمن وقفها مش بتبان أصلاً.
              const Text(
                'المكافآت 🎁',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (activeRewards.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('لسه مفيش مكافآت — الأدمن هيضيف قريب 🎁'),
                  ),
                )
              else
                ...activeRewards.map((r) {
                  final owned = _owns(r);
                  final afford = me.points >= r.cost;
                  return Card(
                    child: ListTile(
                      leading: Text(r.icon,
                          style: const TextStyle(fontSize: 28)),
                      title: Text(r.title),
                      subtitle: Text(
                        '${_rewardValueLabel(r)}${r.description.isEmpty ? '' : '\n${r.description}'}',
                      ),
                      isThreeLine: r.description.isNotEmpty,
                      trailing: owned
                          ? const Chip(label: Text('عندك ✅'))
                          : ElevatedButton(
                              onPressed: afford
                                  ? () => _redeem(context, r)
                                  : null,
                              child: Text(
                                afford
                                    ? 'استبدال بـ ${r.cost} ⭐'
                                    : 'محتاج ${r.cost} ⭐',
                              ),
                            ),
                    ),
                  );
                }),
              const SizedBox(height: 16),
              // سجل نقاطي: كل حركة زيادة (+) أو خصم (−) بالسبب.
              const Text(
                'سجل نقاطي 🧾',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (log.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('لسه مفيش نقاط — ابعت أول رسالة وابدأ تجمع 💬'),
                  ),
                )
              else
                ...log.map((e) {
                  final gain = e.amount >= 0;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        gain ? Icons.add_circle : Icons.remove_circle,
                        color: gain ? Colors.green : Colors.red,
                      ),
                      title: Text(e.reason),
                      trailing: Text(
                        '${gain ? '+' : ''}${e.amount}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: gain ? Colors.green : Colors.red,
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
