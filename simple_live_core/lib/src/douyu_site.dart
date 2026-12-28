import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:simple_live_core/src/common/core_log.dart';
import 'package:simple_live_core/src/common/http_client.dart';
import 'package:simple_live_core/src/danmaku/douyu_danmaku.dart';
import 'package:simple_live_core/src/interface/live_danmaku.dart';
import 'package:simple_live_core/src/interface/live_site.dart';
import 'package:simple_live_core/src/model/live_anchor_item.dart';
import 'package:simple_live_core/src/model/live_category.dart';
import 'package:simple_live_core/src/model/live_message.dart';
import 'package:simple_live_core/src/model/live_play_url.dart';
import 'package:simple_live_core/src/model/live_room_item.dart';
import 'package:simple_live_core/src/model/live_search_result.dart';
import 'package:simple_live_core/src/model/live_room_detail.dart';
import 'package:simple_live_core/src/model/live_play_quality.dart';
import 'package:simple_live_core/src/model/live_category_result.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:simple_live_core/src/scripts/douyu_sign.dart';

class DouyuSite implements LiveSite {
  @override
  String id = "douyu";

  @override
  String name = "斗鱼直播";

  /// 用户设置的斗鱼 Cookie。留空时使用移动端 getStreamUrl 免登录线路，配置后使用 Cookie 的 getH5PlayV1。
  String cookie = "";

  static const String _did = "10000000000000000000000000001501";
  static const String _apiDouyuEnc =
      "https://www.douyu.com/wgapi/livenc/liveweb/websec/getEncryption";
  static const String _apiMobileStream =
      "https://m.douyu.com/hgapi/livenc/room/getStreamUrl";
  static const String _uaMobile =
      "Mozilla/5.0 (Linux; Android 17; 25102RKBEC Build/CP2A.260605.016) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/150.0.7871.181 Mobile Safari/537.36";
  static Map<String, dynamic> _encKey = {};

  Map<String, String> _requestHeaders(String roomId, {String? cookieValue}) {
    var effectiveCookie = (cookieValue ?? cookie).trim();
    if (effectiveCookie.isEmpty) {
      effectiveCookie = "dy_did=$_did; acf_did=$_did";
    } else if (!effectiveCookie.contains("dy_did=")) {
      effectiveCookie = "dy_did=$_did; acf_did=$_did; $effectiveCookie";
    }
    return {
      "accept": "*/*",
      "accept-language": "zh-CN,zh;q=0.9,en;q=0.8",
      "origin": "https://www.douyu.com",
      "referer": roomId.isEmpty
          ? "https://www.douyu.com"
          : "https://www.douyu.com/$roomId",
      "user-agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.43",
      "cookie": effectiveCookie,
    };
  }

  Map<String, String> _mobileRequestHeaders() {
    return {
      "accept": "*/*",
      "accept-language": "zh-CN,zh;q=0.9,en;q=0.8",
      "origin": "https://m.douyu.com",
      "referer": "https://m.douyu.com/",
      "user-agent": _uaMobile,
      "cookie": "dy_did=$_did; m_did=$_did",
    };
  }

