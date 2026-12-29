import 'dart:async';

import 'package:get/get.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:simple_live_tv_app/app/constant.dart';
import 'package:simple_live_tv_app/app/log.dart';
import 'package:simple_live_tv_app/app/sites.dart';
import 'package:simple_live_tv_app/services/local_storage_service.dart';

class DouyuAccountService extends GetxService {
  static DouyuAccountService get instance => Get.find<DouyuAccountService>();
  static const _refreshInterval = Duration(days: 3);
  static const _retryDelay = Duration(hours: 6);

  var cookie = "";
  var hasCookie = false.obs;
  final DouyuCookieRefresher _refresher = DouyuCookieRefresher();
  Timer? _refreshTimer;
  DateTime? _nextRefreshAttempt;
  bool _refreshing = false;

  @override
  void onInit() {
    cookie = LocalStorageService.instance
        .getValue(LocalStorageService.kDouyuCookie, "");
    hasCookie.value = cookie.isNotEmpty;
    setSite();
    super.onInit();
    _startAutoRefresh();
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => _refreshIfDue(),
    );
    Timer(const Duration(seconds: 5), (_) => _refreshIfDue());
  }

  void markCookieRefreshed() {
    _nextRefreshAttempt = null;
    LocalStorageService.instance.setValue(
      LocalStorageService.kDouyuCookieRefreshTime,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _refreshIfDue() async {
    if (_refreshing || cookie.trim().isEmpty) {
      return;
    }
    final now = DateTime.now();
    if (_nextRefreshAttempt != null && now.isBefore(_nextRefreshAttempt!)) {
      return;
    }
    final lastRefresh = LocalStorageService.instance
        .getValue(LocalStorageService.kDouyuCookieRefreshTime, 0);
    if (lastRefresh > 0 &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(lastRefresh)) <
            _refreshInterval) {
      return;
    }
    _refreshing = true;
    try {
      final result = await _refresher.refresh(cookie);
      if (result != null) {
        setCookie(result.cookie);
        await LocalStorageService.instance.setValue(
          LocalStorageService.kDouyuCookieRefreshTime,
          result.refreshedAt.millisecondsSinceEpoch,
        );
        _nextRefreshAttempt = result.refreshedAt.add(_refreshInterval);
        Log.logPrint("斗鱼 Cookie 已自动续期");
      } else {
        _nextRefreshAttempt = now.add(_retryDelay);
      }
    } catch (e) {
      _nextRefreshAttempt = now.add(_retryDelay);
      Log.logPrint("斗鱼 Cookie 自动续期失败：$e");
    } finally {
      _refreshing = false;
    }
  }

  void setSite() {
    var site = (Sites.allSites[Constant.kDouyu]!.liveSite as DouyuSite);
    site.cookie = cookie;
  }

  void setCookie(String cookie) {
    cookie = cookie.trim();
    if (cookie.toLowerCase().startsWith("cookie:")) {
      cookie = cookie.substring(7).trim();
    }
    this.cookie = cookie;
    _nextRefreshAttempt = null;
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyuCookie, cookie);
    hasCookie.value = cookie.isNotEmpty;
    setSite();
  }

  void clearCookie() {
    cookie = "";
    _nextRefreshAttempt = null;
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyuCookie, "");
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyuCookieRefreshTime, 0);
    hasCookie.value = false;
    setSite();
  }

  @override
  void onClose() {
    _refreshTimer?.cancel();
    super.onClose();
  }
}
