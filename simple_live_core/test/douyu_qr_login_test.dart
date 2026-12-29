import 'package:dio/dio.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:test/test.dart';

void main() {
  test('Douyu QR login polls and builds cookie', () async {
    var pollCount = 0;
    String? callback;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.path == '/scan/generateCode') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'error': 0,
                  'data': {
                    'expire': 300,
                    'code': 'abc123',
                    'url':
                        'https://m.douyu.com/topic/scan-login-middle-page?scan_code=abc123',
                  },
                },
              ),
            );
            return;
          }
          if (options.uri.path == '/japi/scan/auth') {
            pollCount++;
            if (pollCount == 1) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'error': -2},
                ),
              );
              return;
            }
            if (pollCount == 2) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'error': 1},
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'set-cookie': [
                    'LTP0=longtoken; Path=/; Domain=.douyu.com',
                    'acf_jwt_token=jwt; Path=/',
                    'dy_did=did; Path=/',
                  ],
                }),
                data: {
                  'error': 0,
                  'data': {
                    'url': 'https://www.douyu.com/api/passport/login?code=ticket',
                  },
                },
              ),
            );
            return;
          }
          if (options.uri.path == '/api/passport/login') {
            if (options.uri.queryParameters['code'] == 'ticket') {
              callback = options.uri.queryParameters['callback'];
              expect(options.responseType, ResponseType.plain);
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 302,
                  headers: Headers.fromMap({
                    'location': ['/api/passport/login?code=next'],
                    'set-cookie': ['acf_auth=auth; Path=/'],
                  }),
                  data: '',
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'set-cookie': [
                    'acf_uid=42; Path=/',
                    'Hm_lvt=drop; Path=/',
                  ],
                }),
                data: 'appClient_json_callback({"error":0});',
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
    final login = DouyuQrLogin(dio: dio);
    final info = await login.generate();
    expect(info.url, contains('scan_code=abc123'));
    expect((await login.poll()).status, DouyuQrPollStatus.waiting);
    expect((await login.poll()).status, DouyuQrPollStatus.scanned);
    final result = await login.poll();
    expect(result.status, DouyuQrPollStatus.confirmed);
    expect(callback, 'appClient_json_callback');
    expect(result.cookie, contains('acf_jwt_token=jwt'));
    expect(result.cookie, contains('acf_auth=auth'));
    expect(result.cookie, contains('acf_uid=42'));
    expect(result.cookie, contains('dy_did=did'));
    expect(result.cookie, contains('LTP0=longtoken'));
    expect(result.cookie, isNot(contains('Hm_lvt')));
  });

  test('Douyu QR login reports expired', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.path == '/scan/generateCode') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'error': 0,
                  'data': {'expire': 300, 'code': 'abc123'},
                },
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'error': -1},
            ),
          );
        },
      ),
    );
    final login = DouyuQrLogin(dio: dio);
    await login.generate();
    expect((await login.poll()).status, DouyuQrPollStatus.expired);
    expect((await login.poll()).status, DouyuQrPollStatus.expired);
  });
}
