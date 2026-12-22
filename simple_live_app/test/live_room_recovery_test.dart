import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/live_room/live_room_controller.dart';
import 'package:simple_live_core/simple_live_core.dart';

class _FakeLiveSite extends LiveSite {
  _FakeLiveSite({required this.live, this.throwStatus = false});

  bool live;
  bool throwStatus;
  int statusCalls = 0;
  int detailCalls = 0;

  @override
  Future<bool> getLiveStatus({required String roomId}) async {
    statusCalls++;
    if (throwStatus) {
      throw Exception('network error');
    }
    return live;
  }

  @override
  Future<LiveRoomDetail> getRoomDetail({required String roomId}) async {
    detailCalls++;
    return LiveRoomDetail(
      roomId: roomId,
      title: 'test',
      cover: '',
      userName: 'test',
      userAvatar: '',
      online: 1,
      status: live,
      url: 'https://example.com/$roomId',
    );
  }
}

class _TestController extends LiveRoomController {
  _TestController({
    required super.pSite,
    required super.pRoomId,
    required this.onRefresh,
  });

  final Future<bool> Function() onRefresh;
  int refreshCalls = 0;
  int? lastPreferredLineIndex;

  @override
  Future<bool> getPlayQualites({int? preferredLineIndex}) async {
    refreshCalls++;
    lastPreferredLineIndex = preferredLineIndex;
    return onRefresh();
  }
}

Site _site(LiveSite liveSite) =>
    Site(id: 'douyu', name: 'douyu', logo: '', liveSite: liveSite);

void main() {
  test('live room refreshes expired stream instead of marking offline',
      () async {
    final liveSite = _FakeLiveSite(live: true);
    var refresh = 0;
    final controller = _TestController(
      pSite: _site(liveSite),
      pRoomId: '128489',
      onRefresh: () async => ++refresh >= 2,
    )..liveStatus.value = true;

    await controller.recoverPlayback(initialDelay: Duration.zero);

    expect(controller.liveStatus.value, isTrue);
    expect(liveSite.statusCalls, 2);
    expect(liveSite.detailCalls, 2);
    expect(controller.refreshCalls, 2);
  });

  test('stalled playback recovery rotates to next CDN line', () async {
    final liveSite = _FakeLiveSite(live: true);
    final controller = _TestController(
      pSite: _site(liveSite),
      pRoomId: '128489',
      onRefresh: () async => true,
    )
      ..liveStatus.value = true
      ..playUrls.value = ['https://cdn-a', 'https://cdn-b', 'https://cdn-c']
      ..currentLineIndex = 0;

    await controller.recoverPlayback(initialDelay: Duration.zero);

    expect(controller.lastPreferredLineIndex, 1);
  });

  test('offline room is marked offline without refreshing stream', () async {
    final liveSite = _FakeLiveSite(live: false);
    final controller = _TestController(
      pSite: _site(liveSite),
      pRoomId: '128489',
      onRefresh: () async => true,
    )..liveStatus.value = true;

    await controller.recoverPlayback(initialDelay: Duration.zero);

    expect(controller.liveStatus.value, isFalse);
    expect(controller.refreshCalls, 0);
  });

  test('recorded replay is marked offline without refresh', () async {
    final liveSite = _FakeLiveSite(live: false);
    final controller = _TestController(
      pSite: _site(liveSite),
      pRoomId: '128489',
      onRefresh: () async => true,
    )
      ..liveStatus.value = true
      ..detail.value = LiveRoomDetail(
        roomId: '128489',
        title: 'replay',
        cover: '',
        userName: 'test',
        userAvatar: '',
        online: 1,
        status: false,
        isRecord: true,
        url: 'https://example.com/128489',
      );

    await controller.recoverPlayback(initialDelay: Duration.zero);

    expect(controller.liveStatus.value, isFalse);
    expect(liveSite.statusCalls, 0);
    expect(controller.refreshCalls, 0);
  });

  test('status request failure is treated as live, not offline', () async {
    final liveSite = _FakeLiveSite(live: true, throwStatus: true);
    final controller = _TestController(
      pSite: _site(liveSite),
      pRoomId: '128489',
      onRefresh: () async => true,
    )..liveStatus.value = true;

    await controller.recoverPlayback(initialDelay: Duration.zero);

    expect(controller.liveStatus.value, isTrue);
    expect(controller.refreshCalls, 1);
  });
}
