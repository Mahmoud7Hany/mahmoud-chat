// chat_screen.dart — شاشة المحادثة:
// إرسال نص/صورة/صوتي (حسب المزايا المفتوحة — المقفول يظهر بقفل)،
// رد على رسالة واقتباس، تعديل وحذف رسالتي، ريأكشن (❤️ 👍 😂 😮 😢)،
// نجمة/حفظ رسالة، بلاغ عن رسالة، بحث داخل المحادثة، معرض الوسائط،
// رسالة مثبّتة فوق المحادثة، رسائل مؤقتة (تختفي لوحدها)،
// استطلاعات وتصويت، كتم/أرشفة المحادثة، مؤشر "يكتب الآن...".
// فقاعات مميزة: رسائلي بلون مختلف، رسائل الأدمن ذهبية فخمة + شارة
// 👑 ADMIN، رسائل الموثق بصح زرقاء، علامات ✓/✓✓/مقروءة.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../services/media_picker.dart';
import '../widgets/message_bubble.dart';
import '../widgets/report_dialog.dart';
import '../widgets/user_avatar.dart';
import 'media_gallery_screen.dart';
import 'profile_screen.dart';

/// شاشة المحادثة نفسها: فقاعات الرسايل، إرسال نص/صورة/صوتي،
/// رد واقتباس وتعديل وحذف وريأكشن وحفظ وبلاغ، بحث داخل
/// المحادثة، استطلاعات، رسالة مثبّتة، رسائل مؤقتة، ووضع
/// مجهول في الشات العالمي — وبتعلّم رسايل الطرف التاني
/// كمقروءة أول ما تتفتح.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.store,
    required this.conversation,
  });

  final ChatStore store;
  final Conversation conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

