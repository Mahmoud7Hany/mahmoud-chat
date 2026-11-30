// theme_store_screen.dart — متجر ثيمات: المستخدم يختار شكل التطبيق
// (لون التطبيق + شكل الفقاعات + الوضع الليلي/الفاتح) والتغيير يتحفظ
// ويتطبق فوراً على كل الشاشات.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';

/// شاشة متجر الثيمات: لون التطبيق + شكل الفقاعات + الوضع الليلي.
/// التغيير بيتحفظ وبيتطبق فوراً على كل الشاشات. لو الأدمن قافل
/// المتجر عند المستخدم، بيظهر بانر القفل وزر طلب التفعيل بدل
/// ما الضغط على الألوان ميعملش حاجة.
class ThemeStoreScreen extends StatelessWidget {
  const ThemeStoreScreen({super.key, required this.store});

  /// مخزن الشات: منه حالة القفل ولون المستخدم الحالي والتفضيلات.
  final ChatStore store;

  /// ألوان التطبيق المتاحة (القيمة → الاسم العربي المعروض).
  static const _colors = <int, String>{
    0xFF00796B: 'تركوازي (الافتراضي)',
    0xFF1565C0: 'أزرق',
    0xFF6A1B9A: 'موف',
    0xFFE65100: 'برتقالي',
    0xFFC62828: 'أحمر',
    0xFF2E7D32: 'أخضر',
    0xFF37474F: 'رمادي غامق',
    0xFFAD1457: 'وردي',
  };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        // المتجر مقفول؟ المستخدم يشوف ده بوضوح ويقدر يطلب التفعيل
        // بدل ما يضغط على الألوان ومفيش حاجة تحصل.
        final locked =
            !store.hasFeature(store.me, AppConstants.featureCustomTheme);
        return Scaffold(
          appBar: AppBar(title: const Text('🎨 متجر الثيمات')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (locked)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.amberChipFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amber),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🔒 متجر الثيمات مقفول',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                          'الأدمن قافل المتجر دلوقتي — اطلب التفعيل وهيرد عليك في الإشعارات.'),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: () async {
                          final result = await store
                              .requestFeature(AppConstants.featureCustomTheme);
                          if (!context.mounted) return;
                          // نتيجة طلب التفعيل: 'ok' اتبعت، 'already' طلب
                          // سابق مستني الرد، 'enabled' المتجر مفتوح أصلاً.
                          final msg = switch (result) {
                            'ok' =>
                              '✅ الطلب اتبعت للأدمن — هيرد عليك في الإشعارات',
                            'already' =>
                              '⏳ طلبت المتجر قبل كده — مستني رد الأدمن على طلبك',
                            'enabled' => 'المتجر مفتوح عندك أصلاً ✅',
                            _ => 'حصلت مشكلة، جرّب تاني',
                          };
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(msg)));
                        },
                        icon: const Icon(Icons.lock_open),
                        label: const Text('اطلب التفعيل 🙏'),
                      ),
                    ],
                  ),
                ),
              const Text(
                'لون التطبيق',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _colors.entries.map((entry) {
                  // الدائرة المختارة حالياً عليها علامة صح وإطار أسود.
                  final selected = store.userThemeColorValue == entry.key;
                  return GestureDetector(
                    onTap: () async {
                      if (locked) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  '🔒 المتجر مقفول — اطلب التفعيل من الأدمن')),
                        );
                        return;
                      }
                      await store.setUserThemeColor(entry.key);
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Color(entry.key),
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: Colors.black, width: 3)
                                : null,
                          ),
                          child: selected
                              ? const Icon(Icons.check, color: Colors.white)
                              : null,
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: 64,
                          child: Text(
                            entry.value,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              const Text(
                'شكل فقاعات الرسايل',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('فقاعات مستديرة'),
                subtitle: const Text('لو قفلتها تبقى مربعة (حادّة)'),
                value: store.bubbleRounded,
                onChanged: (v) async {
                  await store.setBubbleRounded(v);
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('الوضع الليلي 🌙'),
                subtitle: Text(store.darkMode
                    ? 'مفعّل ✅ — ألوان غامقة مريحة للعين بالليل'
                    : 'مطفي — ألوان فاتحة'),
                value: store.darkMode,
                onChanged: (v) async {
                  await store.setDarkMode(v);
                },
              ),
              const SizedBox(height: 24),
              const Text(
                '💡 ملاحظة: الأدمن بيتحكم في المتجر من لوحة التحكم '
                '(تبويب المزايا) — يقدر يفتحه للكل أو لشخص معين، '
                'ولو مقفول تقدر تطلب التفعيل من هنا.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        );
      },
    );
  }
}
