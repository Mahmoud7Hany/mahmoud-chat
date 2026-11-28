// app_logo.dart — ويدجت لوجو التطبيق: بيعرض صورة اللوجو
// اللي رفعها الأدمن (data URL مخزّنة في الإعدادات)، أو علامة
// افتراضية (💬 على خلفية تركوازي) لو مفيش لوجو مرفوع.
// بيظهر في شاشة الترحيب وجنب اسم التطبيق في الرئيسية
// وفي معاينة بطاقة التخصيص في لوحة الأدمن.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// لوجو التطبيق — صورة دائرية الحواف، أو العلامة الافتراضية.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    required this.logoDataUrl,
    this.size = 48,
    this.radius = 12,
  });

  /// data URL للوجو من `store.appLogoBase64` (أو null لو مفيش).
  final String? logoDataUrl;

  /// طول/عرض اللوجو بالبكسل.
  final double size;

  /// استدارة الحواف.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bytes = _decode(logoDataUrl);
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              _fallback(size, radius),
        ),
      );
    }
    return _fallback(size, radius);
  }

  /// العلامة الافتراضية: خلفية تركوازي + 💬.
  Widget _fallback(double size, double radius) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF00796B),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Text(
        '💬',
        style: TextStyle(fontSize: size * 0.55),
      ),
    );
  }

  /// بيفكّ الـ base64 من الـ data URL — أو null لو مش صورة سليمة.
  static Uint8List? _decode(String? dataUrl) {
    if (dataUrl == null || !dataUrl.startsWith('data:image/')) return null;
    try {
      return base64Decode(dataUrl.split(',').last);
    } catch (_) {
      return null;
    }
  }
}
