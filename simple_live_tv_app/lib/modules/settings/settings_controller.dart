import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/controller/base_controller.dart';
import 'package:simple_live_tv_app/app/log.dart';
import 'package:simple_live_tv_app/app/utils.dart';
import 'package:simple_live_tv_app/routes/app_navigation.dart';
import 'package:simple_live_tv_app/routes/route_path.dart';
import 'package:simple_live_tv_app/services/bilibili_account_service.dart';
import 'package:simple_live_tv_app/services/douyu_account_service.dart';
import 'package:simple_live_tv_app/services/webdav_sync_service.dart';

class SettingsController extends BaseController
    with GetTickerProviderStateMixin {
  late TabController tabController;
  var tabIndex = 0.obs;

  SettingsController() {
    tabController = TabController(length: 5, vsync: this);
    tabController.animation?.addListener(() {
      var currentIndex = (tabController.animation?.value ?? 0).round();
      if (tabIndex.value == currentIndex) {
        return;
      }
      tabIndex.value = currentIndex;
      if (tabIndex.value == 0) {
        hardwareDecodeFocusNode.requestFocus();
      }
      if (tabIndex.value == 1) {
        danmakuFoucsNode.requestFocus();
      }
      if (tabIndex.value == 2) {
        autoUpdateFollowEnableFocusNode.requestFocus();
      }
      if (tabIndex.value == 3) {
        bilibiliFoucsNode.requestFocus();
      }
      if (tabIndex.value == 4) {
        siteSortFocusNode.requestFocus();
      }
    });
  }
  var hardwareDecodeFocusNode = AppFocusNode()..isFoucsed.value = true;
  var compatibleModeFocusNode = AppFocusNode();
  var scaleFoucsNode = AppFocusNode();
  var defaultQualityFocusNode = AppFocusNode();
  var danmakuFoucsNode = AppFocusNode();
  var danmakuSizeFoucsNode = AppFocusNode();
  var danmakuSpeedFoucsNode = AppFocusNode();
  var danmakuAreaFoucsNode = AppFocusNode();
  var danmakuOpacityFoucsNode = AppFocusNode();
  var danmakuStorkeFoucsNode = AppFocusNode();

  var autoUpdateFollowEnableFocusNode = AppFocusNode();
  var autoUpdateFollowDurationFocusNode = AppFocusNode();
  var updateFollowThreadFocusNode = AppFocusNode();

  var bilibiliFoucsNode = AppFocusNode();
  var douyuFoucsNode = AppFocusNode();
  var webdavFocusNode = AppFocusNode();
  var siteSortFocusNode = AppFocusNode();
  var versionFocusNode = AppFocusNode();
  void bilibiliTap() async {
    if (BiliBiliAccountService.instance.logined.value) {
      var result = await Utils.showAlertDialog("确定要退出哔哩哔哩账号吗？", title: "退出登录");
      if (result) {
        BiliBiliAccountService.instance.logout();
      }
    } else {
      AppNavigator.toBiliBiliLogin();
    }
  }

  void douyuTap() async {
    final hasCookie = DouyuAccountService.instance.hasCookie.value;
    final choice = await Get.dialog<String>(
      AlertDialog(
        backgroundColor: Get.theme.cardColor,
        surfaceTintColor: Colors.transparent,
        title: const Text("斗鱼账号"),
        content: Text(
          hasCookie ? "当前已配置 Cookie，可直接扫码更新。" : "请选择登录方式。",
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: "qr"),
            child: const Text("扫码登录"),
          ),
          TextButton(
            onPressed: () => Get.back(result: "cookie"),
            child: const Text("手动输入 Cookie"),
          ),
          if (hasCookie)
            TextButton(
              onPressed: () => Get.back(result: "clear"),
              child: const Text("清除 Cookie"),
            ),
          TextButton(
            onPressed: () => Get.back(),
            child: const Text("取消"),
          ),
        ],
      ),
    );
    if (choice == "qr") {
      await AppNavigator.toDouyuQRLogin();
      return;
    }
    if (choice == "cookie") {
      await _manualDouyuCookieLogin();
      return;
    }
    if (choice != "clear") {
      return;
    }
    var result = await Utils.showAlertDialog(
      "确定要清除斗鱼 Cookie 吗？清除后使用游客身份，高清清晰度需要重新登录。",
      title: "清除斗鱼 Cookie",
    );
    if (result) {
      DouyuAccountService.instance.clearCookie();
      SmartDialog.showToast("已清除斗鱼 Cookie");
    }
  }

  Future<void> _manualDouyuCookieLogin() async {
    var textController = TextEditingController();
    var cookie = await Get.dialog<String>(
      AlertDialog(
        title: const Text("请输入斗鱼 Cookie"),
        content: SizedBox(
          width: 700,
          child: TextField(
            controller: textController,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: "浏览器登录斗鱼后复制 Cookie，例如 dy_did=...; acf_did=...; ltp0=...",
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text("取消"),
          ),
          TextButton(
            onPressed: () => Get.back(result: textController.text),
            child: const Text("确定"),
          ),
        ],
      ),
    );
    textController.dispose();
    if (cookie == null || cookie.trim().isEmpty) {
      return;
    }
    DouyuAccountService.instance.setCookie(cookie);
    var synced = false;
    try {
      synced = await WebDavSyncService.instance.syncAfterAccountChange();
    } catch (e) {
      Log.logPrint(e);
    }
    SmartDialog.showToast(
      synced ? "斗鱼 Cookie 已保存并同步到 WebDAV" : "斗鱼 Cookie 已保存，重新进入直播间后生效",
    );
  }

  void webdavTap() {
    Get.toNamed(RoutePath.kWebDav);
  }

  void siteSortTap() {
    Get.toNamed(RoutePath.kSiteSort);
  }

}
