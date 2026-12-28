import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_tv_app/app/app_focus_node.dart';
import 'package:simple_live_tv_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_tv_app/app/controller/base_controller.dart';
import 'package:simple_live_tv_app/app/sites.dart';

class SiteSortController extends BaseController {
  late final upFocusNodes =
      List.generate(Sites.allSites.length, (_) => AppFocusNode());
  late final downFocusNodes =
      List.generate(Sites.allSites.length, (_) => AppFocusNode());
  late final resetFocusNode = AppFocusNode();

  List<String> get _sort => AppSettingsController.instance.siteSort.toList();

  void moveUp(int index) {
    if (index <= 0) {
      SmartDialog.showToast("已经在最前");
      return;
    }
    final list = _sort;
    final item = list.removeAt(index);
    list.insert(index - 1, item);
    AppSettingsController.instance.setSiteSort(list);
    upFocusNodes[index - 1].requestFocus();
  }

  void moveDown(int index) {
    final list = _sort;
    if (index >= list.length - 1) {
      SmartDialog.showToast("已经在最后");
      return;
    }
    final item = list.removeAt(index);
    list.insert(index + 1, item);
    AppSettingsController.instance.setSiteSort(list);
    downFocusNodes[index + 1].requestFocus();
  }

  void reset() {
    AppSettingsController.instance
        .setSiteSort(Sites.allSites.keys.toList());
    upFocusNodes.first.requestFocus();
    SmartDialog.showToast("已恢复默认排序");
  }
}
