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
                    .map((e) => Text('• ${_perkName(e.key)}')),
                if (badge.extraMessageLimit > 0)
                  Text('• +${badge.extraMessageLimit} رسالة في الدقيقة'),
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
                color: badgeTextColor(color),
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

/// لون نص الشارة على خلفية فاتحة: الألوان الفاتحة (ذهبي فاتح
/// 0xFFFFD600، فضي 0xFF90A4AE) كنص على أبيض مش بتتقرأ إطلاقاً —
/// نغمّقها لحد ما تبقى واضحة ومظبوطة.
Color badgeTextColor(Color color) {
  if (color.computeLuminance() > 0.55) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness - 0.28).clamp(0.0, 1.0)).toColor();
  }
  return color;
}

/// لون الدور للعرض الفخم: ذهبي للأدمن، بنفسجي للمشرف.
Color roleAccent(UserRole role) => role == UserRole.moderator
    ? const Color(0xFF6A1B9A)
    : const Color(0xFFB8860B);

/// وسم مميز جنب اسم عضو الطاقم — بيخلي اسمه مختلف وشكله فخم
/// عن باقي المستخدمين (تاج ذهبي للأدمن، درع بنفسجي للمشرف).
class RoleTag extends StatelessWidget {
  const RoleTag({super.key, required this.role, this.small = false});

  final UserRole role;
  final bool small;

  @override
  Widget build(BuildContext context) {
    if (role == UserRole.user) return const SizedBox.shrink();
    final color = roleAccent(role);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 5 : 7,
        vertical: small ? 1 : 2,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            role == UserRole.moderator
                ? Icons.shield
                : Icons.admin_panel_settings,
            size: small ? 11 : 13,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            staffTagLabel(role),
            style: TextStyle(
              fontSize: small ? 10 : 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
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
      children: badges.map((b) => BadgeChip(badge: b, small: small)).toList(),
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

/// ألوان إطار صورة البروفايل حسب مستوى المستخدم (من userLevel):
/// ذهبي/فضي/برونزي بتدرّج فخم، و"جديد" من غير إطار (null).
List<Color>? levelTierColors(String tier) {
  switch (tier) {
    case 'ذهبي':
      return const [Color(0xFFFFD54F), Color(0xFFFFA000)];
    case 'فضي':
      return const [Color(0xFFECEFF1), Color(0xFF90A4AE)];
    case 'برونزي':
      return const [Color(0xFFD7A679), Color(0xFF8D5524)];
    case 'جديد':
    default:
      return null;
  }
}

/// ميدالية المستوى (بتتحط شارة صغيرة على صورة البروفايل).
String? levelTierMedal(String tier) {
  switch (tier) {
    case 'ذهبي':
      return '🥇';
    case 'فضي':
      return '🥈';
    case 'برونزي':
      return '🥉';
    case 'جديد':
    default:
      return null;
  }
}
