// user_avatar.dart — أفاتار دائري بحرف أول الاسم ولون ثابت حسب الاسم.
// لون الصورة: لو المستخدم اختار لون من "تعديل البروفايل" بيظهر
// هو (avatarColorValue)، وإلا لون ثابت مشتق من الاسم.
// الإطار الفخم لطاقم الإدارة: ذهبي للمالك/الأدمن وبنفسجي للمشرف
// افتراضياً (auto)، أو شكل فخم يختاره المالك من "تعديل البروفايل"
// (ذهبي ملكي / ملكي بنفسجي / بلاتيني / زمردي / قرمزي / محيطي).
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import 'badge_chip.dart';

/// لون خلفية الصورة: اللون اللي اختاره المستخدم، أو لون ثابت من اسمه.
Color avatarBackgroundColor(ChatUser user) {
  if (user.avatarColorValue != null) {
    return Color(user.avatarColorValue!);
  }
  const colors = [
    AppTheme.primary,
    Colors.deepOrange,
    Colors.indigo,
    Colors.pink,
    Colors.brown,
    Colors.teal,
  ];
  var hash = 0;
  for (final unit in user.name.codeUnits) {
    hash = (hash + unit) % colors.length;
  }
  return colors[hash];
}

/// خيارات أشكال الإطار الفخم (المفتاح بيتخزن في ChatUser.avatarFrame).
const List<({String key, String label})> avatarFrameOptions = [
  (key: 'auto', label: 'حسب الدور 👑'),
  (key: 'gold', label: 'ذهبي ملكي 👑'),
  (key: 'royal', label: 'ملكي بنفسجي 💜'),
  (key: 'platinum', label: 'بلاتيني فضي 🤍'),
  (key: 'emerald', label: 'زمردي 💚'),
  (key: 'crimson', label: 'قرمزي ملكي ❤️'),
  (key: 'ocean', label: 'محيطي أزرق 💙'),
];

/// شكل الإطار الفخم لطاقم الإدارة: تدرّج الحلقة + لون شارة التاج/الدرع
/// + لون التوهج. 'auto' = حسب الدور (ذهبي للمالك والأدمن، بنفسجي للمشرف).
({List<Color> gradient, Color badge, Color glow}) avatarFrameLook(
  ChatUser user,
) {
  switch (user.avatarFrame) {
    case 'gold':
      return (
        gradient: const [Color(0xFFFFD54F), Color(0xFFB8860B)],
        badge: const Color(0xFFFFA000),
        glow: Colors.amber,
      );
    case 'royal':
      return (
        gradient: const [Color(0xFFCE93D8), Color(0xFF4A148C)],
        badge: const Color(0xFF6A1B9A),
        glow: Colors.purple,
      );
    case 'platinum':
      return (
        gradient: const [Color(0xFFECEFF1), Color(0xFF78909C)],
        badge: const Color(0xFF607D8B),
        glow: Colors.blueGrey,
      );
    case 'emerald':
      return (
        gradient: const [Color(0xFFA5D6A7), Color(0xFF1B5E20)],
        badge: const Color(0xFF2E7D32),
        glow: Colors.green,
      );
    case 'crimson':
      return (
        gradient: const [Color(0xFFEF9A9A), Color(0xFF7F0000)],
        badge: const Color(0xFFC62828),
        glow: Colors.red,
      );
    case 'ocean':
      return (
        gradient: const [Color(0xFF81D4FA), Color(0xFF01579B)],
        badge: const Color(0xFF0277BD),
        glow: Colors.blue,
      );
    case 'auto':
    default:
      // المالك: تدرّج ذهبي فخم؛ الأدمن: ذهبي؛ المشرف: بنفسجي.
      if (user.role == UserRole.superAdmin) {
        return (
          gradient: const [Color(0xFFFFD54F), Color(0xFFB8860B)],
          badge: const Color(0xFFFFA000),
          glow: Colors.amber,
        );
      }
      final staffColor = user.role == UserRole.moderator
          ? const Color(0xFF6A1B9A)
          : const Color(0xFFFFA000);
      return (
        gradient: [staffColor, staffColor],
        badge: staffColor,
        glow: staffColor,
      );
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 24,
    this.showOnline = false,
    this.messageCount = 0, // عدد رسايل المستخدم — بيحدد إطار مستواه
  });

  final ChatUser user;
  final double radius;
  final bool showOnline;
  final int messageCount;

  bool get _isStaff => user.role != UserRole.user;

  /// المالك (الأدمن الرئيسي) — إطاره أرقى من باقي الطاقم.
  bool get _isOwner => user.role == UserRole.superAdmin;

  /// إظهار الإطار الفخم: الطاقم دايماً، والمالك بس لو مظهره مش مخفي.
  bool get _showFrame => _isStaff && !(_isOwner && user.hideLuxuryLook);

  /// مستوى المستخدم العادي (ذهبي/فضي/برونزي/جديد) — بيحدد إطاره.
  String get _tier => userLevel(messageCount).tier;

  @override
  Widget build(BuildContext context) {
    final look = avatarFrameLook(user);
    // الإطار: طاقم الإدارة بتدرّج فخم من اختياره، والمستخدم العادي
    // بتدرّج مستواه (ذهبي/فضي/برونزي) — و"جديد" من غير إطار.
    final List<Color>? frameGradient =
        _showFrame ? look.gradient : levelTierColors(_tier);
    final bool hasFrame = frameGradient != null;
    // سماكة الحلقة: المالك أسمك (3.5)، الطاقم 2.5، المستوى 2.
    final double ring = _showFrame ? (_isOwner ? 3.5 : 2.5) : 2.0;
    final String? medal = _showFrame ? null : levelTierMedal(_tier);
    final Color badgeColor = _showFrame
        ? look.badge
        : (frameGradient != null ? frameGradient.last : Colors.grey);

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: avatarBackgroundColor(user),
      child: Text(
        user.initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // إطار احترافي: حلقة متدرّجة + فاصل أبيض رفيع بينها وبين الصورة
        // (شكل الستوريز) + توهج خفيف للطاقم.
        Container(
          padding: EdgeInsets.all(hasFrame ? ring : 0),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: hasFrame
                ? LinearGradient(
                    colors: frameGradient,
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  )
                : null,
            boxShadow: _showFrame
                ? [
                    BoxShadow(
                      color: look.glow.withOpacity(0.45),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ]
                : hasFrame
                    ? [
                        BoxShadow(
                          color: frameGradient.last.withOpacity(0.25),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
          ),
          child: hasFrame
              ? Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: avatar,
                )
              : avatar,
        ),
        // شارة صغيرة على الصورة: تاج/درع للطاقم، وميدالية مستوى للعاديين.
        if (_showFrame || medal != null)
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              width: radius * 0.62,
              height: radius * 0.62,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: _showFrame
                  ? Icon(
                      // تاج ذهبي للمالك، درع بنفسجي للمشرف، ترس للأدمن.
                      _isOwner
                          ? Icons.workspace_premium
                          : user.role == UserRole.moderator
                              ? Icons.shield
                              : Icons.admin_panel_settings,
                      size: radius * 0.42,
                      color: Colors.white,
                    )
                  : Center(
                      child: Text(
                        medal!,
                        style: TextStyle(fontSize: radius * 0.42),
                      ),
                    ),
            ),
          ),
        if (showOnline && user.isOnline)
          Positioned(
            bottom: 0,
            left: 0,
            child: Container(
              width: radius * 0.55,
              height: radius * 0.55,
              decoration: BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
