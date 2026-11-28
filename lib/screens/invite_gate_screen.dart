// invite_gate_screen.dart — بوابة الدخول بكود دعوة:
// محدش يدخل التطبيق لأول مرة إلا بكود فعّال من الأدمن.
// الكود التجريبي: CHAT-2026 (الأدمن يقدر يولّد غيره ويلغيه).
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';

/// بوابة الدخول بكود دعوة: محدش يدخل التطبيق لأول مرة إلا بكود
/// فعّال من الأدمن (بتتفتح بس لما الأدمن يخلّي كود الدعوة إجباري).
/// الكود التجريبي: CHAT-2026 — الأدمن يقدر يولّد غيره ويلغيه.
/// الدخول بكود صالح بينشئ الحساب ويدخّل المستخدم على طول.
class InviteGateScreen extends StatefulWidget {
  const InviteGateScreen({super.key, required this.store});

  /// مخزن الشات: منه التحقق من الكود وإنشاء الحساب.
  final ChatStore store;

  @override
  State<InviteGateScreen> createState() => _InviteGateScreenState();
}

class _InviteGateScreenState extends State<InviteGateScreen> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  /// بيبعت الكود والاسم للتحقق: كود صالح → دخول، غير كده رسالة
  /// خطأ (غلط/ملغي/خلصت استخداماته). `_busy` بيقفل الزر أثناء الانتظار.
  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.store.joinViaInvite(_code.text, _name.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(() => _error =
          'الكود غلط أو ملغي أو خلصت استخداماته — اتأكد من الكود واكتب اسمك');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.mail, size: 72, color: AppTheme.primary),
              const SizedBox(height: 12),
              const Text(
                'الدخول بدعوة فقط',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'التطبيق ده بالدعوات بس — اكتب كود الدعوة اللي خدته من الأدمن واسمك عشان تدخل.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 8),
              const Text(
                'للتجربة: الكود CHAT-2026',
                style: TextStyle(
                    color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'اسمك',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                // الكود حروف كابيتال — الكيبورد يطلع كابيتال على طول.
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'كود الدعوة',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _join(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _busy ? null : _join,
                  child: _busy
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('دخول التطبيق'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
