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

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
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
