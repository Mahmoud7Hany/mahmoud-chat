// new_chat_screen.dart — بدء محادثة فردية أو إنشاء مجموعة جديدة.
// إنشاء المجموعات ميزة مقفولة: لو مش مفعّلة للمستخدم بيظهر تنبيه.
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../widgets/user_avatar.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

/// شاشة «محادثة جديدة»: قائمة المستخدمين لبدء شات خاص
/// (أو طلب مراسلة لو مفيش شات)، ومفتاح «إنشاء مجموعة» فوق —
/// المجموعات ميزة مقفولة: لو مش مفعّلة للمستخدم المفتاح
/// بيوري تنبيه بدل ما يفتح اختيار الأعضاء.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  // الأعضاء المختارين للمجموعة الجديدة (بالمعرّف).
  final Set<String> _selected = {};
  // وضع إنشاء مجموعة: بيقلب القايمة لوضع الاختيار وبيظهر
  // حقل اسم المجموعة وزرار الإنشاء تحت.
  bool _creatingGroup = false;
  final TextEditingController _groupName = TextEditingController();

  @override
  void dispose() {
    _groupName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    // المالك يشوف نفسه في القايمة (يفتح بروفايله الفخم من هنا)؛
    // المستخدم العادي ما يشوفش نفسه (ماينفعش يراسل نفسه).
    final others = visibleUsersFor(store.users, store.me)
        .where((u) => u.id != store.currentUserId || u.role == UserRole.superAdmin)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('محادثة جديدة')),
      body: Column(
        children: [
          SwitchListTile(
            title: const Text('إنشاء مجموعة 👥'),
            subtitle: Text(
              store.canCreateGroups
                  ? 'اختار الأعضاء واكتب اسم المجموعة'
                  : '🔒 إنشاء المجموعات مقفول عندك — الأدمن هو اللي بيفتحه',
            ),
            value: _creatingGroup,
            onChanged: (v) {
              if (v && !store.canCreateGroups) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                        '🔒 ميزة "إنشاء المجموعات" مقفولة عندك — كلّم الأدمن'),
                  ),
                );
                return;
              }
              setState(() => _creatingGroup = v);
            },
          ),
          if (_creatingGroup)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _groupName,
                decoration: const InputDecoration(
                  labelText: 'اسم المجموعة',
                  hintText: 'مثال: شلة الأصحاب',
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: others.length,
              itemBuilder: (context, index) {
                final user = others[index];
                final selected = _selected.contains(user.id);
                return ListTile(
                  leading: UserAvatar(
                    user: user,
                    showOnline: true,
                    messageCount: widget.store.messageCountByUser[user.id] ?? 0,
                  ),
                  title: Text(
                      '${user.name}${user.id == store.currentUserId && !user.name.contains('(أنت)') ? ' (أنت)' : ''}'),
                  subtitle: Text(
                      '${user.role == UserRole.superAdmin ? 'مالك التطبيق 👑' : user.role == UserRole.admin ? 'أدمن رئيسي' : user.role == UserRole.moderator ? 'مشرف' : 'مستخدم عادي'}'
                      '${user.isBanned ? ' • محظور' : ''}'),
                  trailing: user.id == store.currentUserId
                      // صف نفسي (المالك): أيقونة بروفايل مش شات،
                      // وما يتضافش كعضو في مجموعة (هو منشئها أصلاً).
                      ? const Icon(Icons.person_outline)
                      : _creatingGroup
                          ? Checkbox(
                          value: selected,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selected.add(user.id);
                              } else {
                                _selected.remove(user.id);
                              }
                            });
                          },
                        )
                      : const Icon(Icons.chat_bubble_outline),
                  onTap: () async {
                    // الضغط على صف نفسي (المالك): يفتح بروفايلي الفخم
                    // بدل محاولة مراسلة نفسي.
                    if (user.id == store.currentUserId) {
                      if (_creatingGroup) return;
                      if (!context.mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ProfileScreen(store: store, user: user),
                        ),
                      );
                      return;
                    }
                    if (_creatingGroup) {
                      setState(() {
                        if (selected) {
                          _selected.remove(user.id);
                        } else {
                          _selected.add(user.id);
                        }
                      });
                      return;
                    }
                    // لو فيه شات خاص موجود: افتحه. لو مفيش: ابعت
                    // طلب مراسلة (قبول أو حظر) بدل فتح شات مباشر.
                    final existing = store.dmWith(user.id);
                    if (existing != null) {
                      if (!context.mounted) return;
                      await Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) =>
                              ChatScreen(store: store, conversation: existing),
                        ),
                      );
                      return;
                    }
                    final result = await store.sendChatRequest(user.id);
                    if (!context.mounted) return;
                    final msg = switch (result) {
                      'sent' => '✅ طلب المراسلة اتبعت — استنى قبوله',
                      'exists' => 'فيه طلب مراسلة بعتته قبل كده',
                      'blocked' => '🚫 المستخدم ده محظور عندك أو حظرك',
                      'self' => 'مش هينفع تبعت لنفسك',
                      _ => 'حصلت مشكلة، جرّب تاني',
                    };
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(msg)),
                    );
                  },
                );
              },
            ),
          ),
          if (_creatingGroup)
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (_groupName.text.trim().isEmpty || _selected.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'اكتب اسم المجموعة واختار عضو واحد على الأقل'),
                        ),
                      );
                      return;
                    }
                    final conv = await store.createGroup(
                      _groupName.text,
                      _selected.toList(),
                    );
                    if (conv == null) return;
                    if (!context.mounted) return;
                    await Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) =>
                            ChatScreen(store: store, conversation: conv),
                      ),
                    );
                  },
                  child: const Text('إنشاء المجموعة'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