// ================= حالة الشاشة =================
// الرد على رسالة / التعديل / الرسالة المؤقتة / وضع مجهول /
// البحث داخل المحادثة — كلها حالات مؤقتة بتتصفّر بعد الإرسال.
class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  ChatMessage? _replyTo; // الرسالة اللي بنرد عليها
  ChatMessage? _editing; // الرسالة اللي بنعدّلها
  bool _ephemeral = false; // الرسالة الجاية مؤقتة (تختفي بعد دقيقة)
  bool _anonymous = false; // انشر كمجهول (في الشات العالمي بس)
  String _searchQuery = ''; // بحث داخل المحادثة
  int _lastMessageCount = 0; // عدد رسايل المحادثة المفتوحة آخر مرة اتبنت

  ChatStore get store => widget.store;
  // المحادثة لازم تتقرأ من المتجر في كل build مش من الـ widget بس:
  // الدمج السحابي (_loadFromMap) بيستبدل كائنات conversations بكائنات
  // جديدة، فلو الشاشة فضلت على الكائن القديم الرسايل الحية اللي بتوصل
  // للكائن الجديد مش هتظهر أبداً. بنرجع للكائن الأصلي بس لو المحادثة
  // اتحذفت من المتجر.
  Conversation get conv {
    final fresh = store.conversations
        .where((c) => c.id == widget.conversation.id)
        .firstOrNull;
    return fresh ?? widget.conversation;
  }

  @override
  void initState() {
    super.initState();
    store.markConversationRead(conv.id);
    // شبكة أمان بدل الفحص الدوري (اتلغى): استعلام واحد عند الفتح
    // بيجيب الرسايل الأجدد من آخر رسالة محلية — لو الستريم الحي
    // مات صامتاً الرسالة توصل هنا.
    unawaited(store.resyncConversationMessages(conv.id));
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// بينزّل لقاع المحادثة (آخر رسالة) بحركة ناعمة — بعد
  /// فتح الشاشة وبعد كل رسالة بتتبعت.
  void _scrollToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  /// تنبيه قصير تحت (SnackBar) لرسائل الخطأ والرفض.
  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  /// إرسال: لو في وضع التعديل بيعدّل الرسالة بدل ما يبعت
  /// جديدة — غير كده بيبعت نص/رد/مؤقتة/مجهول للمتجر وبيترجم
  /// نتيجة الرفض (كلمة محظورة، حظر، سبام، روابط، سرعة
  /// زايدة...) لتنبيه واضح للمستخدم.
  Future<void> _send() async {
    if (_editing != null) {
      await store.editMessage(conv.id, _editing!.id, _controller.text);
      setState(() {
        _editing = null;
        _controller.clear();
      });
      return;
    }
    // أي استثناء أثناء الإرسال = فشل واضح للمستخدم، مش صمت.
    SendResult result;
    try {
      result = await store.sendMessage(
        conversationId: conv.id,
        text: _controller.text,
        replyToId: _replyTo?.id,
        replyToText: _replyTo?.displayText,
        expiresIn: _ephemeral ? const Duration(minutes: 1) : null,
        anonymous: _anonymous && conv.isGlobal,
      );
    } catch (_) {
      result = SendResult.failed;
    }
    if (!mounted) return;
    switch (result) {
      case SendResult.ok:
        _controller.clear();
        setState(() {
          _replyTo = null;
          _ephemeral = false;
          _anonymous = false;
        });
        _scrollToBottom();
      case SendResult.blockedWord:
        _showSnack('⛔ الرسالة فيها كلمة محظورة — عدّلها وابعت تاني');
      case SendResult.userBlocked:
        _showSnack('⛔ إنت محظور من إرسال الرسايل — كلّم الأدمن');
      case SendResult.userBanned:
        _showSnack('⛔ حسابك محظور بالكامل من التطبيق');
      case SendResult.pairBlocked:
        _showSnack('⛔ الأدمن منع المحادثة بينك وبين الشخص ده');
      case SendResult.peerBlocked:
        _showSnack('⛔ الشخص ده حظرك — مش هتقدر تبعت له رسايل');
      case SendResult.spamLink:
        _showSnack('⛔ الروابط ممنوعة في التطبيق');
      case SendResult.duplicate:
        _showSnack('⛔ بعت نفس الرسالة دي قبل كده — جرّب صياغة تانية');
      case SendResult.rateLimited:
        _showSnack('⏳ بعت رسايل كتير بسرعة — استنى دقيقة وحاول تاني');
      case SendResult.featureLocked:
        _showSnack('🔒 الرسائل المؤقتة مقفولة عندك — اطلب التفعيل من الأدمن');
      case SendResult.globalBanned:
        _showSnack('⛔ إنت محظور من الشات العالمي — كلّم الأدمن');
      case SendResult.mediaTooBig:
        _showSnack('📷 الملف كبير أوي — جرّب ملف أصغر');
      case SendResult.mediaQuota:
        _showSnack('⏳ الكوتا اليومية خلصت — جرّب تاني الصبح');
      case SendResult.mediaFailed:
        _showSnack('⚠️ فشل رفع الميديا — حاول تاني');
      case SendResult.failed:
        _showSnack('⚠️ الرسالة ما اتبعتتش — حاول تاني');
      case SendResult.empty:
        break;
    }
  }

  /// إرسال صورة/صوتي حقيقي — بس لو الميزة مفعّلة للمستخدم
  /// (المقفول بقفل). الصورة بتتختار من الجهاز وتتصغّر
  /// تلقائياً (~150–250KB)؛ الصوت بيتسجّل من المايك
  /// (دقيقتين كحد أقصى). الميديا بتتخزّن في مستند منفصل
  /// تحت المحادثة (media docs) — من غير Storage ومن غير بطاقة.
  Future<void> _sendMedia(MessageType type) async {
    final allowed = type == MessageType.image
        ? store.canSendImages()
        : store.canSendVoice();
    if (!allowed) {
      final name =
          type == MessageType.image ? 'إرسال الصور' : 'الرسائل الصوتية';
      _showSnack('🔒 ميزة "$name" مقفولة عندك — اطلب التفعيل من الأدمن');
      return;
    }
    if (type == MessageType.image) {
      final bytes = await pickChatImageBytes();
      if (bytes == null) return; // المستخدم ألغى الاختيار
      SendResult result;
      try {
        result = await store.sendMessage(
          conversationId: conv.id,
          text: 'صورة',
          type: MessageType.image,
          mediaBytes: bytes,
          mediaContentType: 'image/jpeg',
        );
      } catch (_) {
        result = SendResult.failed;
      }
      if (!mounted) return;
      if (result == SendResult.mediaTooBig) {
        _showSnack('📷 الصورة كبيرة أوي — جرّب صورة أصغر');
      } else if (result == SendResult.mediaQuota) {
        _showSnack('⏳ الكوتا اليومية خلصت — جرّب تاني الصبح');
      } else if (result == SendResult.ok) {
        _scrollToBottom();
      } else {
        _showSnack('⚠️ الصورة ما اتبعتتش — حاول تاني');
      }
      return;
    }
    await _recordAndSendVoice();
  }

  /// تسجيل رسالة صوتية: بيبدأ التسجيل، وبيفتح حوار فيه مؤقّت
  /// وزرار إيقاف وإرسال — وبعد الإيقاف بيبعت الصوت.
  Future<void> _recordAndSendVoice() async {
    final started = await startVoiceRecording();
    if (!started) {
      if (mounted) {
        _showSnack('🎤 المايك مش متاح — اسمح للمتصفح بالمايك وحاول تاني');
      }
      return;
    }
    if (!mounted) {
      cancelVoiceRecording();
      return;
    }
    final send = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _VoiceRecordDialog(),
    );
    if (send != true) {
      cancelVoiceRecording();
      return;
    }
    final recorded = await stopVoiceRecording();
    if (recorded == null) {
      if (mounted) _showSnack('🎤 مفيش صوت اتسجّل — حاول تاني');
      return;
    }
    SendResult result;
    try {
      result = await store.sendMessage(
        conversationId: conv.id,
        text: 'رسالة صوتية',
        type: MessageType.voice,
        mediaBytes: recorded.bytes,
        mediaContentType: 'audio/webm',
        mediaDurationSec: recorded.seconds,
      );
    } catch (_) {
      result = SendResult.failed;
    }
    if (!mounted) return;
    if (result == SendResult.mediaTooBig) {
      _showSnack('🎤 الرسالة طويلة أوي — سجّل رسالة أقصر (دقيقتين كحد أقصى)');
    } else if (result == SendResult.mediaQuota) {
      _showSnack('⏳ الكوتا اليومية خلصت — جرّب تاني الصبح');
    } else if (result == SendResult.ok) {
      _scrollToBottom();
    } else {
      _showSnack('⚠️ الرسالة الصوتية ما اتبعتتش — حاول تاني');
    }
  }

  /// المرسل اللي يظهر في الفقاعة:
  /// - رسالة مجهول: باقي المستخدمين يشوفوا "مجهول" من غير صورة ولا اسم.
  /// - الأدمن وصاحب الرسالة نفسهم: بيشوفوا الهوية الحقيقية + علامة 🕶️.
  ChatUser _displaySender(ChatMessage msg) {
    final real = store.userById(msg.senderId);
    final isMine = msg.senderId == store.currentUserId;
    if (msg.isAnonymous && !isMine && !store.isAdminViewer) {
      return ChatUser(
        id: 'anon',
        name: 'مجهول',
        username: 'anonymous',
        password: '',
        bio: 'رسالة مجهولة في الشات العالمي',
      );
    }
    return real;
  }

  /// تسمية توضيحية تحت اسم المرسل للرسائل المجهولة (للأدمن وصاحبها).
  String? _anonymousLabel(ChatMessage msg) {
    if (!msg.isAnonymous) return null;
    if (msg.senderId == store.currentUserId) return '🕶️ مجهول (رسالتك)';
    if (store.isAdminViewer) {
      return '🕶️ مجهول — الهوية الحقيقية: ${store.userName(msg.senderId)}';
    }
    return null;
  }

  /// قائمة خيارات الرسالة (بالضغط المطوّل): شوف البروفايل،
  /// رد، تعديل (رسالتي بس)، حفظ/نسخ، تثبيت، بلاغ (رسايل
  /// غيري)، حذف (رسالتي، أو أي رسالة لو عندي صلاحية حذف أي
  /// رسالة — مودريتور بصلاحية أو أدمن/مالك)، وصف ريأكشن —
  /// التثبيت بيظهر مقفول لو الميزة مش مفعّلة عندي.
  void _showMessageOptions(ChatMessage msg) {
    final isMine = msg.senderId == store.currentUserId;
    final canDeleteAny =
        store.hasPerm(Permissions.deleteAnyMessage);
    final isStarred = msg.isStarred;
    // المجهول: محدش يقدر يفتح بروفايله غير الأدمن وصاحب الرسالة.
    final canSeeProfile = !msg.isAnonymous || isMine || store.isAdminViewer;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        // الشيت بيحتوي 6 عناصر + ريأكشن — أطول من نص الشاشة على
        // الشاشات القصيرة، فبنسكروله بدل ما يفيض (الفيض كان بيخلي آخر
        // صف «إبلاغ عن الرسالة» يترسم بس من غير ما يتلمس).
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canSeeProfile)
                  ListTile(
                    leading: const Icon(Icons.person),
                    title: const Text('شوف بروفايله 👤'),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      // مهلة قصيرة بعد قفل الشيت قبل فتح شاشة جديدة —
                      // الدفع فوراً بعد الـ pop بيضيع المسار حياً (الويب).
                      await Future.delayed(
                          const Duration(milliseconds: 250));
                      if (!mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ProfileScreen(
                            store: store,
                            user: store.userById(msg.senderId),
                          ),
                        ),
                      );
                    },
                  ),
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('رد على الرسالة'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() => _replyTo = msg);
                },
              ),
              if (isMine && !msg.isDeleted)
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text('تعديل الرسالة'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _editing = msg;
                      _controller.text = msg.text;
                    });
                  },
                ),
              ListTile(
                leading: Icon(
                  isStarred ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                ),
                title: Text(isStarred ? 'إلغاء حفظ الرسالة' : 'حفظ الرسالة ⭐'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await store.toggleStar(conv.id, msg.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('نسخ الرسالة'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await Clipboard.setData(ClipboardData(text: msg.displayText));
                  _showSnack('تم النسخ ✅');
                },
              ),
              if (store.canPinMessages())
                ListTile(
                  leading: const Icon(Icons.push_pin),
                  title: Text(
                    conv.pinnedMessageId == msg.id
                        ? 'إلغاء تثبيت الرسالة'
                        : 'تثبيت الرسالة 📌',
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    if (conv.pinnedMessageId == msg.id) {
                      await store.unpinMessage(conv.id);
                    } else {
                      await store.pinMessage(conv.id, msg.id);
                    }
                  },
                )
              else
                const ListTile(
                  leading: Icon(Icons.push_pin, color: Colors.grey),
                  title: Text('تثبيت الرسالة 🔒 (الميزة مقفولة عندك)'),
                ),
              if (!isMine)
                ListTile(
                  leading: const Icon(Icons.flag, color: Colors.red),
                  title: const Text('إبلاغ عن الرسالة',
                      style: TextStyle(color: Colors.red)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    // مهلة قصيرة بعد قفل الشيت قبل فتح نموذج البلاغ —
                    // فتح الديالوج فوراً بعد الـ pop بيضيع حياً (الويب):
                    // الشيت بيتقفل والنموذج مبيظهرش (اتأكد بالفحص الحي).
                    await Future.delayed(const Duration(milliseconds: 250));
                    if (!mounted) return;
                    final form = await showReportForm(
                      context,
                      title: 'الإبلاغ عن الرسالة',
                    );
                    if (form == null) return;
                    await store.createReport(
                      targetType: 'message',
                      targetId: msg.id,
                      targetUserId: msg.senderId,
                      messageText: msg.displayText,
                      reason: form.reason,
                      description: form.description,
                    );
                    _showSnack(
                        'تم إرسال البلاغ للدعم — هيرد عليك في الإشعارات 🙏');
                  },
                ),
              if ((isMine || canDeleteAny) && !msg.isDeleted)
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: const Text('حذف الرسالة',
                      style: TextStyle(color: Colors.red)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await store.deleteMessage(conv.id, msg.id);
                  },
                ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: ['❤️', '👍', '😂', '😮', '😢'].map((emoji) {
                    return GestureDetector(
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await store.toggleReaction(conv.id, msg.id, emoji);
                      },
                      child: Text(emoji, style: const TextStyle(fontSize: 28)),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      );
      },
    );
  }

  /// إنشاء استطلاع جديد: سؤال + 3 اختيارات — الاستطلاعات
  /// للطاقم بس؛ المستخدم العادي بيوصله تنبيه بالرفض.
  Future<void> _createPoll() async {
    final questionCtrl = TextEditingController();
    final optionsCtrls = List.generate(3, (_) => TextEditingController());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استطلاع جديد 📊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: questionCtrl,
              decoration: const InputDecoration(
                hintText: 'سؤال الاستطلاع...',
              ),
            ),
            const SizedBox(height: 8),
            ...optionsCtrls.map((c) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextField(
                    controller: c,
                    decoration: const InputDecoration(
                      hintText: 'اختيار...',
                    ),
                  ),
                )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('نشر الاستطلاع'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final poll = await store.createPoll(
      conv.id,
      questionCtrl.text,
      optionsCtrls.map((c) => c.text).toList(),
    );
    if (poll == null && mounted) {
      _showSnack('الاستطلاعات للأدمن والمشرف بس');
    } else if (mounted) {
      _scrollToBottom();
    }
  }

  /// بطاقة الاستطلاع جوه المحادثة: السؤال والاختيارات بنسب
  /// التصويت — الضغط بيصوّت (وتقدر تغيّر صوتك)، والإغلاق
  /// للطاقم بس.
  Widget _pollCard(ChatMessage msg) {
    final poll = store.pollByMessageId(msg.id);
    if (poll == null) return const SizedBox.shrink();
    final total = poll.options.fold<int>(0, (s, o) => s + o.voterIds.length);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.poll, color: AppTheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    poll.question,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (poll.isClosed)
                  const Chip(
                      label: Text('مغلق 🔒'),
                      visualDensity: VisualDensity.compact)
                else if (store.me.role != UserRole.user)
                  TextButton(
                    onPressed: () => store.closePoll(poll.id),
                    child: const Text('إغلاق'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ...poll.options.asMap().entries.map((entry) {
              final optIndex = entry.key;
              final opt = entry.value;
              final votes = opt.voterIds.length;
              final pct = total == 0 ? 0.0 : votes / total;
              final voted = opt.voterIds.contains(store.currentUserId);
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: InkWell(
                  onTap: poll.isClosed
                      ? null
                      : () => store.voteOnPoll(poll.id, optIndex),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(opt.text)),
                          Text('$votes صوت (${(pct * 100).round()}%)'),
                          if (voted)
                            const Icon(Icons.check_circle,
                                color: AppTheme.primary, size: 18),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: pct,
                        backgroundColor: AppTheme.primaryLight,
                        color: AppTheme.primary,
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 6),
            Text(
              'إجمالي الأصوات: $total — اضغط على اختيار للتصويت (تقدر تغيّر صوتك)',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

// ================= واجهة المحادثة =================
// شريط علوي (الاسم/الحالة + بحث + معرض + قائمة كتم/أرشفة/حذف)،
// بانرات (حظر عالمي/محظور/مثبّتة/بحث/رد/تعديل)، قائمة الرسايل،
// وشريط الكتابة (صورة/صوتي/مؤقتة/مجهول + حقل النص + إرسال).
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final visible = conv.messages.where((m) {
          if (_searchQuery.isEmpty) return true;
          return m.displayText.contains(_searchQuery);
        }).toList();
        // رسالة جديدة وصلت للمحادثة المفتوحة (من جهاز تاني) —
        // انزل لقاع المحادثة عشان تبان فوراً. بس لو المستخدم
        // قريب من القاع أصلاً — اللي بيقرا رسايل قديمة فوق
        // متتشدّش من إيده. البحث مستثنى (العدد بيتغير مع الكتابة).
        if (_searchQuery.isEmpty && visible.length > _lastMessageCount) {
          final nearBottom = !_scroll.hasClients ||
              _scroll.position.pixels >=
                  _scroll.position.maxScrollExtent - 200;
          if (nearBottom) {
            WidgetsBinding.instance
                .addPostFrameCallback((_) => _scrollToBottom());
          }
        }
        _lastMessageCount = visible.length;
        final otherId = conv.isGroup
            ? null
            : conv.memberIds.firstWhere(
                (id) => id != store.currentUserId,
                orElse: () => '',
              );
        final other =
            otherId == null || otherId.isEmpty ? null : store.userById(otherId);
        final pinned = conv.pinnedMessage;
        final canSendEphemeralNow = store.canSendEphemeral(conversation: conv);
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                if (conv.isGroup)
                  const CircleAvatar(
                    backgroundColor: Colors.white38,
                    child: Icon(Icons.group, color: Colors.white),
                  )
                else if (other != null)
                  UserAvatar(
                    user: other,
                    radius: 18,
                    messageCount: store.messageCountByUser[other.id] ?? 0,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(store.displayTitle(conv),
                          style: const TextStyle(fontSize: 17)),
                      Text(
                        conv.isTyping
                            ? 'يكتب الآن... ✍️'
                            : conv.isGroup
                                ? membersCountLabel(conv.memberIds.length)
                                : (isActuallyOnline(
                                          presenceAt: other?.presenceAt,
                                        )
                                    ? 'متصل الآن 🟢'
                                    : 'غير متصل'),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(
                    _searchQuery.isEmpty ? Icons.search : Icons.search_off),
                tooltip: 'بحث داخل المحادثة',
                onPressed: () async {
                  final q = await showDialog<String>(
                    context: context,
                    builder: (ctx) {
                      final c = TextEditingController(text: _searchQuery);
                      return AlertDialog(
                        title: const Text('بحث داخل المحادثة 🔍'),
                        content: TextField(
                          controller: c,
                          autofocus: true,
                          decoration: const InputDecoration(
                              hintText: 'اكتب كلمة للبحث...'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(''),
                            child: const Text('مسح البحث'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.of(ctx).pop(c.text),
                            child: const Text('بحث'),
                          ),
                        ],
                      );
                    },
                  );
                  if (q != null) setState(() => _searchQuery = q.trim());
                },
              ),
              IconButton(
                icon: const Icon(Icons.photo_library),
                tooltip: 'معرض الوسائط',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          MediaGalleryScreen(store: store, conversation: conv),
                    ),
                  );
                },
              ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  switch (value) {
                    case 'poll':
                      await _createPoll();
                    case 'mute':
                      await store.toggleConversationMute(conv.id);
                    case 'archive':
                      await store.toggleConversationArchive(conv.id);
                      if (context.mounted) Navigator.of(context).pop();
                    case 'delete':
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('حذف المحادثة؟'),
                          content: const Text(
                              'هتتحذف من عندك نهائياً من غير ما ترجع.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('حذف',
                                  style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        ),
                      );
                      if (ok == true && mounted) {
                        await store.deleteConversation(conv.id);
                        if (context.mounted) Navigator.of(context).pop();
                      }
                    case 'leave':
                      final leaveOk = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('مغادرة المجموعة؟'),
                          content: Text(
                              'هتخرج من "${conv.title}" ومش هتشوف رسايلها تاني — تقدر ترجع تنضم من قايمة الجروبات.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('مغادرة',
                                  style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        ),
                      );
                      if (leaveOk == true && mounted) {
                        await store.leaveGroup(conv.id);
                        if (context.mounted) Navigator.of(context).pop();
                      }
                  }
                },
                itemBuilder: (ctx) => [
                  // الاستطلاع للطاقم بس — المستخدم العادي كان بيشوفه
                  // والضغطة بتطلع SnackBar بس، فمخفي عنه أصلاً.
                  if (store.me.role != UserRole.user)
                    const PopupMenuItem(
                        value: 'poll',
                        child: Text('📊 استطلاع جديد (أدمن/مشرف)')),
                  PopupMenuItem(
                    value: 'mute',
                    child: Text(
                        conv.isMuted ? '🔔 إلغاء الكتم' : '🔕 كتم المحادثة'),
                  ),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(conv.isArchived
                        ? '📥 إلغاء الأرشفة'
                        : '📥 أرشفة المحادثة'),
                  ),
                  // الشات العالمي محمي من الحذف (مفيش طريقة ترجّعه)،
                  // فعنصر الحذف مخفي لما المحادثة دي هي العالمي.
                  if (conv.isGroup && !conv.isGlobal)
                    const PopupMenuItem(
                      value: 'leave',
                      child: Text('🚪 مغادرة المجموعة',
                          style: TextStyle(color: Colors.red)),
                    ),
                  if (!conv.isGlobal)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('🗑️ حذف المحادثة',
                          style: TextStyle(color: Colors.red)),
                    ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // محظور من الشات العالمي: بانر أحمر فوق المحادثة.
              if (conv.isGlobal && store.isGlobalBanned(store.currentUserId))
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  color: AppTheme.redSoftFor(
                      Theme.of(context).brightness),
                  child: const Text(
                    '⛔ إنت محظور من الشات العالمي — مش هتقدر تبعت هنا، بس باقي التطبيق شغال. كلّم الأدمن.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              // محظور من إرسال الرسايل: بانر أحمر فوق المحادثة.
              if (store.me.isBlocked)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  color: AppTheme.redSoftFor(
                      Theme.of(context).brightness),
                  child: const Text(
                    '⛔ إنت محظور من إرسال الرسايل — كلّم الأدمن عشان يفك الحظر',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              // الرسالة المثبّتة: بتفضل ظاهرة فوق المحادثة.
              if (pinned != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: AppTheme.amberChipFor(
                      Theme.of(context).brightness),
                  child: Row(
                    children: [
                      const Icon(Icons.push_pin, size: 18, color: Colors.amber),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '📌 مثبّتة: ${pinned.displayText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => store.unpinMessage(conv.id),
                      ),
                    ],
                  ),
                ),
              if (_searchQuery.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: AppTheme.softTintFor(
                      Theme.of(context).brightness),
                  child: Text(
                    '🔍 نتائج البحث عن "$_searchQuery": ${visible.length} رسالة',
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final msg = visible[index];
                    final isMine = msg.senderId == store.currentUserId;
                    if (msg.type == MessageType.poll) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        child: _pollCard(msg),
                      );
                    }
                    return MessageBubble(
                      message: msg,
                      isMine: isMine,
                      sender: _displaySender(msg),
                      showSender: conv.isGroup,
                      convId: conv.id,
                      mediaLoader: store.fetchMediaDoc,
                      levelLabel: _anonymousLabel(msg) ??
                          userLevel(
                            store.messageCountByUser[msg.senderId] ?? 0,
                          ).label,
                      onLongPress: () => _showMessageOptions(msg),
                      onTapReply: () {},
                    );
                  },
                ),
              ),
              if (_replyTo != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: AppTheme.softTintFor(
                      Theme.of(context).brightness),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '↩ رد على: ${_replyTo!.displayText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _replyTo = null),
                      ),
                    ],
                  ),
                ),
              if (_editing != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: AppTheme.amberChipFor(
                      Theme.of(context).brightness),
                  child: Row(
                    children: [
                      const Expanded(
                          child: Text('✏️ وضع التعديل — عدّل واضغط إرسال')),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          _editing = null;
                          _controller.clear();
                        }),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(8),
                color: Theme.of(context).colorScheme.surface,
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.image,
                          color: store.canSendImages()
                              ? AppTheme.primary
                              : Colors.grey),
                      tooltip: store.canSendImages()
                          ? 'إرسال صورة'
                          : 'إرسال الصور 🔒 مقفولة',
                      onPressed: () => _sendMedia(MessageType.image),
                    ),
                    IconButton(
                      icon: Icon(Icons.mic,
                          color: store.canSendVoice()
                              ? AppTheme.primary
                              : Colors.grey),
                      tooltip: store.canSendVoice()
                          ? 'رسالة صوتية'
                          : 'الرسائل الصوتية 🔒 مقفولة',
                      onPressed: () => _sendMedia(MessageType.voice),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.timer,
                        color: _ephemeral
                            ? Colors.red
                            : (canSendEphemeralNow
                                ? AppTheme.primary
                                : Colors.grey),
                      ),
                      tooltip: canSendEphemeralNow
                          ? 'رسالة مؤقتة (تختفي بعد دقيقة)'
                          : 'الرسائل المؤقتة 🔒 مقفولة',
                      onPressed: canSendEphemeralNow
                          ? () => setState(() => _ephemeral = !_ephemeral)
                          : () => _showSnack(
                              '🔒 الرسائل المؤقتة مقفولة عندك — اطلب التفعيل من الأدمن'),
                    ),
                    // وضع مجهول — في الشات العالمي بس: الرسالة تظهر
                    // للباقيين باسم "مجهول"، والأدمن يشوف هويتك عادي.
                    if (conv.isGlobal)
                      IconButton(
                        icon: Icon(
                          _anonymous ? Icons.visibility_off : Icons.visibility,
                          color: _anonymous ? Colors.purple : AppTheme.primary,
                        ),
                        tooltip: _anonymous
                            ? 'مجهول 🕶️ مفعّل — رسالتك الجاية هتظهر باسم "مجهول" (الأدمن بيعرف إنت مين)'
                            : 'انشر كمجهول 🕶️',
                        onPressed: () =>
                            setState(() => _anonymous = !_anonymous),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        decoration: InputDecoration(
                          hintText: _anonymous
                              ? 'رسالة كمجهول 🕶️...'
                              : _ephemeral
                                  ? 'رسالة مؤقتة ⏳ (تختفي بعد دقيقة)...'
                                  : 'اكتب رسالتك...',
                          filled: true,
                          fillColor: AppTheme.inputFillFor(
                              Theme.of(context).brightness),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    CircleAvatar(
                      backgroundColor: AppTheme.primary,
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Colors.white),
                        onPressed: _send,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// حوار تسجيل رسالة صوتية: بيظهر مؤقّت بالثواني ونقطة حمرا
/// بتنبض، وزرار «إيقاف وإرسال» وزرار إلغاء — بحد أقصى
/// دقيقتين (بعدها بيقفل لوحده وبيبعت).
class _VoiceRecordDialog extends StatefulWidget {
  const _VoiceRecordDialog();

  @override
  State<_VoiceRecordDialog> createState() => _VoiceRecordDialogState();
}

class _VoiceRecordDialogState extends State<_VoiceRecordDialog> {
  static const int _maxSeconds = 120;
  int _seconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= _maxSeconds) Navigator.of(context).pop(true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _label {
    final m = _seconds ~/ 60;
    final s = _seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('🎤 تسجيل رسالة صوتية'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _label,
                style:
                    const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('بيتسجّل دلوقتي — دوس «إيقاف وإرسال» لما تخلص'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('إيقاف وإرسال'),
        ),
      ],
    );
  }
}
