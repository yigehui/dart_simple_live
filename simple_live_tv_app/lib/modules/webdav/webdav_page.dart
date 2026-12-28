import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/app_style.dart';
import 'package:simple_live_tv_app/modules/webdav/webdav_controller.dart';
import 'package:simple_live_tv_app/services/webdav_sync_service.dart';
import 'package:simple_live_tv_app/widgets/app_scaffold.dart';
import 'package:simple_live_tv_app/widgets/button/highlight_button.dart';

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
                _buildField(
                  controller.uriController,
                  controller.uriFocusNode,
                  "WebDAV 地址",
                  "https://dav.example.com/dav",
                  autofocus: controller.uriController.text.isEmpty,
                ),
                AppStyle.vGap16,
                _buildField(
                  controller.userController,
                  controller.userFocusNode,
                  "用户名",
                  "WebDAV 用户名",
                ),
                AppStyle.vGap16,
                _buildField(
                  controller.passwordController,
                  controller.passwordFocusNode,
                  "密码",
                  "WebDAV 密码",
                  obscure: true,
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

  Widget _buildField(
    TextEditingController controller,
    AppFocusNode focusNode,
    String label,
    String hint, {
    bool obscure = false,
    bool autofocus = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppStyle.textStyleWhite.copyWith(fontSize: 24.w),
        ),
        SizedBox(height: 8.w),
        TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscure,
          autofocus: autofocus,
          style: TextStyle(color: Colors.white, fontSize: 24.w),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.white10,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 16.w,
              vertical: 12.w,
            ),
            border: OutlineInputBorder(
              borderRadius: AppStyle.radius12,
              borderSide: BorderSide(color: Colors.white24),
            ),
          ),
        ),
      ],
    );
  }
}
