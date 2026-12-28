import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/app_style.dart';
import 'package:simple_live_tv_app/app/sites.dart';
import 'package:simple_live_tv_app/modules/site_sort/site_sort_controller.dart';
import 'package:simple_live_tv_app/widgets/app_scaffold.dart';
import 'package:simple_live_tv_app/widgets/button/highlight_button.dart';

class SiteSortPage extends GetView<SiteSortController> {
  const SiteSortPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      child: Column(
        children: [
          AppStyle.vGap24,
          Row(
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
                "直播平台排序",
                style: AppStyle.titleStyleWhite.copyWith(
                  fontSize: 36.w,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          AppStyle.vGap16,
          Padding(
            padding: AppStyle.edgeInsetsH48,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "用遥控器选择上移/下移，调整热门直播、直播栏目和搜索页的平台顺序，修改立即生效。",
                style: AppStyle.textStyleWhite.copyWith(
                  fontSize: 22.w,
                  color: Colors.white70,
                ),
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              final sites = Sites.supportSites;
              return ListView(
                padding: AppStyle.edgeInsetsA48,
                children: [
                  for (var i = 0; i < sites.length; i++) _buildRow(i, sites[i]),
                  AppStyle.vGap24,
                  HighlightButton(
                    focusNode: controller.resetFocusNode,
                    iconData: Icons.restart_alt,
                    text: "恢复默认排序",
                    onTap: controller.reset,
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(int index, Site site) {
    return Container(
      margin: EdgeInsets.only(bottom: 16.w),
      padding: AppStyle.edgeInsetsA24,
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: AppStyle.radius16,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48.w,
            child: Text(
              "${index + 1}",
              style: AppStyle.textStyleWhite.copyWith(fontSize: 28.w),
            ),
          ),
          AppStyle.hGap16,
          Image.asset(
            site.logo,
            width: 64.w,
            height: 64.w,
          ),
          AppStyle.hGap24,
          Expanded(
            child: Text(
              site.name,
              style: AppStyle.textStyleWhite.copyWith(fontSize: 28.w),
            ),
          ),
          HighlightButton(
            focusNode: controller.upFocusNodes[index],
            autofocus: index == 0,
            iconData: Icons.arrow_upward,
            text: "上移",
            onTap: () => controller.moveUp(index),
          ),
          AppStyle.hGap16,
          HighlightButton(
            focusNode: controller.downFocusNodes[index],
            iconData: Icons.arrow_downward,
            text: "下移",
            onTap: () => controller.moveDown(index),
          ),
        ],
      ),
    );
  }
}