  Future<bool> _flvVariantOk(String url) async {
    try {
      final response = await HttpClient.instance.dio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 10),
          headers: {
            "user-agent": _uaMobile,
            "referer": "https://m.douyu.com/",
          },
        ),
      );
      final body = response.data;
      if (response.statusCode != 200 || body == null) {
        return false;
      }
      final head =
          await body.stream.first.timeout(const Duration(seconds: 10));
      return head.length >= 3 &&
          head[0] == 0x46 &&
          head[1] == 0x4C &&
          head[2] == 0x56;
    } catch (_) {
      return false;
    }
  }

  Future<void> _encKeyUpdate({String? cookieValue}) async {
    final expireAt = int.tryParse(_encKey["expire_at"].toString()) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expireAt > now) {
      return;
    }
    final result = await HttpClient.instance.getJson(
      _apiDouyuEnc,
      queryParameters: {"did": _did},
      header: _requestHeaders("", cookieValue: cookieValue),
    );
    final data = result["data"];
    if (result["error"] != 0 || data == null) {
      throw Exception("获取斗鱼播放签名失败: ${result["msg"]}");
    }
    _encKey = Map<String, dynamic>.from(data);
    _encKey["expire_at"] = now + 5 * 60;
  }

  Future<String> _signPlay({
    required String roomId,
    int rate = -1,
    String cdn = "hw-h5",
    String? cookieValue,
  }) async {
    await _encKeyUpdate(cookieValue: cookieValue);
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final randStr = _encKey["rand_str"]?.toString() ?? "";
    final encTime = int.tryParse(_encKey["enc_time"].toString()) ?? 1;
    final isSpecial = int.tryParse(_encKey["is_special"].toString()) ?? 0;
    final key = _encKey["key"]?.toString() ?? "";
    final salt = isSpecial == 1 ? "" : "$roomId$ts";
    var secret = randStr;
    for (var i = 0; i < encTime; i++) {
      secret = md5.convert(utf8.encode("$secret$key")).toString();
    }
    final auth = md5.convert(utf8.encode("$secret$key$salt")).toString();
    return Uri(
      queryParameters: {
        "enc_data": _encKey["enc_data"]?.toString() ?? "",
        "tt": "$ts",
        "did": _did,
        "auth": auth,
        "cdn": cdn,
        "ver": "Douyu_new",
        "rate": "$rate",
        "hevc": "1",
        "fa": "0",
        "ive": "0",
      },
    ).query;
  }

  Future<Map<String, dynamic>> _postPlay({
    required String roomId,
    int rate = -1,
    String cdn = "hw-h5",
    String? cookieValue,
  }) async {
    final data = await _signPlay(
      roomId: roomId,
      rate: rate,
      cdn: cdn,
      cookieValue: cookieValue,
    );
    final result = await HttpClient.instance.postJson(
      "https://www.douyu.com/lapi/live/getH5PlayV1/$roomId",
      data: data,
      header: _requestHeaders(roomId, cookieValue: cookieValue),
      formUrlEncoded: true,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// 部分 ws 线路支持 expire=0 延长地址有效期，其他线路保持原样。
  static String normalizePlayUrl(String url) {
    if (url.contains("expire=300") &&
        url.contains("fcdn=ws") &&
        !url.contains("expire=0")) {
      return "$url&expire=0";
    }
    return url;
  }

  @override
  LiveDanmaku getDanmaku() => DouyuDanmaku();

  @override
  Future<List<LiveCategory>> getCategores() async {
    List<LiveCategory> categories = [];
    var result = await HttpClient.instance.getJson(
      "https://m.douyu.com/api/cate/list",
    );
    var subCateList = result["data"]["cate2Info"] as List;
    for (var item in result["data"]["cate1Info"]) {
      var cate1Id = item["cate1Id"];
      var cate1Name = item["cate1Name"];
      List<LiveSubCategory> subCategories = [];
      subCateList.where((x) => x["cate1Id"] == cate1Id).forEach((element) {
        subCategories.add(
          LiveSubCategory(
            pic: element["icon"],
            id: element["cate2Id"].toString(),
            parentId: cate1Id.toString(),
            name: element["cate2Name"].toString(),
          ),
        );
      });
      categories.add(
        LiveCategory(
          id: cate1Id.toString(),
          name: cate1Name.toString(),
          children: subCategories,
        ),
      );
    }
    // 根据ID排序
    categories.sort((a, b) => int.parse(a.id).compareTo(int.parse(b.id)));

    return categories;
  }

  @override
  Future<LiveCategoryResult> getCategoryRooms(
    LiveSubCategory category, {
    int page = 1,
  }) async {
    var result = await HttpClient.instance.getJson(
      "https://www.douyu.com/gapi/rkc/directory/mixList/2_${category.id}/$page",
      queryParameters: {},
    );

    var items = <LiveRoomItem>[];
    for (var item in result['data']['rl']) {
      if (item["type"] != 1) {
        continue;
      }
      var roomItem = LiveRoomItem(
        cover: item['rs16'].toString(),
        online: item['ol'],
        roomId: item['rid'].toString(),
        title: item['rn'].toString(),
        userName: item['nn'].toString(),
      );
      items.add(roomItem);
    }
    var hasMore = page < result['data']['pgcnt'];
    return LiveCategoryResult(hasMore: hasMore, items: items);
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualites({
    required LiveRoomDetail detail,
  }) async {
    final sign = detail.data?.toString() ?? "";
    if (cookie.trim().isEmpty && sign.isNotEmpty) {
      final fallback = [
        LivePlayQuality(
          quality: "默认",
          data: DouyuPlayData(-1, const [], useMobileRoute: true),
        ),
      ];
      try {
        final result = await _postMobileStream(detail.roomId, sign);
        final settings = result["data"]?["settings"];
        if (settings is List && settings.isNotEmpty) {
          final qualities = <LivePlayQuality>[];
          for (final item in settings) {
            if (item is! Map) continue;
            final rate = int.tryParse(item["rate"]?.toString() ?? "");
            if (rate == null) continue;
            if (qualities.any(
              (e) => (e.data as DouyuPlayData).rate == rate,
            )) {
              continue;
            }
            qualities.add(
              LivePlayQuality(
                quality: item["name"]?.toString() ?? "清晰度$rate",
                data: DouyuPlayData(rate, const [], useMobileRoute: true),
              ),
            );
          }
          if (qualities.isNotEmpty) {
            return qualities;
          }
        }
      } catch (e) {
        CoreLog.w("斗鱼移动端获取清晰度失败: $e");
      }
      return fallback;
    }

    List<LivePlayQuality> qualities = [];
    var result = await _postPlay(roomId: detail.roomId);
    if (result["error"] != 0 && cookie.trim().isNotEmpty) {
      result = await _postPlay(roomId: detail.roomId, cookieValue: "");
    }

    if (result["error"] != 0 || result["data"] == null) {
      throw Exception("获取斗鱼播放清晰度失败: ${result["msg"]}");
    }

    var cdns = <String>[];
    for (var item in (result["data"]["cdnsWithName"] ?? [])) {
      var cdn = item["cdn"]?.toString() ?? "";
      if (cdn.isNotEmpty && !cdns.contains(cdn)) {
        cdns.add(cdn);
      }
    }
    if (cdns.isEmpty) {
      for (var item in (result["data"]["cdns"] ?? [])) {
        var cdn = item.toString();
        if (cdn.isNotEmpty && !cdns.contains(cdn)) {
          cdns.add(cdn);
        }
      }
    }

    // 普通 CDN 优先，scdn 开头的 PCDN 线路放到最后
    cdns = [
      ...cdns.where((e) => !e.startsWith("scdn")),
      ...cdns.where((e) => e.startsWith("scdn")),
    ];

    for (var item in (result["data"]["multirates"] ?? [])) {
      qualities.add(
        LivePlayQuality(
          quality: item["name"].toString(),
          data: DouyuPlayData(item["rate"], cdns),
        ),
      );
    }
    return qualities;
  }

  @override
  Future<LivePlayUrl> getPlayUrls({
    required LiveRoomDetail detail,
    required LivePlayQuality quality,
  }) async {
    var args = detail.data.toString();
    var data = quality.data as DouyuPlayData;

    if (data.useMobileRoute) {
      try {
        var url = await getMobilePlayUrl(
          detail.roomId,
          args,
          rate: data.rate,
        );
        if (url.isNotEmpty) {
          return LivePlayUrl(urls: [normalizePlayUrl(url)]);
        }
      } catch (e) {
        CoreLog.w("斗鱼移动端线路获取播放地址失败: $e");
      }
      try {
        var url = await getPlayUrl(detail.roomId, args, -1, "hw-h5");
        if (url.isNotEmpty) {
          return LivePlayUrl(urls: [normalizePlayUrl(url)]);
        }
      } catch (e) {
        CoreLog.w("斗鱼游客备用线路获取播放地址失败: $e");
      }
      return LivePlayUrl(urls: []);
    }

    List<String> urls = [];
    for (var item in data.cdns) {
      try {
        var url = await getPlayUrl(detail.roomId, args, data.rate, item);
        if (url.isEmpty) {
          continue;
        }
        url = normalizePlayUrl(url);
        if (!urls.contains(url)) {
          urls.add(url);
        }
      } catch (e) {
        CoreLog.w("斗鱼 CDN $item 获取播放地址失败: $e");
      }
    }
    return LivePlayUrl(urls: urls);
  }

  Future<String> getPlayUrl(
    String roomId,
    String args,
    int rate,
    String cdn,
  ) async {
    var result = await _postPlay(roomId: roomId, rate: rate, cdn: cdn);
    if (result["error"] != 0 && cookie.trim().isNotEmpty) {
      result = await _postPlay(
        roomId: roomId,
        rate: rate,
        cdn: cdn,
        cookieValue: "",
      );
    }

    var resultData = result["data"];
    if (result["error"] != 0 || resultData == null) {
      return "";
    }
    var rtmpUrl = resultData["rtmp_url"]?.toString() ?? "";
    var rtmpLive = resultData["rtmp_live"]?.toString() ?? "";
    if (rtmpUrl.isEmpty || rtmpLive.isEmpty || rtmpLive == "null") {
      return "";
    }
    if (rtmpUrl.endsWith("/")) {
      rtmpUrl = rtmpUrl.substring(0, rtmpUrl.length - 1);
    }
    if (rtmpLive.startsWith("/")) {
      rtmpLive = rtmpLive.substring(1);
    }
    return "$rtmpUrl/${HtmlUnescape().convert(rtmpLive)}";
  }

  Future<Map<String, dynamic>> _postMobileStream(
    String roomId,
    String args, {
    int rate = -1,
  }) async {
    final result = await HttpClient.instance.postJson(
      _apiMobileStream,
      data: "$args&ver=238110521&rid=$roomId&rate=$rate",
      header: _mobileRequestHeaders(),
      formUrlEncoded: true,
    );
    final map = Map<String, dynamic>.from(result as Map);
    if (map["error"] != 0) {
      throw Exception("获取斗鱼移动端播放地址失败: ${map["msg"]}");
    }
    return map;
  }

  Future<String> getMobilePlayUrl(
    String roomId,
    String args, {
    int rate = -1,
  }) async {
    final map = await _postMobileStream(roomId, args, rate: rate);
    var url = (map["data"]?["url"] ?? "").toString();
    if (url.isEmpty) {
      throw Exception("斗鱼移动端未返回播放地址");
    }
    url = url.replaceFirst("http://", "https://");
    if (url.contains(".m3u8")) {
      final flvUrl = url.replaceFirst(".m3u8", ".flv");
      if (await _flvVariantOk(flvUrl)) {
        return flvUrl;
      }
    }
    return url;
  }

  @override
  Future<LiveCategoryResult> getRecommendRooms({int page = 1}) async {
    var result = await HttpClient.instance.getJson(
      "https://www.douyu.com/japi/weblist/apinc/allpage/6/$page",
      queryParameters: {},
    );

    var items = <LiveRoomItem>[];
    for (var item in result['data']['rl']) {
      if (item["type"] != 1) {
        continue;
      }
      var roomItem = LiveRoomItem(
        cover: item['rs16'].toString(),
        online: item['ol'],
        roomId: item['rid'].toString(),
        title: item['rn'].toString(),
        userName: item['nn'].toString(),
      );
      items.add(roomItem);
    }
    var hasMore = page < result['data']['pgcnt'];
    return LiveCategoryResult(hasMore: hasMore, items: items);
  }

  @override
  Future<LiveRoomDetail> getRoomDetail({required String roomId}) async {
    Map roomInfo = await _getRoomInfo(roomId);

    Map h5RoomInfo = await HttpClient.instance.getJson(
      "https://www.douyu.com/swf_api/h5room/$roomId",
      queryParameters: {},
      header: {
        'referer': 'https://www.douyu.com/$roomId',
        'user-agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.43',
      },
    );
    String? showTime = h5RoomInfo["data"]?["show_time"]?.toString();

    var jsEncResult = await HttpClient.instance.getText(
      "https://www.douyu.com/swf_api/homeH5Enc?rids=$roomId",
      queryParameters: {},
      header: {
        'referer': 'https://www.douyu.com/$roomId',
        'user-agent':
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.43",
      },
    );
    var crptext = json.decode(jsEncResult)["data"]["room$roomId"].toString();

    if (showTime != null && showTime.isNotEmpty) {
      try {
        int startTimeStamp = int.parse(showTime);
        int currentTimeStamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        int durationInSeconds = currentTimeStamp - startTimeStamp;

        int hours = durationInSeconds ~/ 3600;
        int minutes = (durationInSeconds % 3600) ~/ 60;
        int seconds = durationInSeconds % 60;

        String formattedDuration =
            '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
        print('斗鱼直播间 $roomId 开播时长: $formattedDuration');
      } catch (e) {
        print('计算开播时长出错: $e');
      }
    }

    return LiveRoomDetail(
      cover: roomInfo["room_pic"].toString(),
      online: int.tryParse(roomInfo["room_biz_all"]["hot"].toString()) ?? 0,
      roomId: roomInfo["room_id"].toString(),
      title: roomInfo["room_name"].toString(),
      userName: roomInfo["owner_name"].toString(),
      userAvatar: roomInfo["owner_avatar"].toString(),
      introduction: roomInfo["show_details"].toString(),
      notice: "",
      status: roomInfo["show_status"] == 1 && roomInfo["videoLoop"] != 1,
      danmakuData: roomInfo["room_id"].toString(),
      data: DouyuSign.getSign(crptext, roomInfo["room_id"].toString()),
      url: "https://www.douyu.com/$roomId",
      isRecord: roomInfo["videoLoop"] == 1,
      showTime: showTime,
    );
  }

  @override
  Future<LiveSearchRoomResult> searchRooms(
    String keyword, {
    int page = 1,
  }) async {
    var did = generateRandomString(32);
    var result = await HttpClient.instance.getJson(
      "https://www.douyu.com/japi/search/api/searchShow",
      queryParameters: {"kw": keyword, "page": page, "pageSize": 20},
      header: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.51',
        'referer': 'https://www.douyu.com/search/',
        'Cookie': 'dy_did=$did;acf_did=$did',
      },
    );
    if (result['error'] != 0) {
      throw Exception(result['msg']);
    }
    var items = <LiveRoomItem>[];
    for (var item in result["data"]["relateShow"]) {
      var roomItem = LiveRoomItem(
        roomId: item["rid"].toString(),
        title: item["roomName"].toString(),
        cover: item["roomSrc"].toString(),
        userName: item["nickName"].toString(),
        online: parseHotNum(item["hot"].toString()),
      );
      items.add(roomItem);
    }
    var hasMore = result["data"]["relateShow"].isNotEmpty;
    return LiveSearchRoomResult(hasMore: hasMore, items: items);
  }

  Future<Map> _getRoomInfo(String roomId) async {
    var result = await HttpClient.instance.getJson(
      "https://www.douyu.com/betard/$roomId",
      queryParameters: {},
      header: {
        'referer': 'https://www.douyu.com/$roomId',
        'user-agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.43',
      },
    );
    Map roomInfo;
    if (result is String) {
      roomInfo = json.decode(result)["room"];
    } else {
      roomInfo = result["room"];
    }
    return roomInfo;
  }

  //生成指定长度的16进制随机字符串
  String generateRandomString(int length) {
    var random = Random.secure();
    var values = List<int>.generate(length, (i) => random.nextInt(16));
    StringBuffer stringBuffer = StringBuffer();
    for (var item in values) {
      stringBuffer.write(item.toRadixString(16));
    }
    return stringBuffer.toString();
  }

  @override
  Future<LiveSearchAnchorResult> searchAnchors(
    String keyword, {
    int page = 1,
  }) async {
    var did = generateRandomString(32);
    var result = await HttpClient.instance.getJson(
      "https://www.douyu.com/japi/search/api/searchUser",
      queryParameters: {
        "kw": keyword,
        "page": page,
        "pageSize": 20,
        "filterType": 1,
      },
      header: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 Edg/114.0.1823.51',
        'referer': 'https://www.douyu.com/search/',
        'Cookie': 'dy_did=$did;acf_did=$did',
      },
    );

    var items = <LiveAnchorItem>[];
    for (var item in result["data"]["relateUser"]) {
      var liveStatus =
          (int.tryParse(item["anchorInfo"]["isLive"].toString()) ?? 0) == 1;
      var roomType =
          (int.tryParse(item["anchorInfo"]["roomType"].toString()) ?? 0);
      var roomItem = LiveAnchorItem(
        roomId: item["anchorInfo"]["rid"].toString(),
        avatar: item["anchorInfo"]["avatar"].toString(),
        userName: item["anchorInfo"]["nickName"].toString(),
        liveStatus: liveStatus && roomType == 0,
      );
      items.add(roomItem);
    }
    var hasMore = result["data"]["relateUser"].isNotEmpty;
    return LiveSearchAnchorResult(hasMore: hasMore, items: items);
  }

  @override
  Future<bool> getLiveStatus({required String roomId}) async {
    var roomInfo = await _getRoomInfo(roomId);
    return roomInfo["show_status"] == 1 && roomInfo["videoLoop"] != 1;
  }

  int parseHotNum(String hn) {
    try {
      var num = double.parse(hn.replaceAll("万", ""));
      if (hn.contains("万")) {
        num *= 10000;
      }
      return num.round();
    } catch (_) {
      return -999;
    }
  }

  @override
  Future<List<LiveSuperChatMessage>> getSuperChatMessage({
    required String roomId,
  }) {
    //尚不支持
    return Future.value([]);
  }
}

class DouyuPlayData {
  final int rate;
  final List<String> cdns;
  final bool useMobileRoute;

  DouyuPlayData(this.rate, this.cdns, {this.useMobileRoute = false});
}
