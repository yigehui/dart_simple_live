import 'package:dio/dio.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:test/test.dart';

void main() {
  test('Douyu cookie refresh follows safeAuth redirects and verifies', () async {
    String? safeAuthCookie;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.path == '/lapi/passport/iframe/safeAuth') {
            safeAuthCookie = options.headers['cookie']?.toString();
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 302,
                headers: Headers.fromMap({
                  'location': ['/api/passport/login?code=refresh1'],
                  'set-cookie': ['acf_uid=42; Path=/'],
                }),
                data: '',
              ),
            );
            return;
          }
          if (options.uri.path == '/api/passport/login' &&
              options.uri.queryParameters['code'] == 'refresh1') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'set-cookie': [
                    'acf_auth=newauth; Path=/',
                    'acf_stk=newstk; Path=/',
                    'acf_ltkid=newltkid; Path=/',
                    'acf_username=newname; Path=/',
                    'acf_biz=newbiz; Path=/',
                    'acf_ct=newct; Path=/',
                  ],
                }),
                data: 'cb({"error":0});',
              ),
            );
            return;
          }
          if (options.uri.path ==
              '/wgapi/livenc/liveweb/follow/top3') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'error': 0, 'data': {'room_list': []}},
              ),
            );
            return;
          }
          handler.reject(
            DioException(
              requestOptions: options,
              message: 'unexpected ${options.uri}',
            ),
          );
        },
      ),
    );
    final refresher = DouyuCookieRefresher(dio: dio);
    final result = await refresher.refresh(
      'dy_did=did; LTP0=longtoken; acf_uid=1; acf_auth=old; '
      'acf_stk=old; acf_ltkid=old; acf_username=old; acf_biz=old; '
      'acf_ct=old; acf_jwt_token=oldjwt',
    );
    expect(safeAuthCookie, 'dy_did=did; LTP0=longtoken');
    expect(result, isNotNull);
    expect(result!.cookie, contains('acf_uid=42'));
    expect(result.cookie, contains('acf_auth=newauth'));
    expect(result.cookie, contains('acf_stk=newstk'));
    expect(result.cookie, contains('acf_ltkid=newltkid'));
    expect(result.cookie, contains('acf_username=newname'));
    expect(result.cookie, contains('acf_biz=newbiz'));
    expect(result.cookie, contains('acf_ct=newct'));
    expect(result.cookie, contains('LTP0=longtoken'));
    expect(result.cookie, contains('dy_did=did'));
  });

  test('Douyu cookie refresh returns null without LTP0', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              message: 'network should not be called',
            ),
          );
        },
      ),
    );
    final refresher = DouyuCookieRefresher(dio: dio);
    final result = await refresher.refresh('acf_uid=1; acf_auth=old');
    expect(result, isNull);
  });
}
