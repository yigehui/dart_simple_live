import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/constant.dart';
import 'package:simple_live_tv_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_tv_app/app/event_bus.dart';
import 'package:simple_live_tv_app/app/log.dart';
import 'package:simple_live_tv_app/app/utils.dart';
import 'package:simple_live_tv_app/models/db/follow_user.dart';
import 'package:simple_live_tv_app/models/db/history.dart';
import 'package:simple_live_tv_app/services/bilibili_account_service.dart';
import 'package:simple_live_tv_app/services/db_service.dart';
import 'package:simple_live_tv_app/services/douyu_account_service.dart';
import 'package:simple_live_tv_app/services/local_storage_service.dart';
import 'package:simple_live_tv_app/services/webdav_client.dart';

class WebDavSyncService extends GetxService {
  static WebDavSyncService get instance => Get.find<WebDavSyncService>();

  static const String followsFile = 'SimpleLive_follows.json';
  static const String historiesFile = 'SimpleLive_histories.json';
  static const String blockedWordFile = 'SimpleLive_blocked_word.json';
  static const String bilibiliAccountFile = 'SimpleLive_bilibili_account.json';
  static const String douyuAccountFile = 'SimpleLive_douyu_account.json';
  static const String settingsFile = 'SimpleLive_Settings.json';

  final Set<String> _supportedFiles = {
    followsFile,
    historiesFile,
    blockedWordFile,
    bilibiliAccountFile,
    douyuAccountFile,
  };

  DAVClient? _davClient;

  var uri = "";
  var user = "";
  var password = "";
  var configured = false.obs;
  var connected = false.obs;
  var lastUploadTime = "--".obs;
  var lastRecoverTime = "--".obs;

  @override
  void onInit() {
    uri = LocalStorageService.instance.getValue(LocalStorageService.kWebDAVUri, "");
    user = LocalStorageService.instance.getValue(LocalStorageService.kWebDAVUser, "");
    password = LocalStorageService.instance
        .getValue(LocalStorageService.kWebDAVPassword, "");
    configured.value = uri.isNotEmpty;
    lastUploadTime.value = _formatTime(
      LocalStorageService.instance
          .getValue(LocalStorageService.kWebDAVLastUploadTime, 0),
    );
    lastRecoverTime.value = _formatTime(
      LocalStorageService.instance
          .getValue(LocalStorageService.kWebDAVLastRecoverTime, 0),
    );
    super.onInit();
  }

  String _formatTime(int milliseconds) {
    if (milliseconds <= 0) {
      return "--";
    }
    return Utils.parseTime(DateTime.fromMillisecondsSinceEpoch(milliseconds));
  }

