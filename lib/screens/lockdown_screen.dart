// lockdown_screen.dart — شاشة الإغلاق الكامل.
// بتظهر للمستخدم العادي لما المالك يقفل الموقع: مفيش دخول من غير
// كود دخول صالح. الكود بيتحقق في السيرفر (القواعد) مش الواجهة بس.
// الشاشة بتعرض: حقل الكود + المحاولات الفاضلة + رسائل الخطأ +
// (بعد دخول ناجح بكود بوقت) تاريخ الانتهاء والعدّاد التنازلي الحي.
import 'dart:async';

import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../models/models.dart';

/// شاشة الإغلاق الكامل (بتحل محل الرئيسية للمطرود).
class LockdownScreen extends StatefulWidget {
  const LockdownScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<LockdownScreen> createState() => _LockdownScreenState();
}

class _LockdownScreenState extends State<LockdownScreen> {
  final _codeCtrl = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _entered = false; // دخل بكود ناجح (بيعرض العدّاد)
  int _remainingAttempts = LockdownAttempts.maxAttempts;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshAttempts();
    // عدّاد تنازلي حي للمنحة (بعد الدخول بكود بوقت).
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshAttempts() async {
    final a = await widget.store.fetchMyLockdownAttempts();
    if (!mounted) return;
    setState(() {
      _remainingAttempts = a?.remainingAttempts ?? LockdownAttempts.maxAttempts;
      if (a != null && a.isLocked) {
        _error = 'محاولات غلط كتير — استنى لحد ${_fmtTime(a.lockedUntil!)}';
      }
    });
  }

  String _fmtTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String _fmtDateTime(DateTime d) =>
      '${d.day}/${d.month}/${d.year} ${_fmtTime(d)}';

  /// تنسيق المدة المتبقية (ساعات:دقائق:ثواني) — اتجاه ltr عشان
  /// الأرقام متتعكسش في الـ RTL.
  String _fmtRemaining(Duration d) {
    if (d.isNegative) return '0:00:00';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _messageFor(LockdownRedeemResult r) {
    switch (r) {
      case LockdownRedeemResult.ok:
        return 'تم الدخول ✅';
      case LockdownRedeemResult.empty:
        return 'اكتب الكود الأول';
      case LockdownRedeemResult.wrongCode:
        return 'الكود غلط — اتأكد منه وحاول تاني';
      case LockdownRedeemResult.expired:
        return 'الكود ده انتهى تاريخه — اطلب كود جديد من المالك';
      case LockdownRedeemResult.revoked:
        return 'الكود ده اتلغى — اطلب كود جديد من المالك';
      case LockdownRedeemResult.alreadyUsed:
        return 'الكود ده مستخدم من شخص تاني — كل كود لشخص واحد بس';
      case LockdownRedeemResult.attemptsLocked:
        return 'محاولات غلط كتير — استنى 15 دقيقة وحاول تاني';
      case LockdownRedeemResult.failed:
        return 'حصلت مشكلة في الاتصال — جرّب تاني';
    }
  }

  Future<void> _redeem() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await widget.store.redeemLockdownCode(_codeCtrl.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == LockdownRedeemResult.ok) {
      setState(() => _entered = true);
      return;
    }
    setState(() => _error = _messageFor(r));
    await _refreshAttempts();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final theme = Theme.of(context);
    final grantExpires = store.lockdownGrantExpiresAt;
    final oldGrant = store.myLockdownAccess;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock, size: 72, color: Colors.amber),
                  const SizedBox(height: 16),
                  const Text(
                    'الموقع مغلق مؤقتاً 🔒',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'المالك قفل الموقع مؤقتاً. الدخول بكود دخول بس — لو معاك كود اكتبه تحت، ولو مش معاك اطلبه من المالك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: theme.textTheme.bodyMedium?.color
                          ?.withOpacity(0.75),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (oldGrant != null && oldGrant.isExpired) ...[
                    Text(
                      'انتهى كودك في ${_fmtDateTime(oldGrant.expiresAt!)} — ادخل كود جديد.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.orange, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_entered) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green, width: 1.5),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'تم الدخول بالكود ✅',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (grantExpires == null)
                            const Text(
                              'كود دائم — شغال طول ما الإغلاق شغال والكود متلغاش.',
                              textAlign: TextAlign.center,
                            )
                          else ...[
                            Text(
                              'الكود ينتهي في ${_fmtDateTime(grantExpires)}',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                'فاضل ${_fmtRemaining(grantExpires.difference(DateTime.now()))}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          // الجذر بيعيد التوجيه للرئيسية لوحده لما
                          // isLockedOut يبقى false — الزرار ده بس
                          // بيعيد الرسم.
                          setState(() {});
                        },
                        child: const Text('دخول التطبيق 🚀'),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                      ),
                      decoration: InputDecoration(
                        labelText: 'كود الدخول',
                        hintText: 'مثال: AB12CD34EF56',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) => _redeem(),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _redeem,
                        child: _busy
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('دخول بالكود 🔑'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'محاولات فاضلة: $_remainingAttempts من ${LockdownAttempts.maxAttempts}',
                      style: TextStyle(
                        fontSize: 13,
                        color: _remainingAttempts <= 1
                            ? Colors.red
                            : theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () => store.logout(),
                    child: const Text('تسجيل خروج 🚪'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
