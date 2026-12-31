import 'dart:convert';

final RegExp _phonePattern = RegExp(r'^1\d{10}$');

String? validatePhone(String value) {
  final phone = value.trim();
  if (phone.isEmpty) return '请输入手机号';
  if (!_phonePattern.hasMatch(phone)) return '请输入正确的11位手机号';
  return null;
}

String? validatePassword(String value) {
  if (value.isEmpty) return '请输入密码';
  if (value.length < 6 || value.length > 64) return '密码长度需为 6-64 位';
  if (utf8.encode(value).length > 72) return '密码过长（不超过72字节）';
  return null;
}
