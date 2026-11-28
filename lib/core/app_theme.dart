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
    );
  }
}
