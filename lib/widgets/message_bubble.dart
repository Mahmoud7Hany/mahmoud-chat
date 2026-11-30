// message_bubble.dart — فقاعة رسالة واحدة.
// الأشكال واضحين ومختلفين:
// 1) رسالة المالك: تدرّج ذهبي فخم + تاج 👑 + شارة «رسالة من المالك»
//    — مختلفة تماماً عن باقي الرسايل، حتى رسايله هو نفسه.
// 2) رسالة الأدمن: ذهبية فخمة + شارة 👑 ADMIN.
// 3) رسالة المشرف: بنفسجية فخمة + شارة 🛡️ مشرف.
// 4) رسالة الموثّق: عادية + صح زرقاء ✅ جنب الاسم.
// 5) رسالة عادية: فقاعة بيضاء/خضراء عادية.
// + رد واقتباس، ريأكشن، علامات قراءة (صح/صحين/صحين أزرق)،
// + شارة المستوى (برونزي/فضي/ذهبي)، + علامة "رسالة مؤقتة" و"مميزة بنجمة".
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../services/media_picker.dart';
import 'badge_chip.dart';

/// فقاعة رسالة واحدة في الشات: الشكل واللون بيختلفوا حسب دور المُرسل
/// (مالك ذهبي فخم، أدمن أزرق، مشرف بنفسجي، عادي أبيض/أخضر)، ومعاها
/// شارة الدور والتوثيق والمستوى، والرد والريأكشن وعلامات القراءة
/// وعلامة التعديل والرسالة المؤقتة والمحفوظة.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.sender,
    required this.showSender,
    this.levelLabel,
    this.onLongPress,
    this.onTapReply,
    this.onTapBadge,
    this.convId,
    this.mediaLoader,
  });

  /// الرسالة المعروضة (النص، الوقت، الحالة، الرد، الريأكشن...).
  final ChatMessage message;

  /// true لو الرسالة دي بتاعتي أنا (بتأثر على جهة الفقاعة والصحين).
  final bool isMine;

  /// المُرسل (دوره ولونه واسمه بيحددوا شكل الفقاعة والشارة).
  final ChatUser sender;

  /// true لو اسم المُرسل يظهر فوق الرسالة (في الشات العام مثلاً).
  final bool showSender;

  /// لقب مستوى المُرسل المعروض جنب اسمه — مثال: "نشط • فضي".
  final String? levelLabel; // مثال: "نشط • فضي"

  /// الضغط المطوّل (بيفتح قائمة خيارات الرسالة: رد/حفظ/حذف...).
  final VoidCallback? onLongPress;

  /// الضغط على الاقتباس (بينط للرسالة الأصلية اللي اترد عليها).
  final VoidCallback? onTapReply;

  /// الضغط على شارة الدور جنب الاسم — بيشرح الشارة دي.
  final VoidCallback? onTapBadge; // الضغط على الشارة يشرحها

  /// معرّف المحادثة اللي فيها الرسالة (لجلب مستند الميديا المنفصل).
  final String? convId;

  /// جلب مستند ميديا واحد بالمعرّف — بيتنده لما الفقاعة
  /// تتعرض بس (قراءة كسولة). null = مفيش جلب (اختبارات/عرض قديم).
  final Future<ChatMediaDoc?> Function(String convId, String mediaId)?
      mediaLoader;

  /// رسالة إدارية: من أدمن معيّن، أو إعلان (announcement) من أي حد.
  /// الإعلان بيتعامل معاملة رسالة الأدمن في الشكل حتى لو مرسله عادي.
  bool get _isAdmin =>
      sender.role == UserRole.admin || message.type == MessageType.announcement;

  /// رسالة المالك (الأدمن الرئيسي): مختلفة تماماً عن الكل —
  /// إلا لو هو نفسه خفى مظهره الفخم (رسايله بتبقى عادية).
  bool get _isOwner => ownerLuxuryVisible(sender);

  /// رسالة المشرف: بنفسجية فخمة مميزة عن رسايل المستخدمين العاديين.
  bool get _isModerator => sender.role == UserRole.moderator;

  /// وقت الرسالة بصيغة 12 ساعة عربي (مثال: 03:05 م) — من AppTheme
  /// عشان الشكل يبقى ثابت، والعرض نفسه بـ Directionality LTR تحت.
  String get _timeLabel => AppTheme.timeLabel(message.time);

  /// أيقونة علامة القراءة حسب حالة الرسالة.
  /// على فقاعة المالك الذهبية الرمادي مش باين — فالصح والصحين
  /// بيبقوا أسود شفاف، وصح القراءة أزرق غامق بدل الفاتح.
  Widget _ticks() {
    final onGold = _isOwner && !message.isDeleted;
    switch (message.status) {
      case MessageStatus.sent:
        return Icon(Icons.check,
            size: 16, color: onGold ? Colors.black54 : Colors.grey);
      case MessageStatus.delivered:
        return Icon(Icons.done_all,
            size: 16, color: onGold ? Colors.black54 : Colors.grey);
      case MessageStatus.read:
        return Icon(Icons.done_all,
            size: 16,
            color: onGold
                ? const Color(0xFF0D47A1)
                : AppTheme.readBlue);
    }
  }

  @override
  Widget build(BuildContext context) {
    // جهة الفقاعة حسب الملكية بس — مش الدور: رسايلي أنا شمال
    // (لأي دور: مالك/أدمن/مشرف/عادي)، ورسايل غيري يمين (حتى
    // رسايل المالك والأدمن من غيري). التمييز باللون والشارة،
    // مش بالجهة (عطل حي 1.5.3+39: رسايل المالك كلها يمين
    // فبتبان مكدّسة فوق بعض بنفس العرض).
    final alignment =
        isMine ? Alignment.centerLeft : Alignment.centerRight;
    // ألوان الفقاعة حسب النوع: المالك ذهبي فخم 👑، الأدمن أزرق
    // فولاذي، مشرف = بنفسجي فخم، أنا = أخضر فاتح، غيري = أبيض.
    // (الذهبي للمالك بس — الأدمن المعيّن لونه أزرق مش ذهبي.)
    final brightness = Theme.of(context).brightness;
    final Color bubbleColor = message.isDeleted
        ? AppTheme.deletedBubbleFor(brightness)
        : _isAdmin
            ? AppTheme.adminBubbleFor(brightness)
            : _isModerator
                ? AppTheme.modBubbleFor(brightness)
                : isMine
                    ? AppTheme.myBubbleFor(brightness)
                    : AppTheme.otherBubbleFor(brightness);
    final Border? border = _isOwner
        ? Border.all(color: const Color(0xFFB8860B), width: 2)
        : _isAdmin
            ? Border.all(color: const Color(0xFF1565C0), width: 1.5)
            : _isModerator
                ? Border.all(color: const Color(0xFF6A1B9A), width: 1.5)
                : null;

    return Align(
      alignment: alignment,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            // فقاعة المالك: تدرّج ذهبي فخم + توهّج ذهبي — مختلفة تماماً.
            gradient: _isOwner && !message.isDeleted
                ? const LinearGradient(
                    colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  )
                : null,
            color: _isOwner && !message.isDeleted ? null : bubbleColor,
            border: border,
            borderRadius: BorderRadius.circular(14),
            boxShadow: _isOwner
                ? [
                    BoxShadow(
                      color: Colors.amber.withOpacity(0.45),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ]
                : const [
                    BoxShadow(color: Colors.black12, blurRadius: 2),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // شارة المالك الفخمة فوق الرسالة (ظاهرة حتى لرسايله هو نفسه).
              if (_isOwner && !message.isDeleted)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3E2723),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.workspace_premium,
                          size: 14, color: Color(0xFFFFD54F)),
                      SizedBox(width: 4),
                      Text(
                        '👑 رسالة من المالك',
                        style: TextStyle(
                          color: Color(0xFFFFD54F),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              // شارة الأدمن الفخمة فوق الرسالة.
              if (_isAdmin && !_isOwner && !message.isDeleted)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1565C0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.admin_panel_settings,
                          size: 14, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'ADMIN 👑 رسالة من الإدارة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              // اسم المُرسل + صح التوثيق + شارة المستوى.
              // اسم الأدمن بيظهر دايماً حتى لو showSender مقفول،
              // ورسايلي أنا مبيظهرش اسمي فوقها.
              if ((showSender || _isAdmin) && !isMine)
                GestureDetector(
                  onTap: onTapBadge,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sender.name,
                        style: TextStyle(
                          // اسم المالك بلون ذهبي غامق مميز، والمشرف بنفسجي.
                          color: _isOwner
                              ? const Color(0xFF6D4C00)
                              : _isModerator
                                  ? (brightness == Brightness.dark
                                      ? const Color(0xFFCE93D8)
                                      : const Color(0xFF6A1B9A))
                                  : (brightness == Brightness.dark
                                      ? const Color(0xFF4DB6AC)
                                      : AppTheme.primary),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      if (_isOwner) ...[
                        const SizedBox(width: 4),
                        const RoleTag(
                            role: UserRole.superAdmin,
                            small: true,
                            onGold: true),
                      ],
                      if (_isModerator) ...[
                        const SizedBox(width: 4),
                        const RoleTag(role: UserRole.moderator, small: true),
                      ],
                      if (sender.isVerified) ...[
                        const SizedBox(width: 3),
                        const Icon(Icons.verified,
                            size: 15, color: Colors.blue),
                      ],
                      if (levelLabel != null && levelLabel!.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.amberChipFor(brightness),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '⭐ $levelLabel',
                            style: TextStyle(
                              fontSize: 10,
                              color: brightness == Brightness.dark
                                  ? Colors.amber.shade100
                                  : Colors.amber.shade900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (message.replyToText != null &&
                  message.replyToText!.isNotEmpty)
                GestureDetector(
                  onTap: onTapReply,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '↩ ${message.replyToText!}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color: _isOwner && !message.isDeleted
                              ? Colors.black54
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant),
                    ),
                  ),
                ),
              // صورة حقيقية: بتتعرض من رابطها (Storage أو data URL
              // base64) — والضغط عليها بيكبّرها. رسالة صورة قديمة
              // من غير ميديا بتظهر كتسمية بس.
              if (message.type == MessageType.image && !message.isDeleted)
                message.mediaUrl != null
                    ? GestureDetector(
                        onTap: () =>
                            _showFullImage(context, message.mediaUrl!),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            message.mediaUrl!,
                            height: 180,
                            width: 240,
                            fit: BoxFit.cover,
                            errorBuilder: (_, e, s) => const SizedBox(
                              height: 120,
                              width: 240,
                              child: Center(
                                  child: Icon(Icons.broken_image, size: 40)),
                            ),
                          ),
                        ),
                      )
                    : message.mediaId != null &&
                            convId != null &&
                            mediaLoader != null
                        ? _LazyMediaImage(
                            convId: convId!,
                            mediaId: message.mediaId!,
                            loader: mediaLoader!,
                            onTapFull: (dataUrl) =>
                                _showFullImage(context, dataUrl),
                          )
                        : const Text(
                            '📷 صورة',
                            style: TextStyle(
                                color: Colors.grey,
                                fontStyle: FontStyle.italic),
                          ),
              // رسالة صوتية حقيقية: زرار تشغيل/إيقاف + المدة.
              // رسالة قديمة من غير ميديا بتظهر كتسمية بس.
              if (message.type == MessageType.voice && !message.isDeleted)
                message.mediaUrl != null
                    ? _VoicePlayButton(
                        url: message.mediaUrl!,
                        seconds: message.mediaDurationSec,
                      )
                    : message.mediaId != null &&
                            convId != null &&
                            mediaLoader != null
                        ? _LazyMediaVoice(
                            convId: convId!,
                            mediaId: message.mediaId!,
                            loader: mediaLoader!,
                            seconds: message.mediaDurationSec,
                          )
                        : const Text(
                            '🎤 رسالة صوتية',
                            style: TextStyle(
                                color: Colors.grey,
                                fontStyle: FontStyle.italic),
                          ),
              // نص الرسالة: بيظهر لأي رسالة مش صورة/صوت، أو لأي رسالة
              // محذوفة (displayText وقتها بيبقى "تم حذف هذه الرسالة").
              // الصور والصوت ليهم عرض خاص فوق (أيقونة)، فالنص مبيتكررش.
              if (message.type != MessageType.image &&
                      message.type != MessageType.voice ||
                  message.isDeleted)
                Text(
                  message.displayText,
                  style: TextStyle(
                    fontSize: 15,
                    fontStyle:
                        message.isDeleted ? FontStyle.italic : FontStyle.normal,
                    // رسالة المالك بخط عريض — جزء من تمييزها الكامل.
                    fontWeight: _isOwner && !message.isDeleted
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: message.isDeleted
                        ? Colors.grey
                        : (_isOwner && !message.isDeleted
                            ? Colors.black87
                            : Theme.of(context).colorScheme.onSurface),
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppTheme.timeText(
                    _timeLabel,
                    fontSize: 12,
                    // على الذهبي الرمادي مش باين — الوقت أسود شفاف.
                    color: _isOwner && !message.isDeleted
                        ? Colors.black54
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  if (message.isEdited && !message.isDeleted)
                    Text(' • معدّلة',
                        style: TextStyle(
                            fontSize: 11,
                            color: _isOwner && !message.isDeleted
                                ? Colors.black54
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant)),
                  if (message.isEphemeral && !message.isDeleted)
                    Text(' • ⏳ رسالة مؤقتة',
                        style: TextStyle(
                            fontSize: 11,
                            color: _isOwner && !message.isDeleted
                                ? Colors.black54
                                : Colors.orange)),
                  if (message.isStarred)
                    const Icon(Icons.star, size: 13, color: Colors.amber),
                  // علامات القراءة (صح/صحين) بتظهر على رسايلي أنا بس.
                  if (isMine && !message.isDeleted) ...[
                    const SizedBox(width: 4),
                    _ticks(),
                  ],
                ],
              ),
              if (message.reaction != null)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Text(message.reaction!,
                      style: const TextStyle(fontSize: 16)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بيفتح الصورة مكبّرة في حوار (مع زوم بالسحب).
void _showFullImage(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        child: Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (_, e, s) => const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'الصورة مش متاحة',
              style: TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}

/// زرار تشغيل رسالة صوتية: أيقونة تشغيل/إيقاف + مدة الرسالة.
/// التشغيل عن طريق AudioElement على الويب (media_picker).
class _VoicePlayButton extends StatefulWidget {
  const _VoicePlayButton({required this.url, this.seconds});

  /// رابط الصوت (Storage أو data URL).
  final String url;

  /// مدة الرسالة بالثواني (null = مش معروفة).
  final int? seconds;

  @override
  State<_VoicePlayButton> createState() => _VoicePlayButtonState();
}

class _VoicePlayButtonState extends State<_VoicePlayButton> {
  bool _playing = false;

  String get _label {
    final s = widget.seconds ?? 0;
    return 'رسالة صوتية • ${AppTheme.timeIsolate('${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}')}';
  }

  Future<void> _toggle() async {
    if (_playing) {
      stopAudio();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    await playAudioUrl(widget.url);
    if (mounted) setState(() => _playing = false);
  }

  @override
  void dispose() {
    if (_playing) stopAudio();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(
            _playing ? Icons.stop_circle : Icons.play_circle_fill,
            color: AppTheme.primary,
            size: 28,
          ),
          onPressed: _toggle,
        ),
        const SizedBox(width: 6),
        Text(_label),
      ],
    );
  }
}

/// صورة من مستند ميديا منفصل: بتجيب المستند مرة واحدة (من كاش
/// المتجر) وتعرض الصورة، مع مؤشر تحميل وأيقونة خطأ لو فشل.
/// الضغطة بتكبّر الصورة.
class _LazyMediaImage extends StatefulWidget {
  const _LazyMediaImage({
    required this.convId,
    required this.mediaId,
    required this.loader,
    required this.onTapFull,
  });

  final String convId;
  final String mediaId;
  final Future<ChatMediaDoc?> Function(String, String) loader;
  final void Function(String dataUrl) onTapFull;

  @override
  State<_LazyMediaImage> createState() => _LazyMediaImageState();
}

class _LazyMediaImageState extends State<_LazyMediaImage> {
  late final Future<ChatMediaDoc?> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loader(widget.convId, widget.mediaId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ChatMediaDoc?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Container(
            height: 120,
            width: 240,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        final doc = snap.data;
        if (doc == null) {
          return const SizedBox(
            height: 120,
            width: 240,
            child: Center(child: Icon(Icons.broken_image, size: 40)),
          );
        }
        return GestureDetector(
          onTap: () => widget.onTapFull(doc.dataUrl),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              doc.bytes,
              height: 180,
              width: 240,
              fit: BoxFit.cover,
              errorBuilder: (_, e, s) => const SizedBox(
                height: 120,
                width: 240,
                child: Center(child: Icon(Icons.broken_image, size: 40)),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// صوت من مستند ميديا منفصل: بيجيب المستند مرة واحدة وبعدين
/// زرار التشغيل العادي (برابط data:).
class _LazyMediaVoice extends StatefulWidget {
  const _LazyMediaVoice({
    required this.convId,
    required this.mediaId,
    required this.loader,
    this.seconds,
  });

  final String convId;
  final String mediaId;
  final Future<ChatMediaDoc?> Function(String, String) loader;
  final int? seconds;

  @override
  State<_LazyMediaVoice> createState() => _LazyMediaVoiceState();
}

class _LazyMediaVoiceState extends State<_LazyMediaVoice> {
  late final Future<ChatMediaDoc?> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loader(widget.convId, widget.mediaId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ChatMediaDoc?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(
                'بيحمّل الصوت…',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        }
        final doc = snap.data;
        if (doc == null) {
          return const Text(
            '🎤 رسالة صوتية',
            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
          );
        }
        return _VoicePlayButton(
          url: doc.dataUrl,
          seconds: widget.seconds ?? doc.durationSec,
        );
      },
    );
  }
}
