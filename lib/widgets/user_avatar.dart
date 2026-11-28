// user_avatar.dart — أفاتار دائري بحرف أول الاسم ولون ثابت حسب الاسم.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/models.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 24,
    this.showOnline = false,
  });

  final ChatUser user;
  final double radius;
  final bool showOnline;

  /// لون ثابت مشتق من الاسم (عشان كل مستخدم يفضل بنفس اللون).
  Color get _color {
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

  /// لون طاقم الإدارة: ذهبي فخم للأدمن (رئيسي/معيّن)، وبنفسجي للمشرف.
  Color get _staffColor => user.role == UserRole.moderator
      ? const Color(0xFF6A1B9A)
      : const Color(0xFFFFA000);

  bool get _isStaff => user.role != UserRole.user;

  /// المالك (الأدمن الرئيسي) — إطاره أرقى من باقي الطاقم.
  bool get _isOwner => user.role == UserRole.superAdmin;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // إطار فخم حوالين صورة طاقم الإدارة (ذهبي للأدمن، بنفسجي للمشرف).
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            // إطار المالك: تدرّج ذهبي فخم؛ باقي الطاقم: لون واحد.
            gradient: _isOwner
                ? const LinearGradient(
                    colors: [Color(0xFFFFD54F), Color(0xFFB8860B)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  )
                : null,
            border: _isStaff && !_isOwner
                ? Border.all(color: _staffColor, width: 2.5)
                : null,
          ),
          child: CircleAvatar(
            radius: radius,
            backgroundColor: _color,
            child: Text(
              user.initial,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.9,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        // شارة صغيرة (تاج/درع) على صورة طاقم الإدارة.
        if (_isStaff)
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              width: radius * 0.62,
              height: radius * 0.62,
              decoration: BoxDecoration(
                color: _staffColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Icon(
                // تاج ذهبي للمالك، درع بنفسجي للمشرف، ترس للأدمن.
                _isOwner
                    ? Icons.workspace_premium
                    : user.role == UserRole.moderator
                        ? Icons.shield
                        : Icons.admin_panel_settings,
                size: radius * 0.42,
                color: Colors.white,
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
