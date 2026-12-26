import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  const ApiError(this.code);
  final String code;

  String get text => switch (code) {
    'offline' => 'No internet. Check your connection and try again.',
    'code_wrong' => 'That code is not right. Check WhatsApp and try again.',
    'code_expired' => 'This code no longer works. Get a new code.',
    'too_many_codes' => 'Too many codes asked. Try again after one hour.',
    'slow_down' => 'Too many tries. Wait one minute.',
    'vendor_not_found' => 'No vendor has this code. Check it and try again.',
    'vendor_paused' => 'This vendor is not taking new orders right now.',
    'vendor_holiday' => 'This vendor is on holiday that day.',
    'vendor_stopped' => 'You have stopped this vendor. Join again to order.',
    'outside_area' => 'This vendor does not deliver to your address.',
    'address_needed' => 'Add your address first.',
    'no_immediate' => 'Immediate delivery is not open now. Choose normal.',
    'not_sold' => 'The vendor no longer sells this. Pull down to refresh.',
    'nothing_to_sell' => 'Choose water or milk first.',
    'too_late' => 'It is too late to change this day.',
    'date_closed' => 'This day can no longer be changed.',
    'order_closed' => 'This order is already closed.',
    'payment_closed' => 'This payment is already answered.',
    'bad_input' => 'Something is missing or wrong. Check and try again.',
    'not_added' => 'This number is not added yet. Ask your vendor to add you.',
    'too_many_jars' => 'This customer does not have so many jars.',
    'person_taken' => 'This number already delivers for a shop.',
    'login_needed' => 'Please log in again.',
    _ => 'Something went wrong. Try again.',
  };

  @override
  String toString() => 'ApiError($code)';
}

class Api {
  Api(this.role, {String? url, http.Client? client, this.onLoggedOut})
    : _base = url ?? const String.fromEnvironment('API_URL', defaultValue: 'https://droply.ecobridgers.com/api'),
      _http = client ?? http.Client();

  final String role;
  final String _base;
  final http.Client _http;
  void Function()? onLoggedOut;
  String? _token;

  bool get loggedIn => _token != null;

  Future<void> load() async => _token = (await SharedPreferences.getInstance()).getString('token_$role');

  Future<void> _save(String? token) async {
    _token = token;
    final p = await SharedPreferences.getInstance();
    token == null ? await p.remove('token_$role') : await p.setString('token_$role', token);
  }

  Future<Json> get(String path) => _send('GET', path);
  Future<Json> post(String path, [Json body = const {}]) => _send('POST', path, body);
  Future<Json> put(String path, Json body) => _send('PUT', path, body);
  Future<Json> patch(String path, Json body) => _send('PATCH', path, body);
  Future<Json> delete(String path) => _send('DELETE', path);

  Future<Json> _send(String method, String path, [Json? body]) async {
    final req = http.Request(method, Uri.parse('$_base$path'));
    if (_token != null) req.headers['authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['content-type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 20)));
    } on Exception {
      throw const ApiError('offline');
    }
    Json data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes)) as Json;
    } on Object {
      throw const ApiError('server_error');
    }
    if (res.statusCode == 200) return data;
    if (res.statusCode == 401 && _token != null) {
      await _save(null);
      onLoggedOut?.call();
    }
    throw ApiError(data['code'] as String? ?? 'server_error');
  }

  Future<void> sendCode(String phone) => post('/auth/otp', {'phone': phone, 'role': role});

  Future<void> verify(String phone, String code) async =>
      _save((await post('/auth/verify', {'phone': phone, 'role': role, 'code': code}))['token'] as String);

  Future<void> logout() async {
    try {
      await post('/auth/logout');
    } on ApiError {
      // The phone forgets the login even when the server can't be reached.
    }
    await _save(null);
    onLoggedOut?.call();
  }

  Future<void> deleteAccount() async {
    await delete(role == 'vendor' ? '/v/me' : '/c/me');
    await _save(null);
    onLoggedOut?.call();
  }
}

/// A new id for one order or payment, so that a repeated request is not counted twice.
String newKey() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
