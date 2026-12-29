import 'dart:async';

import 'package:dio/dio.dart';

enum DouyuQrPollStatus { waiting, scanned, expired, confirmed }

class DouyuQrLoginInfo {
  const DouyuQrLoginInfo({
    required this.url,
    required this.code,
    required this.expireSeconds,
  });

  final String url;
  final String code;
  final int expireSeconds;
}

class DouyuQrPollResult {
  const DouyuQrPollResult(this.status, {this.cookie});

  final DouyuQrPollStatus status;
  final String? cookie;
}

/// 斗鱼扫码登录。只负责协议和 Cookie 提取，不保存任何账号数据。
class DouyuQrLogin {
  DouyuQrLogin({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options.connectTimeout ??= const Duration(seconds: 10);
    _dio.options.receiveTimeout ??= const Duration(seconds: 10);
    _dio.options.sendTimeout ??= const Duration(seconds: 10);
  }

  static const _passport = 'https://passport.douyu.com';
  static const _loginPage = 'https://passport.douyu.com/member/login';
  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const _extraCookieKeys = {
    'dy_did',
    'dy_accounts_main',
    'dy_auth',
    'dy_teen_mode',
    'ltp0',
    'm_did',
    'm_uid',
    'm_nickname',
    'm_ct',
    'm_ltkid',
    'm_biz',
    'm_stk',
    'msg_auth',
    'msg_uid',
    'post-csrfToken',
  };

  final Dio _dio;
  String _code = '';
  DateTime? _issuedAt;
  int _expireSeconds = 300;
  bool _finished = false;

  Map<String, String> _headers() => {
        'user-agent': _userAgent,
        'referer': _loginPage,
        'origin': _passport,
        'x-requested-with': 'XMLHttpRequest',
      };

  Future<DouyuQrLoginInfo> generate() async {
    final response = await _send(() => _dio.post<dynamic>(
          '$_passport/scan/generateCode',
          data: 'client_id=1&isMultiAccount=0',
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: _headers(),
            responseType: ResponseType.json,
            followRedirects: false,
            validateStatus: (status) => status != null && status < 500,
          ),
        ));
    if (response.statusCode != 200) {
      throw Exception('斗鱼二维码生成失败（${response.statusCode}）');
    }
    final body = response.data;
    if (body is! Map || _asInt(body['error']) != 0) {
      throw Exception('斗鱼二维码生成失败');
    }
    final data = body['data'];
    if (data is! Map) {
      throw Exception('斗鱼二维码生成失败');
    }
    final code = '${data['code'] ?? ''}';
    if (code.isEmpty || code.length > 128) {
      throw Exception('斗鱼二维码数据异常');
    }
    _code = code;
    _issuedAt = DateTime.now();
    final expire = _asInt(data['expire']) ?? 300;
    _expireSeconds = expire > 0 ? expire : 300;
    _finished = false;
    return DouyuQrLoginInfo(
      url:
          'https://m.douyu.com/topic/scan-login-middle-page?scan_code=${Uri.encodeQueryComponent(code)}',
      code: code,
      expireSeconds: _expireSeconds,
    );
  }

