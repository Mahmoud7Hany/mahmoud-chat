// password_hash.dart — تجزئة كلمات مرور الجروبات المقفولة.
// الباسورد عمره ما بيتخزن نص صريح في Firestore: اللي بيتخزن هو
// hash مملّح ومكرر (SHA-256)، والملح هو معرّف المحادثة نفسه
// (فريد لكل جروب). المقارنة في القواعد وفي التطبيق hash == hash،
// والمحاولة نفسها (joinAttempts) بتتبعت hash مش نص صريح.
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// عدد جولات التجزئة — بيبطّئ التخمين الأوفلاين من غير ما
/// يأثّر على تجربة المستخدم (الـ hash بيتحسب مرة واحدة).
const int _groupPasswordRounds = 5000;

/// hash كلمة مرور جروب — حتمي: نفس الجروب ونفس الكلمة = نفس الـ hash.
String hashGroupPassword(String convId, String password) {
  var digest = sha256.convert(utf8.encode('${password.trim()}|$convId'));
  for (var i = 0; i < _groupPasswordRounds - 1; i++) {
    digest = sha256.convert(digest.bytes);
  }
  return digest.toString();
}

/// هل القيمة دي شكل hash (64 خانة hex) ولا نص صريح قديم؟
bool isPasswordHash(String? value) =>
    value != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
