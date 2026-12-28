import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> editUri() async {
    final value = await _editText(
      "WebDAV 地址",
      uriController.text,
      hint: "https://dav.example.com/dav",
    );
    if (value != null) {
      uriController.text = value;
    }
  }

  Future<void> editUser() async {
    final value = await _editText(
      "用户名",
      userController.text,
      hint: "WebDAV 用户名",
    );
    if (value != null) {
      userController.text = value;
    }
  }

  Future<void> editPassword() async {
    final value = await _editText(
      "密码",
      passwordController.text,
      hint: "WebDAV 密码",
      obscure: true,
    );
    if (value != null) {
      passwordController.text = value;
    }
  }

  Future<String?> _editText(
    String title,
    String initialValue, {
    String? hint,
    bool obscure = false,
  }) {
    final textController = TextEditingController(text: initialValue);
    return Get.dialog<String>(
      AlertDialog(
        backgroundColor: Get.theme.cardColor,
        surfaceTintColor: Colors.transparent,
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 800,
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowDown):
                  NextFocusIntent(),
            },
            child: TextField(
              controller: textController,
              autofocus: true,
              obscureText: obscure,
              textInputAction: TextInputAction.done,
              style: const TextStyle(color: Colors.white, fontSize: 24),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.white10,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
              ),
              onSubmitted: (value) => Get.back(result: value),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text(
              "取消",
              style: TextStyle(color: Colors.white70),
            ),
          ),
          TextButton(
            onPressed: () => Get.back(result: textController.text),
            child: const Text(
              "确定",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    ).whenComplete(() {
      textController.dispose();
    });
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
