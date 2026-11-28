// theme_store_screen.dart — متجر ثيمات: المستخدم يختار شكل التطبيق
// (لون التطبيق + شكل الفقاعات + الوضع الليلي/الفاتح) والتغيير يتحفظ
// ويتطبق فوراً على كل الشاشات.
import 'package:flutter/material.dart';

import '../data/chat_store.dart';

class ThemeStoreScreen extends StatelessWidget {
  const ThemeStoreScreen({super.key, required this.store});

  final ChatStore store;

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
        return Scaffold(
          appBar: AppBar(title: const Text('🎨 متجر الثيمات')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'لون التطبيق',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _colors.entries.map((entry) {
                  final selected =
                      store.userThemeColorValue == entry.key;
                  return GestureDetector(
                    onTap: () async {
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
                                ? Border.all(
                                    color: Colors.black, width: 3)
                                : null,
                          ),
                          child: selected
                              ? const Icon(Icons.check,
                                  color: Colors.white)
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
                subtitle: const Text('ألوان غامقة مريحة للعين بالليل'),
                value: store.darkMode,
                onChanged: (v) async {
                  await store.setDarkMode(v);
                },
              ),
              const SizedBox(height: 24),
              const Text(
                '💡 ملاحظة: الثيمات دي مفعّلة لكل المستخدمين افتراضياً، '
                'والأدمن يقدر يقفلها لو حب.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        );
      },
    );
  }
}
