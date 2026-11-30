// locked_features_screen.dart — قائمة "المزايا" عند المستخدم:
// كل مزايا التطبيق متقسمة مجموعات منظمة (رسايل / مجموعات / تخصيص)،
// وكل ميزة باين حالتها: مفعّلة ✅، مقفولة 🔒 (مع زر "اطلب التفعيل")،
// أو طلبتها ⏳ ومستنية رد الأدمن. شريط تقدّم فوق بيقول عندك كام
// ميزة من الكل — زي شاشات المزايا في التطبيقات المشهورة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';

/// شاشة «المزايا 🔓»: كل مزايا التطبيق متقسمة مجموعات منظمة،
/// وكل ميزة باين حالتها: مفعّلة ✅، أو مقفولة 🔒 مع زر
/// «اطلب التفعيل»، أو طلبتها ⏳ ومستنية رد الأدمن (مع قراره
/// وسببه لما يرد) — وشريط تقدّم فوق بيقول فعّلت كام من الكل.
class LockedFeaturesScreen extends StatefulWidget {
  const LockedFeaturesScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<LockedFeaturesScreen> createState() => _LockedFeaturesScreenState();
}

class _LockedFeaturesScreenState extends State<LockedFeaturesScreen> {
  ChatStore get store => widget.store;

  /// طلب تفعيل ميزة مقفولة: بيبعت الطلب للأدمن وبيعرّفني
  /// بالنتيجة — اتبعت، أو طلبته قبل كده، أو مفعّلة أصلاً.
  Future<void> _request(String feature) async {
    final result = await store.requestFeature(feature);
    if (!mounted) return;
    final msg = switch (result) {
      'ok' => '✅ الطلب اتبعت للأدمن — هيرد عليك في الإشعارات',
      'already' => '⏳ طلبت الميزة دي قبل كده — مستني رد الأدمن على طلبك',
      'enabled' => 'الميزة مفعّلة عندك أصلاً ✅',
      _ => 'حصلت مشكلة، جرّب تاني',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final me = store.me;
    final total = AppConstants.allFeatures.length;
    final enabledCount =
        AppConstants.allFeatures.where((f) => store.hasFeature(me, f)).length;
    final lockedCount = total - enabledCount;
    return Scaffold(
      appBar: AppBar(title: const Text('المزايا 🔓')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // بطاقة ملخص: تقدّمك في المزايا.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primary,
                      AppTheme.primary.withOpacity(0.75),
                    ],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مزاياك ✨',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'عندك $enabledCount من $total مزايا مفعّلة'
                      '${lockedCount > 0 ? ' — و$lockedCount مقفولة تقدر تطلبها' : ' — كل المزايا مفتوحة ليك 🎉'}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 1 : enabledCount / total,
                        minHeight: 8,
                        backgroundColor: Colors.white30,
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'المقفولة اطلبها من الأدمن — هيرد عليك في الإشعارات.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ...AppConstants.featureGroupsList.map((group) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 8),
                      child: Text(
                        group.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                    ...group.features.map((feature) {
                      final enabled = store.hasFeature(me, feature);
                      final pending = store.pendingFeatureRequestFor(feature);
                      // أحدث طلب للميزة دي (أي حالة) — عشان المستخدم
                      // يشوف رد الأدمن عليه والسبب حتى بعد القرار.
                      final latest =
                          store.latestFeatureRequestFor(feature);
                      final icon = AppConstants.featureIcons[feature] ?? '✨';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: enabled
                                  ? AppTheme.greenSoftFor(
                                      Theme.of(context).brightness)
                                  : pending != null
                                      ? AppTheme.amberSoftFor(
                                          Theme.of(context).brightness)
                                      : AppTheme.deletedBubbleFor(
                                          Theme.of(context).brightness),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(icon,
                                  style: const TextStyle(fontSize: 22)),
                            ),
                          ),
                          title: Text(
                            AppConstants.featureNames[feature] ?? feature,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(AppConstants.featureDescriptions[feature] ??
                                  ''),
                              // سطر حالة الطلب: معلّق / اتقبل / اترفض
                              // أو اتجاهل + سبب الأدمن (لو كتبه).
                              if (latest != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  latest.status == 'pending'
                                      ? 'طلبتها ⏳ مستني رد الأدمن'
                                      : latest.status == 'approved'
                                          ? 'الأدمن وافق عليها ✅'
                                          : latest.status == 'ignored'
                                              ? 'الأدمن تجاهل طلبك ⏭️${latest.adminReply != null ? ' — السبب: ${latest.adminReply}' : ''}'
                                              : 'الأدمن رفض طلبك ❌${latest.adminReply != null ? ' — السبب: ${latest.adminReply}' : ''}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: latest.status == 'approved'
                                        ? Colors.green
                                        : latest.status == 'pending'
                                            ? Colors.brown
                                            : Colors.red,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          trailing: enabled
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.green,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'مفعّلة ✅',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              : pending != null
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: AppTheme.amberChipFor(
                                            Theme.of(context).brightness),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.amber),
                                      ),
                                      child: Text(
                                        'طلبتها ⏳',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.amber.shade100
                                              : Colors.brown,
                                        ),
                                      ),
                                    )
                                  : ElevatedButton(
                                      onPressed: () => _request(feature),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.primary,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12),
                                      ),
                                      child: const Text('اطلب التفعيل'),
                                    ),
                        ),
                      );
                    }),
                  ],
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