  Future<DouyuQrPollResult> poll() async {
    if (_code.isEmpty || _issuedAt == null || _finished) {
      return const DouyuQrPollResult(DouyuQrPollStatus.expired);
    }
    final lifetime = _expireSeconds > 180 ? 180 : _expireSeconds;
    if (DateTime.now().difference(_issuedAt!).inSeconds >= lifetime) {
      _finished = true;
      return const DouyuQrPollResult(DouyuQrPollStatus.expired);
    }
    final response = await _send(() => _dio.get<dynamic>(
          '$_passport/japi/scan/auth',
          queryParameters: {
            'time': DateTime.now().millisecondsSinceEpoch.toString(),
            'code': _code,
          },
          options: Options(
            headers: _headers(),
            responseType: ResponseType.json,
            followRedirects: false,
            validateStatus: (status) => status != null && status < 500,
          ),
        ));
    if (response.statusCode != 200) {
      throw Exception('斗鱼二维码状态查询失败');
    }
    final body = response.data;
    if (body is! Map) {
      throw Exception('斗鱼二维码状态异常');
    }
    final status = _asInt(body['error']);
    if (status == -2) {
      return const DouyuQrPollResult(DouyuQrPollStatus.waiting);
    }
    if (status == 1) {
      return const DouyuQrPollResult(DouyuQrPollStatus.scanned);
    }
    if (status == -1) {
      _finished = true;
      return const DouyuQrPollResult(DouyuQrPollStatus.expired);
    }
    if (status != 0) {
      throw Exception('斗鱼二维码状态异常（$status）');
    }
    _finished = true;
    final data = body['data'];
    final rawUrl = data is Map ? '${data['url'] ?? ''}' : '';
    final callback = _callbackUri(rawUrl);
    final callbackResponse = await _send(() => _dio.get<dynamic>(
          callback.toString(),
          options: Options(
            headers: _headers(),
            responseType: ResponseType.json,
            followRedirects: false,
            validateStatus: (status) => status != null && status < 500,
          ),
        ));
    if (callbackResponse.statusCode != 200) {
      throw Exception('斗鱼登录确认失败');
    }
    final cookies = <String, String>{};
    _collectCookies(response.headers, cookies);
    _collectCookies(callbackResponse.headers, cookies);
    final cookie = _buildCookie(cookies);
    if (cookie == null) {
      throw Exception('斗鱼登录成功但未获取到有效 Cookie');
    }
    return DouyuQrPollResult(DouyuQrPollStatus.confirmed, cookie: cookie);
  }

  Future<Response<dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException {
      throw Exception('斗鱼登录请求失败');
    }
  }

  Uri _callbackUri(String raw) {
    try {
      final uri = Uri.parse(raw);
      if (uri.scheme != 'https' ||
          uri.host != 'www.douyu.com' ||
          uri.path != '/api/passport/login' ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.fragment.isNotEmpty ||
          uri.queryParameters.containsKey('callback')) {
        throw const FormatException();
      }
      final query = Map<String, String>.from(uri.queryParameters)
        ..['callback'] = 'appClient_json_callback';
      return uri.replace(queryParameters: query);
    } catch (_) {
      throw Exception('斗鱼登录回调地址异常');
    }
  }

  void _collectCookies(Headers headers, Map<String, String> jar) {
    final values = headers['set-cookie'];
    if (values == null) {
      return;
    }
    for (final raw in values) {
      final pair = raw.split(';').first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) {
        continue;
      }
      final key = pair.substring(0, index).trim();
      final value = pair.substring(index + 1).trim();
      if (value.isEmpty) {
        jar.remove(key);
        continue;
      }
      if (value.runes.any((r) => r < 0x20 || r == 0x7f || r == 0x3b)) {
        continue;
      }
      jar[key] = value;
    }
  }

  String? _buildCookie(Map<String, String> jar) {
    final kept = <String, String>{};
    for (final entry in jar.entries) {
      final key = entry.key;
      if (!key.startsWith('acf_') && !_extraCookieKeys.contains(key)) {
        continue;
      }
      final value = entry.value;
      if (value.isEmpty || value.length > 2048) {
        continue;
      }
      kept[key] = value;
    }
    final hasJwt = kept.containsKey('acf_jwt_token');
    final hasClassic =
        kept.containsKey('acf_uid') && kept.containsKey('acf_auth');
    final uid = kept['acf_uid'] ?? kept['m_uid'];
    final uidNumber = uid == null ? null : int.tryParse(uid);
    if ((!hasJwt && !hasClassic) || uidNumber == null || uidNumber <= 0) {
      return null;
    }
    final keys = kept.keys.toList()..sort();
    return keys.map((key) => '$key=${kept[key]}').join('; ');
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse('${value ?? ''}');
  }
}
