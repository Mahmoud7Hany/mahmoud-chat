// app_theme.dart — ألوان وستايل التطبيق (تركوازي غامق + أبيض).
// الخط Cairo محلي، والاتجاه RTL بيتظبط من MaterialApp.
import 'package:flutter/material.dart';

/// ألوان وثيم التطبيق: اللون الأساسي التركوازي الغامق ولون التنبيهات
/// الكهرماني وألوان فقاعات الرسايل، مع ثيم فاتح وثيم ليلي.
/// لون الأدمن/المستخدم المخصّص بيتبعت كـ primaryColor وبيغيّر
/// الثيم كله فوراً من غير ما يغيّر باقي الألوان.
class AppTheme {
  AppTheme._();

  static const Color primary = Color(0xFF00796B); // تركوازي غامق
  static const Color primaryLight = Color(0xFFE0F2F1); // تركوازي فاتح (خلفيات خفيفة)
  static const Color accent = Color(0xFFFFA000); // كهرماني للتنبيهات
  static const Color myBubble = Color(0xFFDCF8C6); // فقاعة رسايلي
  static const Color otherBubble = Colors.white; // فقاعة الطرف التاني
  static const Color background = Color(0xFFF0F2F5); // خلفية الشاشات الفاتحة
  static const Color readBlue = Color(0xFF53BDEB); // لون علامة "مقروءة"

  // نظائر غامقة للألوان الفاتحة الثابتة — الحل المركزي لمشاكل الوضع
  // الليلي: أي شاشة كانت بتستخدم لون فاتح ثابت بتاخد نظيره الغامق
  // هنا حسب الثيم الحالي، بدل ما النص الأبيض يضيع على خلفية فاتحة.
  static Color softTintFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF0F3D3A) : primaryLight;
  static Color myBubbleFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF1B4D3E) : myBubble;
  static Color otherBubbleFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF2A2A2A) : otherBubble;
  static Color inputFillFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF2A2A2A) : Colors.white;
  static Color surfaceFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF1E1E1E) : Colors.white;
  static Color amberSoftFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF4A3400) : Colors.amber.shade50;
  static Color amberChipFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF4A3400) : Colors.amber.shade100;
  static Color blueSoftFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF0D2B45) : Colors.blue.shade50;
  static Color greenSoftFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF0F3D24) : Colors.green.shade50;
  static Color redSoftFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF4A1512) : Colors.red.shade100;
  static Color goldSoftFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF3E2F00) : const Color(0xFFFFF3C4);
  static Color adminBubbleFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF0D2B45) : const Color(0xFFE3F2FD);
  static Color modBubbleFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF2D1B3D) : const Color(0xFFF3E5F5);
  static Color deletedBubbleFor(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF333333) : Colors.grey.shade200;

  /// وقت 12 ساعة عربي بتصفير الساعة (03:05 م) — شكل ثابت في كل مكان.
  static String timeLabel(DateTime t) {
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final period = t.hour < 12 ? 'ص' : 'م';
    return '${hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} $period';
  }

  /// ويدجت وقت باتجاه LTR — بيمنع قلب الأرقام في RTL (20:3 بدل 3:20).
  static Widget timeText(String label,
      {double fontSize = 11, Color? color, FontWeight? fontWeight}) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(label,
          style: TextStyle(
              fontSize: fontSize, color: color, fontWeight: fontWeight)),
    );
  }

  /// لفّ سلسلة وقت بـ bidi isolates — للاستخدام جوه نص عربي
  /// (مثال: 'الساعة 03:05' — من غيره الأرقام بتتقلب في RTL).
  static String timeIsolate(String label) => '\u2066$label\u2069';

  /// الثيم الفاتح: اللون الأساسي بيبقى لون الأدمن/المستخدم لو اتبعت،
  /// وإلا التركوازي الغامق الافتراضي — مع خط Cairo وخلفيات فاتحة.
  static ThemeData light({Color? primaryColor}) {
    final primary = primaryColor ?? AppTheme.primary;
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
      ),
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      cardTheme: CardTheme(
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: TextStyle(color: Colors.grey.shade500),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary),
        ),
      ),
    );
  }

  /// الثيم الليلي: نفس اللون الأساسي (لون الأدمن أو لون المستخدم)
  /// مع خلفيات غامقة ونصوص فاتحة.
  static ThemeData dark({Color? primaryColor}) {
    final primary = primaryColor ?? AppTheme.primary;
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF121212),
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      cardTheme: CardTheme(
        elevation: 1,
        color: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      // حقول الإدخال: خلفية غامقة + hint واضح — من غيرها النص الأبيض
      // بيضيع على خلفية فاتحة/شفافة في الليلي.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF2A2A2A),
        hintStyle: TextStyle(color: Colors.grey.shade400),
        labelStyle: TextStyle(color: Colors.grey.shade300),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade700),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade700),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary),
        ),
      ),
      dialogTheme: const DialogTheme(
        backgroundColor: Color(0xFF1E1E1E),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF1E1E1E),
      ),
      // المفاتيح: دايرة بيضاء + مسار ملوّن — من غيرها الدايرة الغامقة
      // بتضيع على الخلفية الغامقة (عطل مفتاح الوضع الليلي نفسه).
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Colors.white
                : Colors.grey.shade400),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? primary
                : Colors.grey.shade700),
      ),
      dividerTheme: DividerThemeData(color: Colors.grey.shade800),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? primary : null),
      ),
    );
  }
}
