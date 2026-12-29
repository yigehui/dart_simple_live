import 'dart:async';

import 'package:dio/dio.dart';

class DouyuCookieRefreshResult {
  const DouyuCookieRefreshResult({
    required this.cookie,
    required this.refreshedAt,
  });

  final String cookie;
  final DateTime refreshedAt;
}

/// 用扫码登录时保存的 LTP0 长期凭证换取新的主站 acf_* Cookie。
class DouyuCookieRefresher {
  DouyuCookieRefresher({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options.connectTimeout ??= const Duration(seconds: 10);
    _dio.options.receiveTimeout ??= const Duration(seconds: 10);
    _dio.options.sendTimeout ??= const Duration(seconds: 10);
  }

  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const _safeAuth =
      'https://passport.douyu.com/lapi/passport/iframe/safeAuth';
  static const _probe =
      'https://www.douyu.com/wgapi/livenc/liveweb/follow/top3';
  static const _requiredFields = [
    'acf_uid',
    'acf_auth',
    'acf_stk',
    'acf_ltkid',
    'acf_username',
    'acf_biz',
    'acf_ct',
  ];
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

  Future<DouyuCookieRefreshResult?> refresh(String rawCookie) async {
    final existing = _parseCookie(rawCookie);
    final ltp0 = _getCookie(existing, 'ltp0');
    if (ltp0 == null || ltp0.isEmpty) {
      return null;
    }
    final dyDid = _getCookie(existing, 'dy_did') ?? '';
    final cookieHeader =
        [if (dyDid.isNotEmpty) 'dy_did=$dyDid', 'LTP0=$ltp0'].join('; ');
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    var current = Uri.parse(_safeAuth).replace(
      queryParameters: {
        'client_id': '1',
        't': timestamp,
        '_': timestamp,
        'callback': 'cb',
      },
    );
    final fields = <String, String>{};
    var finalStatus = 0;
    for (var hop = 0; hop < 8; hop++) {
      final response = await _dio.get<dynamic>(
        current.toString(),
        options: Options(
          headers: {
            'user-agent': _userAgent,
            'referer': 'https://www.douyu.com/',
            'cookie': cookieHeader,
          },
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      _collectCookies(response.headers, fields);
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final locations = response.headers['location'];
        final location =
            locations == null || locations.isEmpty ? null : locations.first;
        if (location == null || location.isEmpty) {
          break;
        }
        current = _resolveDouyuRedirect(current, location);
        continue;
      }
      finalStatus = status;
      break;
    }
    if (finalStatus != 200) {
      return null;
    }
    for (final key in _requiredFields) {
      final value = _getCookie(fields, key);
      if (value == null || value.isEmpty) {
        return null;
      }
    }

    final merged = <String, String>{};
    for (final entry in existing.entries) {
      if (_isAllowedCookie(entry.key) && entry.value.isNotEmpty) {
        merged[entry.key] = entry.value;
      }
    }
    for (final entry in fields.entries) {
      if (!_isAllowedCookie(entry.key) || entry.value.isEmpty) {
        continue;
      }
      final lower = entry.key.toLowerCase();
      merged.removeWhere((key, _) => key.toLowerCase() == lower);
      merged[entry.key] = entry.value;
    }
    if ((_getCookie(merged, 'ltp0') ?? '').isEmpty) {
      merged.removeWhere((key, _) => key.toLowerCase() == 'ltp0');
      merged['LTP0'] = ltp0;
    }
    final cookie = _buildCookieHeader(merged);
    if (cookie.isEmpty) {
      return null;
    }

    final probeResponse = await _dio.get<dynamic>(
      _probe,
      options: Options(
        headers: {
          'user-agent': _userAgent,
          'referer': 'https://www.douyu.com/',
          'cookie': cookie,
        },
        responseType: ResponseType.json,
        followRedirects: false,
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    if (probeResponse.statusCode != 200) {
      return null;
    }
    final probeBody = probeResponse.data;
    if (probeBody is! Map || _asInt(probeBody['error']) != 0) {
      return null;
    }
    return DouyuCookieRefreshResult(
      cookie: cookie,
      refreshedAt: DateTime.now(),
    );
  }

  Map<String, String> _parseCookie(String raw) {
    final result = <String, String>{};
    for (final item in raw.split(';')) {
      final pair = item.trim();
      final index = pair.indexOf('=');
      if (index <= 0) {
        continue;
      }
      final key = pair.substring(0, index).trim();
      final value = pair.substring(index + 1).trim();
      if (key.isNotEmpty && value.isNotEmpty) {
        result[key] = value;
      }
    }
    return result;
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
      if (key.isEmpty || value.isEmpty) {
        continue;
      }
      final lower = key.toLowerCase();
      jar.removeWhere((name, _) => name.toLowerCase() == lower);
      jar[key] = value;
    }
  }

  bool _isAllowedCookie(String key) {
    final lower = key.toLowerCase();
    return lower.startsWith('acf_') || _extraCookieKeys.contains(lower);
  }

  String? _getCookie(Map<String, String> jar, String name) {
    final lower = name.toLowerCase();
    for (final entry in jar.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }
    return null;
  }

  String _buildCookieHeader(Map<String, String> jar) {
    final keys = jar.keys.toList()..sort();
    return keys.map((key) => '$key=${jar[key]}').join('; ');
  }

  Uri _resolveDouyuRedirect(Uri base, String location) {
    try {
      final target = base.resolve(location);
      if (target.scheme != 'https' ||
          !(target.host == 'douyu.com' || target.host.endsWith('.douyu.com')) ||
          target.userInfo.isNotEmpty ||
          target.hasPort) {
        throw const FormatException();
      }
      return target;
    } catch (_) {
      throw Exception('斗鱼续期回调地址异常');
    }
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
