import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/app_style.dart';
import 'package:simple_live_tv_app/modules/webdav/webdav_controller.dart';
import 'package:simple_live_tv_app/services/webdav_sync_service.dart';
import 'package:simple_live_tv_app/widgets/app_scaffold.dart';
import 'package:simple_live_tv_app/widgets/button/highlight_button.dart';
import 'package:simple_live_tv_app/widgets/button/highlight_list_tile.dart';

class WebDavPage extends GetView<WebDavController> {
  const WebDavPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      child: Column(
        children: [
          AppStyle.vGap24,
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppStyle.hGap48,
              HighlightButton(
                focusNode: AppFocusNode(),
                iconData: Icons.arrow_back,
                text: "返回",
                onTap: () => Get.back(),
              ),
              AppStyle.hGap32,
              Text(
                "WebDAV 同步",
                style: AppStyle.titleStyleWhite.copyWith(
                  fontSize: 36.w,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
            ],
          ),
          AppStyle.vGap24,
          Expanded(
            child: ListView(
              padding: AppStyle.edgeInsetsA48,
              children: [
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller.uriController,
                  builder: (context, value, child) => HighlightListTile(
                    focusNode: controller.uriFocusNode,
                    autofocus: true,
                    title: "WebDAV 地址",
                    subtitle: value.text.isEmpty
                        ? "未设置，点击输入"
                        : value.text,
                    onTap: controller.editUri,
                  ),
                ),
                AppStyle.vGap16,
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller.userController,
                  builder: (context, value, child) => HighlightListTile(
                    focusNode: controller.userFocusNode,
                    title: "用户名",
                    subtitle: value.text.isEmpty
                        ? "未设置，点击输入"
                        : value.text,
                    onTap: controller.editUser,
                  ),
                ),
                AppStyle.vGap16,
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller.passwordController,
                  builder: (context, value, child) => HighlightListTile(
                    focusNode: controller.passwordFocusNode,
                    title: "密码",
                    subtitle: value.text.isEmpty
                        ? "未设置，点击输入"
                        : "已设置，点击修改",
                    onTap: controller.editPassword,
                  ),
                ),
                AppStyle.vGap24,
                Obx(
                  () => Text(
                    WebDavSyncService.instance.connected.value
                        ? "状态：已连接"
                        : "状态：未连接",
                    style: AppStyle.textStyleWhite,
                  ),
                ),
                AppStyle.vGap24,
                Wrap(
                  spacing: 24.w,
                  runSpacing: 16.w,
                  children: [
                    HighlightButton(
                      focusNode: controller.saveFocusNode,
                      iconData: Icons.link,
                      text: "保存并连接",
                      onTap: controller.save,
                    ),
                    HighlightButton(
                      focusNode: controller.uploadFocusNode,
                      iconData: Icons.cloud_upload_outlined,
                      text: "上传到云端",
                      onTap: controller.upload,
                    ),
                    HighlightButton(
                      focusNode: controller.recoverFocusNode,
                      iconData: Icons.cloud_download_outlined,
                      text: "从云端恢复",
                      onTap: controller.recover,
                    ),
                    HighlightButton(
                      focusNode: controller.clearFocusNode,
                      iconData: Icons.delete_outline,
                      text: "清除配置",
                      onTap: controller.clear,
                    ),
                  ],
                ),
                AppStyle.vGap24,
                Obx(
                  () => Text(
                    "上次上传：${WebDavSyncService.instance.lastUploadTime.value}\n"
                    "上次恢复：${WebDavSyncService.instance.lastRecoverTime.value}",
                    style: AppStyle.textStyleWhite,
                  ),
                ),
                AppStyle.vGap16,
                Text(
                  "上传会同步关注、历史、屏蔽词、哔哩哔哩账号和斗鱼账号；"
                  "本机为空的项不会覆盖云端。设置和标签不参与 TV 同步。",
                  style: AppStyle.textStyleWhite.copyWith(
                    fontSize: 22.w,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
