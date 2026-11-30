// auth_screen.dart — تدفق الدخول الكامل (نسخة تجريبية محلية):
// شاشة ترحيب (اسم التطبيق + دخول + إنشاء حساب + دخول الأدمن)،
// إنشاء حساب (الاسم، اسم مستخدم فريد، كلمة سر وتأكيدها، كود دعوة)،
// دخول (اسم المستخدم + كلمة السر + تذكرني + نسيت كلمة السر).
// الجلسة بتتحفظ محلياً فالمستخدم يفضل داخل بعد القفل والفتح.
// ملاحظة: الدخول برقم تليفون أو إيميل حقيقي هيحتاج سيرفر بعدين.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';
import '../models/models.dart';
import '../widgets/app_logo.dart';

// ================= شاشة الترحيب =================
// أول شاشة في التطبيق: 3 شرائح تعريفية متحركة + زراري
// «دخول» و«إنشاء حساب» — ومفيش أي زر أدمن هنا إطلاقاً.

/// شاشة الترحيب: شرائح تعريفية عن التطبيق (شات سريع، شات
/// عالمي، خدمة عملاء ذكية) + دخول أو إنشاء حساب.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _page = PageController();
  int _slide = 0;

  ChatStore get store => widget.store;

  static const _slides = [
    (
      icon: Icons.chat_bubble,
      title: 'شات سريع ومنظّم',
      body:
          'محادثات فردية وجماعية، رد وريأكشن وتعديل وحذف — كل حاجة في مكانها.',
    ),
    (
      icon: Icons.public,
      title: 'الشات العالمي 🌍',
      body:
          'غرفة عامة لكل المستخدمين، وتقدر تنشر كمجهول — والأدمن بس اللي بيعرف إنت مين.',
    ),
    (
      icon: Icons.support_agent,
      title: 'خدمة عملاء ذكية',
      body:
          'مساعد ذكي بيجاوبك فوراً، ولو مشكلتك محتاجة إنسان بيحوّلها للأدمن وبيرد عليك.',
    ),
  ];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              // بانر لو التشغيل فشل (نت بطيء/مقطوع): التطبيق شغال
              // من النسخة المحفوظة، مع زرار إعادة محاولة.
              if (store.bootError != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.amberSoftFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.amber.shade800
                            : Colors.orange.shade200),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        '⚠️ الاتصال بالسيرفر بطيء أو مقطوع — التطبيق شغال من النسخة المحفوظة',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => store.boot(),
                        child: const Text('إعادة المحاولة 🔄'),
                      ),
                    ],
                  ),
                ),
              // شاشة بداية متحركة مع اللوجو و3 شرائح تعريفية.
              SizedBox(
                height: 250,
                child: PageView.builder(
                  controller: _page,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _slide = i),
                  itemBuilder: (context, i) {
                    final slide = _slides[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 400),
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child:
                              Icon(slide.icon, size: 56, color: Colors.white),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          slide.title,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(color: Colors.grey, fontSize: 15),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _slides.length,
                  (i) => Container(
                    width: _slide == i ? 24 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color:
                          _slide == i ? AppTheme.primary : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AppLogo(logoDataUrl: store.appLogoBase64, size: 96, radius: 24),
              const SizedBox(height: 12),
              Text(
                store.appName,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              Text(
                store.welcomeMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LoginScreen(store: store),
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text('دخول', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RegisterScreen(store: store),
                      ),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text('إنشاء حساب', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // ملحوظة: زرار «دخول الأدمن» اتشال من هنا خالص — صفحة الأدمن
              // ملهاش أي زر قبل الدخول؛ الزرار بيظهر في الرئيسية بس
              // بعد الدخول، وللمالك والمشرف (والأدمن المعيّن) بس.
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= دخول الأدمن =================
// من رابط هادي في شاشة الدخول (مش زر بارز) — بحساب مسجّل
// مسبقاً أو بكود أدمن لمرة واحدة ينشئه السوبر أدمن.

/// دخول الأدمن من نفس شاشة الدخول — بحساب مسجّل مسبقاً فقط:
/// اسم مستخدم + كلمة سر لحساب أدمن/مشرف موجود أصلاً.
/// مفيش دخول أدمن مفتوح لأي حد. أو: كود أدمن خاص لمرة واحدة
/// ينشئه السوبر أدمن — اللي معاه الكود ينشئ حساب أدمن/مشرف.
class AdminLoginEntry extends StatefulWidget {
  const AdminLoginEntry({super.key, required this.store});

  final ChatStore store;

  @override
  State<AdminLoginEntry> createState() => _AdminLoginEntryState();
}

class _AdminLoginEntryState extends State<AdminLoginEntry> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _codeName = TextEditingController();
  final TextEditingController _codeUsername = TextEditingController();
  final TextEditingController _codePassword = TextEditingController();
  UserRole _codeRole = UserRole.moderator;
  String? _error;
  String? _codeMsg;
  final TextEditingController _grantCode = TextEditingController();
  String? _grantMsg;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _code.dispose();
    _codeName.dispose();
    _codeUsername.dispose();
    _codePassword.dispose();
    _grantCode.dispose();
    super.dispose();
  }

  /// دخول الأدمن بحساب مسجّل: لو الحساب أدمن/مشرف بيتفتح
  /// التطبيق — ولو مش أدمن أو البيانات غلط بيظهر سبب الرفض.
  Future<void> _login() async {
    final result = await widget.store.adminLogin(
      username: _username.text,
      password: _password.text,
    );
    if (!mounted) return;
    switch (result) {
      case 'ok':
      case 'banned':
        Navigator.of(context).popUntil((route) => route.isFirst);
      case 'notAdmin':
        setState(() =>
            _error = 'الحساب ده مش أدمن — دخول الأدمن للأدمن والمشرفين بس');
      case 'maintenance':
        setState(() => _error = 'التطبيق تحت الصيانة');
      default:
        setState(() => _error = 'اسم المستخدم أو كلمة السر غلط');
    }
  }

  /// إنشاء حساب أدمن/مشرف بكود لمرة واحدة: الكود + الاسم +
  /// اسم مستخدم فريد + كلمة سر + الدور — لو الكود سليم
  /// الحساب بيتعمل وبيتدخل بيه فوراً.
  Future<void> _redeemCode() async {
    final err = await widget.store.redeemAdminCode(
      code: _code.text,
      name: _codeName.text,
      username: _codeUsername.text,
      password: _codePassword.text,
      role: _codeRole,
    );
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() => _codeMsg = err);
    }
  }

  /// الدخول بتصريح مؤقت: الكود بيفتح جلسة تصريح — لو المستخدم
  /// مسجّل دخوله بيرجع للرئيسية (وهيلاقي زر اللوحة)، ولو لسه
  /// بيتقاله يسجّل دخوله الأول وبعدها يلاقي الزر.
  Future<void> _redeemGrant() async {
    final result = await widget.store.redeemAccessGrant(_grantCode.text);
    if (!mounted) return;
    switch (result) {
      case 'ok':
        if (widget.store.currentUserId.isNotEmpty) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          setState(() => _grantMsg =
              'تم تفعيل التصريح ✅ — سجّل دخولك بحسابك وهتلاقي زر لوحة التحكم.');
        }
      case 'revoked':
        setState(() => _grantMsg = 'التصريح ده اتلغى');
      case 'expired':
        setState(() => _grantMsg = 'التصريح ده انتهت مدته');
      case 'exhausted':
        setState(() => _grantMsg = 'التصريح ده خلّص مراته');
      default:
        setState(() => _grantMsg = 'الكود ده غلط');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دخول الأدمن')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.admin_panel_settings,
                size: 72, color: AppTheme.primary),
            const SizedBox(height: 12),
            const Text(
              'دخول الأدمن بحساب مسجّل مسبقاً\n'
              '(اسم مستخدم + كلمة سر لحساب أدمن أو مشرف).',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'اسم مستخدم الأدمن',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _login(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _login,
                child: const Text('دخول كأدمن'),
              ),
            ),
            const Divider(height: 40),
            const Text(
              'أو: معاك كود أدمن لمرة واحدة؟',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'كود الأدمن (مثال: ADMIN-...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeName,
              decoration: const InputDecoration(
                labelText: 'الاسم',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeUsername,
              decoration: const InputDecoration(
                labelText: 'اسم مستخدم فريد',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codePassword,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة السر',
                border: OutlineInputBorder(),
              ),
            ),
            DropdownButton<UserRole>(
              value: _codeRole,
              items: const [
                DropdownMenuItem(value: UserRole.admin, child: Text('أدمن')),
                DropdownMenuItem(
                    value: UserRole.moderator, child: Text('مشرف')),
              ],
              onChanged: (v) => setState(() => _codeRole = v ?? _codeRole),
            ),
            if (_codeMsg != null)
              Text(_codeMsg!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _redeemCode,
                child: const Text('إنشاء حساب بالكود'),
              ),
            ),
            const Divider(height: 40),
            const Text(
              'أو: معاك تصريح دخول مؤقت للوحة؟ 🔑',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'التصريح بيدخّلك لوحة التحكم بالصلاحيات اللي المالك حددها — من غير ما يبقى عندك حساب أدمن.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _grantCode,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'كود التصريح (مثال: GRANT-...)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_grantMsg != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_grantMsg!,
                    style: TextStyle(
                        color: _grantMsg!.startsWith('تم')
                            ? Colors.green
                            : Colors.red)),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _redeemGrant,
                child: const Text('دخول بالتصريح'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ================= شاشة الدخول =================
// اسم المستخدم + كلمة السر + «تذكرني» + «نسيت كلمة السر؟»
// (سؤال أمان) + رابط هادي لدخول الأدمن بالكود.

/// شاشة الدخول: اسم مستخدم + كلمة سر، مع «تذكرني»
/// (الجلسة بتتحفظ محلياً) واستعادة كلمة السر بسؤال الأمان.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _remember = true;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  /// الدخول: بيبعت البيانات للمتجر — لو صح بيرجع للرئيسية،
  /// ولو الحساب محظور بيرجع برضه (main.dart هيعرض شاشة
  /// «تم حظرك»)، ولو صيانة أو بيانات غلط بيظهر السبب هنا.
  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.store.login(
      username: _username.text,
      password: _password.text,
      remember: _remember,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == 'ok' || result == 'banned') {
      // المحظور: main.dart هيعرض شاشة "تم حظرك" بالسبب والمدة.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (result == 'maintenance') {
      setState(() =>
          _error = 'التطبيق تحت الصيانة حالياً — الأدمن بس يقدر يدخل دلوقتي.');
    } else {
      setState(() => _error = 'اسم المستخدم أو كلمة السر غلط — حاول تاني');
    }
  }

  /// استعادة كلمة السر على خطوتين: الأولى اسم المستخدم
  /// (بيعرض سؤال الأمان بتاعه)، والتانية الإجابة + كلمة
  /// السر الجديدة — من غير إيميل أو رسالة خارجية.
  Future<void> _forgotPassword() async {
    final userCtrl = TextEditingController();
    final answerCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    var step = 0; // 0 = اسم المستخدم، 1 = سؤال الأمان
    String? question;
    String? error;
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('نسيت كلمة السر؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (step == 0)
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                )
              else ...[
                Text(question ?? '',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                TextField(
                  controller: answerCtrl,
                  decoration:
                      const InputDecoration(labelText: 'إجابة سؤال الأمان'),
                ),
                TextField(
                  controller: newCtrl,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'كلمة السر الجديدة'),
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child:
                      Text(error!, style: const TextStyle(color: Colors.red)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (step == 0) {
                  final name = userCtrl.text.trim();
                  ChatUser? found;
                  for (final u in widget.store.users) {
                    if (u.username.toLowerCase() == name.toLowerCase()) {
                      found = u;
                    }
                  }
                  if (found == null) {
                    setDialog(() => error = 'مفيش حساب بالاسم ده');
                    return;
                  }
                  setDialog(() {
                    question = found!.securityQuestion;
                    step = 1;
                    error = null;
                  });
                } else {
                  final err = await widget.store.resetPasswordViaSecurity(
                    username: userCtrl.text,
                    answer: answerCtrl.text,
                    newPassword: newCtrl.text,
                  );
                  if (err != null) {
                    setDialog(() => error = err);
                  } else {
                    if (ctx.mounted) Navigator.of(ctx).pop(true);
                  }
                }
              },
              child: Text(step == 0 ? 'التالي' : 'تغيير كلمة السر'),
            ),
          ],
        ),
      ),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ كلمة السر اتغيرت — ادخل بيها دلوقتي')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دخول')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.login, size: 64, color: AppTheme.primary),
            const SizedBox(height: 20),
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'اسم المستخدم',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _login(),
            ),
            CheckboxListTile(
              title: const Text('تذكرني (افضل داخل بعد القفل والفتح)'),
              value: _remember,
              onChanged: (v) => setState(() => _remember = v ?? true),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : _login,
                child: _busy
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('دخول'),
              ),
            ),
            TextButton(
              onPressed: _forgotPassword,
              child: const Text('نسيت كلمة السر؟'),
            ),
            // دخول بكود أدمن لمرة واحدة — رابط صغير وهادي تحت، مش زر بارز،
            // عشان أكواد الأدمن اللي المالك بينشئها من اللوحة تفضل شغالة
            // (الكود بينشئ حساب أدمن/مشرف جديد للي معاه الكود).
            TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AdminLoginEntry(store: widget.store),
                  ),
                );
              },
              child: const Text(
                'معاك كود أدمن لمرة واحدة؟',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
            // آخر مرة دخل فيها المستخدم (من الجلسة المحفوظة).
            if (widget.store.lastLoginAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '🕐 آخر دخول: ${widget.store.lastLoginAt!.day}/${widget.store.lastLoginAt!.month}/${widget.store.lastLoginAt!.year} '
                  '${AppTheme.timeIsolate('${widget.store.lastLoginAt!.hour.toString().padLeft(2, '0')}:${widget.store.lastLoginAt!.minute.toString().padLeft(2, '0')}')}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ================= إنشاء حساب =================
// الاسم + اسم مستخدم فريد + كلمة سر (مع مؤشر قوتها) +
// تأكيدها + كود دعوة (إجباري أو اختياري حسب إعداد الأدمن)
// + إجابة سؤال الأمان لاستعادة كلمة السر بعدين.

/// شاشة إنشاء حساب جديد: الاسم واسم مستخدم فريد وكلمة سر
/// وكود دعوة وإجابة سؤال الأمان — مع معاينة مميزات كود
/// الدعوة قبل التسجيل واقتراحات لأسماء بديلة متاحة.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _invite = TextEditingController();
  final TextEditingController _answer = TextEditingController();
  String? _error;
  bool _busy = false;
  List<String> _suggestions = [];

  /// مؤشر قوة كلمة السر: 0-4 (طول + حروف + أرقام + رموز).
  int get _passwordStrength {
    final p = _password.text;
    var score = 0;
    if (p.length >= 6) score++;
    if (p.length >= 10) score++;
    if (RegExp(r'[0-9]').hasMatch(p)) score++;
    if (RegExp(r'[A-Za-z]').hasMatch(p)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    return score.clamp(0, 4);
  }

  /// نص قوة كلمة السر المعروض جنب شريط القوة (ضعيفة/متوسطة/قوية...).
  String get _strengthLabel {
    switch (_passwordStrength) {
      case 0:
      case 1:
        return 'ضعيفة 🔴';
      case 2:
        return 'متوسطة 🟡';
      case 3:
        return 'قوية 🟢';
      default:
        return 'قوية جداً 💪';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    _invite.dispose();
    _answer.dispose();
    super.dispose();
  }

  /// إنشاء الحساب: بيبعت البيانات للمتجر — لو نجح بيرجع
  /// للرئيسية داخل بالحساب الجديد، ولو الاسم مستخدم قبل
  /// كده بيقترح أسماء بديلة متاحة.
  Future<void> _register() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.store.register(
      name: _name.text,
      username: _username.text,
      password: _password.text,
      confirmPassword: _confirm.text,
      inviteCode: _invite.text,
      securityAnswer: _answer.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() {
        _error = error;
        // لو الاسم مستخدم قبل كده: اقترح أسماء بديلة متاحة.
        _suggestions = error.contains('مستخدم قبل كده')
            ? widget.store.suggestUsernames(_username.text)
            : [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inviteRequired = widget.store.inviteRequired;
    return Scaffold(
      appBar: AppBar(title: const Text('إنشاء حساب')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.person_add, size: 64, color: AppTheme.primary),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'الاسم',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'اسم مستخدم فريد (للدخول)',
                hintText: 'مثال: mahmoud_2026',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'كلمة السر',
                border: OutlineInputBorder(),
              ),
            ),
            if (_password.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: _passwordStrength / 4,
                      backgroundColor: Colors.grey.shade300,
                      color: _passwordStrength <= 1
                          ? Colors.red
                          : _passwordStrength == 2
                              ? Colors.orange
                              : Colors.green,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(_strengthLabel, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'تأكيد كلمة السر',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _invite,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) {
                setState(() {});
                widget.store.fetchInviteCodeByCode(_invite.text);
              },
              decoration: InputDecoration(
                labelText: inviteRequired
                    ? 'كود الدعوة (إجباري)'
                    : 'كود الدعوة (اختياري)',
                hintText: 'اكتب كود الدعوة هنا',
                border: const OutlineInputBorder(),
              ),
            ),
            // معاينة مميزات كود الدعوة قبل التسجيل.
            if (_invite.text.trim().isNotEmpty)
              Builder(
                builder: (context) {
                  final code = widget.store.inviteCodeByCode(_invite.text);
                  if (code == null || !code.isUsable) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('⚠️ الكود ده مش موجود أو مش شغال.',
                          style: TextStyle(color: Colors.red)),
                    );
                  }
                  final feats = code.features.entries
                      .where((e) => e.value)
                      .map((e) => AppConstants.featureNames[e.key] ?? e.key)
                      .toList();
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.softTintFor(
                          Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🎟️ الكود ده هيفتح لك:',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(feats.isEmpty
                            ? '• دخول عادي (من غير مزايا إضافية)'
                            : feats.map((f) => '• $f').join('\n')),
                        if (code.badgeId != null)
                          const Text('• وكمان شارة مبدئية! 🎖️'),
                      ],
                    ),
                  );
                },
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _answer,
              decoration: const InputDecoration(
                labelText:
                    'سؤال الأمان: ما اسم أول مدرسة؟ (لاستعادة كلمة السر)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  children: [
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                    if (_suggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text('جرّب واحد من دول (متاح):',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      Wrap(
                        spacing: 6,
                        children: _suggestions.map((s) {
                          return ActionChip(
                            label: Text(s),
                            onPressed: () {
                              _username.text = s;
                              setState(() {
                                _suggestions = [];
                                _error = null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : _register,
                child: _busy
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('إنشاء الحساب والبروفايل'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
