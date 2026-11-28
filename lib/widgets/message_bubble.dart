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

  /// رسالة إدارية: من أدمن معيّن، أو إعلان (announcement) من أي حد.
  /// الإعلان بيتعامل معاملة رسالة الأدمن في الشكل حتى لو مرسله عادي.
  bool get _isAdmin =>
      sender.role == UserRole.admin || message.type == MessageType.announcement;

  /// رسالة المالك (الأدمن الرئيسي): مختلفة تماماً عن الكل —
  /// إلا لو هو نفسه خفى مظهره الفخم (رسايله بتبقى عادية).
  bool get _isOwner => ownerLuxuryVisible(sender);

  /// رسالة المشرف: بنفسجية فخمة مميزة عن رسايل المستخدمين العاديين.
  bool get _isModerator => sender.role == UserRole.moderator;

  /// وقت الرسالة بصيغة 12 ساعة عربي (مثال: 3:05 م).
  String get _timeLabel {
    final t = message.time;
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final period = t.hour < 12 ? 'ص' : 'م';
    return '$hour:${t.minute.toString().padLeft(2, '0')} $period';
  }

  /// أيقونة علامة القراءة حسب حالة الرسالة.
  Widget _ticks() {
    switch (message.status) {
      case MessageStatus.sent:
        return const Icon(Icons.check, size: 16, color: Colors.grey);
      case MessageStatus.delivered:
        return const Icon(Icons.done_all, size: 16, color: Colors.grey);
      case MessageStatus.read:
        return const Icon(Icons.done_all, size: 16, color: AppTheme.readBlue);
    }
  }

  @override
  Widget build(BuildContext context) {
    // رسايل المالك بتيجي يمين دايماً (حتى رسايله هو نفسه) عشان تبان
    // مميزة؛ رسايلي العادية شمال، ورسايل غيري يمين.
    final alignment = isMine && !_isAdmin && !_isOwner
        ? Alignment.centerLeft
        : Alignment.centerRight;
    // ألوان الفقاعة حسب النوع: المالك ذهبي فخم 👑، الأدمن أزرق
    // فولاذي، مشرف = بنفسجي فخم، أنا = أخضر فاتح، غيري = أبيض.
    // (الذهبي للمالك بس — الأدمن المعيّن لونه أزرق مش ذهبي.)
    final Color bubbleColor = message.isDeleted
        ? Colors.grey.shade200
        : _isAdmin
            ? const Color(0xFFE3F2FD) // أزرق فاتح
            : _isModerator
                ? const Color(0xFFF3E5F5) // بنفسجي فاتح فخم
                : isMine
                    ? AppTheme.myBubble
                    : AppTheme.otherBubble;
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
            maxWidth: MediaQuery.of(context).size.width * 0.78,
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
                                  ? const Color(0xFF6A1B9A)
                                  : AppTheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      if (_isOwner) ...[
                        const SizedBox(width: 4),
                        const RoleTag(role: UserRole.superAdmin, small: true),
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
                            color: Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '⭐ $levelLabel',
                            style: const TextStyle(fontSize: 10),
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
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ),
              if (message.type == MessageType.image && !message.isDeleted)
                Container(
                  height: 120,
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.image, size: 40, color: AppTheme.primary),
                        Text('صورة (تجريبية)',
                            style: TextStyle(color: AppTheme.primary)),
                      ],
                    ),
                  ),
                ),
              if (message.type == MessageType.voice && !message.isDeleted)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_circle_fill,
                        color: AppTheme.primary, size: 28),
                    SizedBox(width: 6),
                    Text('رسالة صوتية • 0:12 (تجريبية)'),
                  ],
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
                    color: message.isDeleted ? Colors.grey : Colors.black87,
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _timeLabel,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  if (message.isEdited && !message.isDeleted)
                    const Text(' • معدّلة',
                        style: TextStyle(fontSize: 11, color: Colors.grey)),
                  if (message.isEphemeral && !message.isDeleted)
                    const Text(' • ⏳ رسالة مؤقتة',
                        style: TextStyle(fontSize: 11, color: Colors.orange)),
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
                    color: Colors.white,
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
