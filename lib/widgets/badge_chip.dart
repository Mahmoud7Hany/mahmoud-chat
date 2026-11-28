// badge_chip.dart — شارة صغيرة جنب الاسم (أيقونة + اسم + لون مميز).
// الضغط عليها يشرح الشارة وشروطها ومزاياها.
import 'package:flutter/material.dart';

import '../logic/chat_logic.dart';
import '../models/models.dart';

class BadgeChip extends StatelessWidget {
  const BadgeChip({
    super.key,
    required this.badge,
    this.small = false,
  });

  final BadgeDef badge;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final color = Color(badge.colorValue);
    return GestureDetector(
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('${badge.icon} شارة "${badge.name}"'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الشرط: ${badge.conditionLabel}'),
                const SizedBox(height: 8),
                const Text('المزايا اللي بتديها:'),
                ...badge.perks.entries
                    .where((e) => e.value)
                    .map((e) => Text(
                        '• ${_perkName(e.key)}')),
                if (badge.extraMessageLimit > 0)
                  Text(
                      '• +${badge.extraMessageLimit} رسالة في الدقيقة'),
                if (badge.perks.values.every((v) => !v) &&
                    badge.extraMessageLimit == 0)
                  const Text('• شارة شرفية (من غير مزايا إضافية)'),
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
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: small ? 5 : 7,
          vertical: small ? 1 : 2,
        ),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(badge.icon, style: TextStyle(fontSize: small ? 11 : 13)),
            const SizedBox(width: 3),
            Text(
              badge.name,
              style: TextStyle(
                fontSize: small ? 10 : 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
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

/// صف شارات مستخدم (بيظهر في قائمة المحادثات والبروفايل).
class BadgeRow extends StatelessWidget {
  const BadgeRow({super.key, required this.badges, this.small = false});

  final List<BadgeDef> badges;
  final bool small;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children:
          badges.map((b) => BadgeChip(badge: b, small: small)).toList(),
    );
  }
}

/// شرح شارة المستوى (برونزي/فضي/ذهبي) — للضغط عليها في البروفايل.
void showLevelExplanation(BuildContext context, String tier) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('المستوى $tier'),
      content: Text(badgeExplanation(tier == 'ذهبي'
          ? 'gold'
          : tier == 'فضي'
              ? 'silver'
              : tier == 'برونزي'
                  ? 'bronze'
                  : 'new')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
}
