import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/controller/base_controller.dart';
import 'package:simple_live_tv_app/app/utils.dart';
import 'package:simple_live_tv_app/services/webdav_sync_service.dart';

class WebDavController extends BaseController {
  final WebDavSyncService service = WebDavSyncService.instance;

  late final uriController = TextEditingController(text: service.uri);
  late final userController = TextEditingController(text: service.user);
  late final passwordController = TextEditingController(text: service.password);

  var uriFocusNode = AppFocusNode();
  var userFocusNode = AppFocusNode();
  var passwordFocusNode = AppFocusNode();
  var saveFocusNode = AppFocusNode();
  var uploadFocusNode = AppFocusNode();
  var recoverFocusNode = AppFocusNode();
  var clearFocusNode = AppFocusNode();

  @override
  void onInit() {
    super.onInit();
    if (service.configured.value) {
      service.restoreConnection();
    }
  }

  Future<void> save() async {
    final uri = uriController.text.trim();
    if (uri.isEmpty) {
      SmartDialog.showToast("请输入 WebDAV 地址");
      return;
    }
    SmartDialog.showLoading(msg: "连接中...");
    try {
      final ok = await service.connect(
        uri,
        userController.text,
        passwordController.text,
      );
      SmartDialog.showToast(ok ? "WebDAV 连接成功" : "WebDAV 连接失败");
    } catch (e) {
      SmartDialog.showToast("WebDAV 连接失败：$e");
    } finally {
      SmartDialog.dismiss();
    }
  }

  Future<void> upload() async {
    if (!service.connected.value) {
      SmartDialog.showToast("请先保存并连接 WebDAV");
      return;
    }
    final confirm = await Utils.showAlertDialog(
      "上传会用 TV 当前数据覆盖云端对应数据，确定继续？",
      title: "上传到云端",
    );
    if (!confirm) {
      return;
    }
    SmartDialog.showLoading(msg: "正在上传到云端...");
    try {
      await service.upload();
      SmartDialog.showToast("上传成功");
    } catch (e) {
      SmartDialog.showToast("上传失败：$e");
    } finally {
      SmartDialog.dismiss();
    }
  }

  Future<void> recover() async {
    if (!service.connected.value) {
      SmartDialog.showToast("请先保存并连接 WebDAV");
      return;
    }
    final confirm = await Utils.showAlertDialog(
      "恢复会用云端数据覆盖 TV 的对应数据，确定继续？",
      title: "从云端恢复",
    );
    if (!confirm) {
      return;
    }
    SmartDialog.showLoading(msg: "正在恢复到本地...");
    try {
      await service.recovery();
      SmartDialog.showToast("恢复成功");
    } catch (e) {
      SmartDialog.showToast("恢复失败：$e");
    } finally {
      SmartDialog.dismiss();
    }
  }

  Future<void> clear() async {
    final result = await Utils.showAlertDialog(
      "确定要清除 WebDAV 配置吗？",
      title: "清除 WebDAV",
    );
    if (!result) {
      return;
    }
    service.clearConfig();
    uriController.clear();
    userController.clear();
    passwordController.clear();
    SmartDialog.showToast("已清除 WebDAV 配置");
  }

  @override
  void onClose() {
    uriController.dispose();
    userController.dispose();
    passwordController.dispose();
    super.onClose();
  }
}