  Future<bool> connect(String webDAVUri, String webDAVUser, String webDAVPassword) async {
    final cleanUri = webDAVUri.trim();
    if (cleanUri.isEmpty) {
      return false;
    }
    _davClient = null;
    connected.value = false;
    var client = DAVClient(cleanUri, webDAVUser, webDAVPassword);
    final ok = await client.pingCompleter.future;
    if (!ok) {
      return false;
    }
    _davClient = client;
    uri = cleanUri;
    user = webDAVUser;
    password = webDAVPassword;
    await LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVUri, uri);
    await LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVUser, user);
    await LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVPassword, password);
    configured.value = true;
    connected.value = true;
    return true;
  }

  Future<bool> restoreConnection() async {
    if (uri.isEmpty) {
      return false;
    }
    try {
      return await connect(uri, user, password);
    } catch (e) {
      Log.w('WebDAV reconnect failed: $e');
      connected.value = false;
      return false;
    }
  }

  Future<bool> syncAfterAccountChange() async {
    if (!configured.value) {
      return false;
    }
    try {
      if (!connected.value && !await restoreConnection()) {
        return false;
      }
      await upload();
      return true;
    } catch (e) {
      Log.w('WebDAV 自动同步失败：$e');
      return false;
    }
  }

  void clearConfig() {
    _davClient = null;
    uri = "";
    user = "";
    password = "";
    LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVUri, "");
    LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVUser, "");
    LocalStorageService.instance
        .setValue(LocalStorageService.kWebDAVPassword, "");
    configured.value = false;
    connected.value = false;
  }

  Future<void> upload() async {
    if (_davClient == null) {
      throw Exception('WebDAV 未连接');
    }

    Archive? remoteArchive;
    try {
      final remote = await _davClient!.recovery();
      remoteArchive = ZipDecoder().decodeBytes(remote);
    } catch (e) {
      Log.w('读取远端 WebDAV 备份失败，将创建新备份：$e');
    }

    final localFiles = <String, Map<String, dynamic>>{
      followsFile: {
        'data': DBService.instance.getFollowList().map((e) => e.toJson()).toList(),
      },
      historiesFile: {
        'data': DBService.instance.getHistores().map((e) => e.toJson()).toList(),
      },
      blockedWordFile: {
        'data': AppSettingsController.instance.shieldList.toList(),
      },
      bilibiliAccountFile: {
        'data': {'cookie': BiliBiliAccountService.instance.cookie},
      },
      douyuAccountFile: {
        'data': {'cookie': DouyuAccountService.instance.cookie},
      },
    };

    final archive = Archive();
    if (remoteArchive != null) {
      for (final file in remoteArchive) {
        if (file.isFile && !_supportedFiles.contains(file.name)) {
          final bytes = file.content as List<int>;
          archive.addFile(ArchiveFile(file.name, bytes.length, bytes));
        }
      }
    }

    for (final entry in localFiles.entries) {
      final fileMap = entry.value;
      final data = fileMap['data'];
      final isEmpty = data is List
          ? data.isEmpty
          : data is Map && (data['cookie'] as String?)?.isEmpty != false;
      if (isEmpty) {
        // 本机没有数据时保留云端旧文件，避免新设备上传清空云端数据。
        ArchiveFile? remoteFile;
        if (remoteArchive != null) {
          for (final file in remoteArchive) {
            if (file.name == entry.key) {
              remoteFile = file;
              break;
            }
          }
        }
        if (remoteFile != null) {
          final bytes = remoteFile.content as List<int>;
          archive.addFile(
            ArchiveFile(remoteFile.name, bytes.length, bytes),
          );
        }
        continue;
      }
      archive.addFile(
        ArchiveFile.string(entry.key, jsonEncode(fileMap)),
      );
    }

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes.isEmpty) {
      throw Exception('备份内容为空');
    }
    await _davClient!.backup(Uint8List.fromList(zipBytes));
    final now = DateTime.now();
    lastUploadTime.value = Utils.parseTime(now);
    await LocalStorageService.instance.setValue(
      LocalStorageService.kWebDAVLastUploadTime,
      now.millisecondsSinceEpoch,
    );
  }

  Future<void> recovery() async {
    if (_davClient == null) {
      throw Exception('WebDAV 未连接');
    }
    final data = await _davClient!.recovery();
    final archive = ZipDecoder().decodeBytes(data);
    var douyuAccountApplied = false;
    String? settingsDouyuCookie;
    for (final file in archive) {
      if (!file.isFile || !file.name.endsWith('.json')) {
        continue;
      }
      try {
        final jsonBody = json.decode(utf8.decode(file.content));
        final jsonData = jsonBody['data'];
        if (file.name == followsFile && jsonData is List) {
          await DBService.instance.followBox.clear();
          for (final item in jsonData) {
            final user = FollowUser.fromJson(item);
            await DBService.instance.followBox.put(user.id, user);
          }
          EventBus.instance.emit(Constant.kUpdateFollow, 0);
        } else if (file.name == historiesFile && jsonData is List) {
          for (final item in jsonData) {
            final history = History.fromJson(item);
            if (DBService.instance.historyBox.containsKey(history.id)) {
              final old = DBService.instance.historyBox.get(history.id);
              if (old!.updateTime.isAfter(history.updateTime)) {
                continue;
              }
            }
            await DBService.instance.addOrUpdateHistory(history);
          }
          EventBus.instance.emit(Constant.kUpdateHistory, 0);
        } else if (file.name == blockedWordFile && jsonData is List) {
          for (final keyword in jsonData) {
            if (keyword is String) {
              AppSettingsController.instance.addShieldList(keyword.trim());
            }
          }
        } else if (file.name == bilibiliAccountFile && jsonData is Map) {
          final cookie = jsonData['cookie'];
          if (cookie is String) {
            BiliBiliAccountService.instance.setCookie(cookie);
            await BiliBiliAccountService.instance.loadUserInfo();
          }
        } else if (file.name == douyuAccountFile && jsonData is Map) {
          final cookie = jsonData['cookie'];
          if (cookie is String && cookie.trim().isNotEmpty) {
            DouyuAccountService.instance.setCookie(cookie);
            douyuAccountApplied = true;
          }
        } else if (file.name == settingsFile && jsonData is Map) {
          final cookie = jsonData['DouyuCookie'];
          if (cookie is String && cookie.trim().isNotEmpty) {
            settingsDouyuCookie = cookie;
          }
        }
      } catch (e) {
        Log.e('WebDAV 恢复 ${file.name} 失败：$e', StackTrace.current);
      }
    }
    if (!douyuAccountApplied && settingsDouyuCookie != null) {
      // 兼容旧版 Android 备份：斗鱼 Cookie 仍保存在 Settings 的 DouyuCookie 中。
      DouyuAccountService.instance.setCookie(settingsDouyuCookie);
    }
    final now = DateTime.now();
    lastRecoverTime.value = Utils.parseTime(now);
    await LocalStorageService.instance.setValue(
      LocalStorageService.kWebDAVLastRecoverTime,
      now.millisecondsSinceEpoch,
    );
  }
}
