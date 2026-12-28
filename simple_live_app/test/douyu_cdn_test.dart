import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_core/simple_live_core.dart';

class _FakeDouyuSite extends DouyuSite {
  final Set<String> failedCdns;

  _FakeDouyuSite(this.failedCdns);

  @override
  Future<String> getPlayUrl(
    String roomId,
    String args,
    int rate,
    String cdn,
  ) async {
    if (failedCdns.contains(cdn)) {
      throw Exception("cdn down");
    }
    return "https://$cdn.example.com/live.flv?expire=300&fcdn=ws";
  }

  @override
  Future<String> getMobilePlayUrl(String roomId, String args) async {
    return "https://mobile.example.com/live.flv?expire=300&fcdn=ws";
  }
}

LiveRoomDetail _detail() => LiveRoomDetail(
      roomId: "128489",
      title: "",
      cover: "",
      userName: "",
      userAvatar: "",
      online: 0,
      status: true,
      url: "",
    );

void main() {
  test("斗鱼单个 CDN 获取失败时继续使用其他线路", () async {
    final site = _FakeDouyuSite({"bad-cdn"});
    final quality = LivePlayQuality(
      quality: "原画",
      data: DouyuPlayData(0, ["bad-cdn", "hw-h5"]),
    );

    final result = await site.getPlayUrls(detail: _detail(), quality: quality);

    expect(result.urls, hasLength(1));
    expect(result.urls.single, contains("hw-h5"));
  });

  test("斗鱼所有 CDN 都失败时返回空列表", () async {
    final site = _FakeDouyuSite({"bad-cdn"});
    final quality = LivePlayQuality(
      quality: "原画",
      data: DouyuPlayData(0, ["bad-cdn"]),
    );

    final result = await site.getPlayUrls(detail: _detail(), quality: quality);

    expect(result.urls, isEmpty);
  });

  test("斗鱼无 Cookie 默认使用移动端线路", () async {
    final site = _FakeDouyuSite({});
    final quality = LivePlayQuality(
      quality: "默认",
      data: DouyuPlayData(-1, const [], useMobileRoute: true),
    );

    final result = await site.getPlayUrls(detail: _detail(), quality: quality);

    expect(result.urls, hasLength(1));
    expect(result.urls.single, contains("mobile.example.com"));
  });

  test("斗鱼 ws 线路 expire=300 时追加 expire=0", () {
    const url = "https://ws.example.com/live.flv?expire=300&fcdn=ws";
    expect(DouyuSite.normalizePlayUrl(url), "$url&expire=0");
  });

  test("斗鱼非 ws 线路保持原地址", () {
    const url = "https://hw.example.com/live.flv?expire=300&fcdn=hw";
    expect(DouyuSite.normalizePlayUrl(url), url);
  });
}
