// dark_mode_test.dart — اختبارات الوضع الليلي (v1.5.1):
// صيغة الوقت الموحّدة، الـ LTR للوقت، اكتمال الثيم الليلي،
// ونظائر الألوان الغامقة، ومنع الأفاتار الفاتح/الأبيض.
import 'package:chat_app/core/app_theme.dart';
import 'package:chat_app/models/models.dart';
import 'package:chat_app/widgets/badge_chip.dart';
import 'package:chat_app/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('صيغة الوقت الموحّدة', () {
    test('timeLabel بيصفّر الساعة (03:05 م)', () {
      expect(AppTheme.timeLabel(DateTime(2026, 11, 30, 15, 5)), '03:05 م');
      expect(AppTheme.timeLabel(DateTime(2026, 11, 30, 0, 7)), '12:07 ص');
      expect(AppTheme.timeLabel(DateTime(2026, 11, 30, 12, 0)), '12:00 م');
    });

    test('timeIsolate بيلفّ الوقت بـ LRI/PDI', () {
      final wrapped = AppTheme.timeIsolate('03:05 م');
      expect(wrapped.startsWith('\u2066'), isTrue);
      expect(wrapped.endsWith('\u2069'), isTrue);
      expect(wrapped, contains('03:05 م'));
    });
  });

  group('ويدجت الوقت LTR', () {
    testWidgets('timeText بيرندر Directionality ltr', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: _TimeProbe()),
          ),
        ),
      );
      final dir = tester.widget<Directionality>(
        find.byType(Directionality).last,
      );
      expect(dir.textDirection, TextDirection.ltr);
      expect(find.text('03:20 م'), findsOneWidget);
    });
  });

  group('الثيم الليلي مكتمل', () {
    test('dark() فيه input + dialog + switch + bottom sheet themes', () {
      final dark = AppTheme.dark();
      expect(dark.brightness, Brightness.dark);
      expect(dark.inputDecorationTheme.fillColor,
          const Color(0xFF2A2A2A));
      expect(dark.dialogTheme.backgroundColor, const Color(0xFF1E1E1E));
      expect(dark.bottomSheetTheme.backgroundColor,
          const Color(0xFF1E1E1E));
      expect(dark.switchTheme.thumbColor, isNotNull);
      expect(dark.switchTheme.trackColor, isNotNull);
      expect(dark.scaffoldBackgroundColor, const Color(0xFF121212));
    });

    test('الثيم الفاتح فيه inputDecorationTheme', () {
      final light = AppTheme.light();
      expect(light.brightness, Brightness.light);
      expect(light.inputDecorationTheme.fillColor, Colors.white);
    });
  });

  group('نظائر الألوان الغامقة', () {
    test('كل لون فاتح له نظير غامق مختلف', () {
      expect(AppTheme.softTintFor(Brightness.dark),
          isNot(AppTheme.softTintFor(Brightness.light)));
      expect(AppTheme.myBubbleFor(Brightness.dark),
          isNot(AppTheme.myBubbleFor(Brightness.light)));
      expect(AppTheme.otherBubbleFor(Brightness.dark),
          isNot(AppTheme.otherBubbleFor(Brightness.light)));
      expect(AppTheme.inputFillFor(Brightness.dark),
          isNot(AppTheme.inputFillFor(Brightness.light)));
      expect(AppTheme.amberSoftFor(Brightness.dark),
          isNot(AppTheme.amberSoftFor(Brightness.light)));
      expect(AppTheme.adminBubbleFor(Brightness.dark),
          isNot(AppTheme.adminBubbleFor(Brightness.light)));
      expect(AppTheme.modBubbleFor(Brightness.dark),
          isNot(AppTheme.modBubbleFor(Brightness.light)));
    });

    test('ألوان الدور الليلي أفتح من الفاتح (تباين على فقاعة غامقة)', () {
      for (final role in [UserRole.superAdmin, UserRole.admin, UserRole.moderator]) {
        expect(
          roleAccentDark(role).computeLuminance(),
          greaterThan(roleAccent(role).computeLuminance()),
        );
      }
    });
  });

  group('الأفاتار مبيبقاش أبيض/فاتح أبداً', () {
    test('قيمة لون مخزّنة بيضاء → fallback للون الاسم الغامق', () {
      final user = ChatUser(
        id: 'u1',
        name: 'محمود',
        avatarColorValue: 0xFFFFFFFF,
      );
      final color = avatarBackgroundColor(user);
      expect(color.computeLuminance(), lessThanOrEqualTo(0.75));
      expect(color, isNot(const Color(0xFFFFFFFF)));
    });

    test('لون الاسم المشتق غامق دايماً', () {
      for (final name in ['محمود', 'مصطفى', 'نور', 'a', 'zz']) {
        final user = ChatUser(id: 'u1', name: name);
        expect(avatarBackgroundColor(user).computeLuminance(),
            lessThanOrEqualTo(0.75));
      }
    });
  });
}

/// ويدجت مساعد للاختبار: بيعرض وقت جوه RTL عشان نتأكد من الـ LTR.
class _TimeProbe extends StatelessWidget {
  const _TimeProbe();

  @override
  Widget build(BuildContext context) {
    return AppTheme.timeText('03:20 م', fontSize: 12);
  }
}
