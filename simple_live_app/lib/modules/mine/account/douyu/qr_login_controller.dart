import 'dart:async';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/modules/sync/remote_sync/webdav/remote_sync_webdav_controller.dart';
import 'package:simple_live_app/services/douyu_account_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

enum DouyuQRStatus { loading, unscanned, scanned, expired, failed }

class DouyuQRLoginController extends GetxController {
  final DouyuQrLogin _login = DouyuQrLogin();

  Timer? _timer;
  bool _polling = false;
  bool _saving = false;
  bool _pollErrorNotified = false;

  var qrcodeUrl = "".obs;
  var qrStatus = DouyuQRStatus.loading.obs;

  @override
  void onInit() {
    loadQRCode();
    super.onInit();
  }

  Future<void> loadQRCode() async {
    _timer?.cancel();
    _pollErrorNotified = false;
    qrStatus.value = DouyuQRStatus.loading;
    try {
      final info = await _login.generate();
      qrcodeUrl.value = info.url;
      qrStatus.value = DouyuQRStatus.unscanned;
      _timer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => pollQRStatus(),
      );
    } catch (e) {
      Log.logPrint(e);
      SmartDialog.showToast("获取斗鱼二维码失败，请检查网络后重试");
      qrStatus.value = DouyuQRStatus.failed;
    }
  }

  Future<void> pollQRStatus() async {
    if (_polling || _saving) {
      return;
    }
    _polling = true;
    try {
      final result = await _login.poll();
      _pollErrorNotified = false;
      switch (result.status) {
        case DouyuQrPollStatus.waiting:
          break;
        case DouyuQrPollStatus.scanned:
          qrStatus.value = DouyuQRStatus.scanned;
          break;
        case DouyuQrPollStatus.expired:
          _timer?.cancel();
          qrStatus.value = DouyuQRStatus.expired;
          break;
        case DouyuQrPollStatus.confirmed:
          _timer?.cancel();
          await _saveCookie(result.cookie!);
          break;
      }
    } catch (e) {
      Log.logPrint(e);
      if (!_pollErrorNotified) {
        _pollErrorNotified = true;
        final message = e.toString().replaceFirst('Exception: ', '');
        SmartDialog.showToast("斗鱼登录失败：$message");
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _saveCookie(String cookie) async {
    if (_saving) {
      return;
    }
    _saving = true;
    try {
      DouyuAccountService.instance.setCookie(cookie);
      var synced = false;
      try {
        final dav = Get.isRegistered<RemoteSyncWebDAVController>()
            ? Get.find<RemoteSyncWebDAVController>()
            : Get.put(RemoteSyncWebDAVController(), permanent: true);
        synced = await dav.autoUpload();
      } catch (e) {
        Log.logPrint(e);
      }
      SmartDialog.showToast(
        synced ? "斗鱼登录成功，已保存并同步到 WebDAV" : "斗鱼登录成功，Cookie 已保存",
      );
      Get.back(result: true);
    } finally {
      _saving = false;
    }
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }
}
