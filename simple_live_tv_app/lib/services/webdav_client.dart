import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:webdav_client/webdav_client.dart';

class DAVClient {
  late Client client;
  Completer<bool> pingCompleter = Completer();

  DAVClient(
    String webDAVUri,
    String webDAVUser,
    String webDAVPassword,
  ) {
    client = newClient(
      webDAVUri,
      user: webDAVUser,
      password: webDAVPassword,
    );
    // 不设置全局 Content-Type，避免部分 WebDAV 服务把 GET 判成 Bad Request。
    client.setHeaders({
      'accept-charset': 'utf-8',
    });
    client.setConnectTimeout(8000);
    client.setSendTimeout(8000);
    client.setReceiveTimeout(8000);
    pingCompleter.complete(_ping());
  }

  Future<bool> _ping() async {
    try {
      await client.ping();
      final resp = await client.c.req(
        client,
        'PROPFIND',
        '/',
        data:
            '<?xml version="1.0" encoding="utf-8" ?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>',
        optionsHandler: (options) {
          options.headers?['depth'] = '0';
          options.headers?['content-type'] = 'application/xml;charset=UTF-8';
          options.headers?['accept'] = 'application/xml,text/xml';
        },
      );
      return resp.statusCode == 200 || resp.statusCode == 207;
    } catch (_) {
      return false;
    }
  }

  String get root => "/simple_live_app";
  String get backupFile => "$root/backup.zip";

  Future<bool> backup(Uint8List data) async {
    try {
      await client.mkdir(root);
    } catch (_) {
      // 目录已存在时部分服务会返回 400/405，继续尝试 PUT。
    }
    final resp = await client.c.req(
      client,
      'PUT',
      backupFile,
      data: Stream.fromIterable(data.map((e) => [e])),
      optionsHandler: (options) {
        options.headers?['content-type'] = 'application/zip';
        options.headers?['content-length'] = data.length;
      },
    );
    final status = resp.statusCode;
    if (status != 200 && status != 201 && status != 204) {
      throw Exception('WebDAV 上传失败：$status ${resp.statusMessage ?? ''}');
    }
    return true;
  }

  Future<List<int>> recovery() async {
    final resp = await client.c.req<List<int>>(
      client,
      'GET',
      backupFile,
      optionsHandler: (options) {
        options.responseType = ResponseType.bytes;
        options.followRedirects = true;
        options.headers?['accept'] = '*/*';
      },
    );
    if (resp.statusCode != 200) {
      throw Exception('WebDAV 读取失败：${resp.statusCode} ${resp.statusMessage ?? ''}');
    }
    return resp.data ?? <int>[];
  }
}
