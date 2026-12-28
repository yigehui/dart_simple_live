import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils.dart';

enum SignalRConnectionState {
  connecting,
  connected,
  disconnected,
}

class SignalRService {
  static const String kUrl = "wss://june6699.top/sync";

  SignalRConnectionState state = SignalRConnectionState.connecting;

  final _stateStreamController =
      StreamController<SignalRConnectionState>.broadcast();
  Stream<SignalRConnectionState> get stateStream =>
      _stateStreamController.stream;

  final _onFavoriteStreamController =
      StreamController<(bool, String)>.broadcast();
  Stream<(bool, String)> get onFavoriteStream =>
      _onFavoriteStreamController.stream;

  final _onHistoryStreamController =
      StreamController<(bool, String)>.broadcast();
  Stream<(bool, String)> get onHistoryStream =>
      _onHistoryStreamController.stream;

  final _onShieldWordStreamController =
      StreamController<(bool, String)>.broadcast();
  Stream<(bool, String)> get onShieldWordStream =>
      _onShieldWordStreamController.stream;

  final _onBiliAccountStreamController =
      StreamController<(bool, String)>.broadcast();
  Stream<(bool, String)> get onBiliAccountStream =>
      _onBiliAccountStreamController.stream;

  final _onRoomDestroyedStreamController = StreamController<String>.broadcast();
  Stream<String> get onRoomDestroyedStream =>
      _onRoomDestroyedStreamController.stream;

  final _onRoomUserUpdatedStreamController =
      StreamController<List<RoomUser>>.broadcast();
  Stream<List<RoomUser>> get onRoomUserUpdatedStream =>
      _onRoomUserUpdatedStreamController.stream;

  WebSocket? _socket;
  Timer? _heartbeatTimer;
  int _requestCounter = 0;
  String? _connectionId;
  String? get connectionId => _connectionId;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};

  Future<void> connect() async {
    await _socket?.close();
    _socket = null;
    state = SignalRConnectionState.connecting;
    _stateStreamController.add(state);
    try {
      final socket =
          await WebSocket.connect(kUrl).timeout(const Duration(seconds: 10));
      _socket = socket;
      socket.listen(
        _handleMessage,
        onDone: () {
          if (identical(_socket, socket)) {
            _handleClosed();
          }
        },
        onError: (_) {
          if (identical(_socket, socket)) {
            _handleClosed();
          }
        },
      );
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        _sendRaw({
          'type': 'ping',
          'requestId': _nextRequestId(),
        });
      });
      state = SignalRConnectionState.connected;
      _stateStreamController.add(state);
    } catch (e) {
      _socket = null;
      state = SignalRConnectionState.disconnected;
      _stateStreamController.add(state);
      rethrow;
    }
  }

  void _handleClosed() {
    _socket = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _connectionId = null;
    state = SignalRConnectionState.disconnected;
    _stateStreamController.add(state);
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete({'type': 'error', 'message': '连接已断开'});
      }
    }
    _pending.clear();
  }

  void _handleMessage(dynamic event) {
    if (event is! String) return;
    Map<String, dynamic> data;
    try {
      data = json.decode(event) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = data['type']?.toString() ?? '';
    switch (type) {
      case 'roomCreated':
      case 'roomJoined':
      case 'ack':
      case 'error':
        final requestId = data['requestId']?.toString();
        if (requestId != null) {
          final completer = _pending.remove(requestId);
          if (completer != null && !completer.isCompleted) {
            completer.complete(data);
          }
        }
        if (type == 'roomCreated' || type == 'roomJoined') {
          final user = data['user'];
          if (user is Map) {
            _connectionId = user['connectionId']?.toString();
          }
        }
        break;
      case 'favoriteReceived':
        _emitPayload(_onFavoriteStreamController, data);
        break;
      case 'historyReceived':
        _emitPayload(_onHistoryStreamController, data);
        break;
      case 'shieldWordReceived':
        _emitPayload(_onShieldWordStreamController, data);
        break;
      case 'biliAccountReceived':
        _emitPayload(_onBiliAccountStreamController, data);
        break;
      case 'roomDestroyed':
        _onRoomDestroyedStreamController.add(
          data['reason']?.toString() ?? data['roomId']?.toString() ?? '',
        );
        _connectionId = null;
        state = SignalRConnectionState.disconnected;
        _stateStreamController.add(state);
        break;
      case 'userUpdated':
        final users = data['users'];
        if (users is List) {
          final list =
              users.map((e) => RoomUser.fromObject(e)).toList();
          _onRoomUserUpdatedStreamController.add(list);
        }
        break;
      case 'pong':
        break;
    }
  }

  void _emitPayload(
    StreamController<(bool, String)> controller,
    Map<String, dynamic> data,
  ) {
    final payload = data['payload'];
    if (payload is Map) {
      final overlay = payload['overlay'] == true;
      final content = payload['content']?.toString() ?? '';
      controller.add((overlay, content));
    }
  }

  String _nextRequestId() {
    _requestCounter++;
    return '${DateTime.now().microsecondsSinceEpoch}-$_requestCounter';
  }

  Future<Map<String, dynamic>> _request(Map<String, dynamic> message) async {
    if (state != SignalRConnectionState.connected) {
      throw Exception('not connected');
    }
    final requestId = _nextRequestId();
    final completer = Completer<Map<String, dynamic>>();
    _pending[requestId] = completer;
    message['requestId'] = requestId;
    try {
      _sendRaw(message);
      return await completer.future.timeout(const Duration(seconds: 10));
    } finally {
      _pending.remove(requestId);
    }
  }

  void _sendRaw(Map<String, dynamic> message) {
    final socket = _socket;
    if (socket == null) {
      throw Exception('not connected');
    }
    socket.add(json.encode(message));
  }

  Future<void> disconnect() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final socket = _socket;
    _socket = null;
    _connectionId = null;
    await socket?.close();
    state = SignalRConnectionState.disconnected;
    _stateStreamController.add(state);
  }

  Future<Resp<String>> createRoom() async {
    final data = await _request({
      'type': 'createRoom',
      'payload': {
        'app': 'Simple Live',
        'platform': Platform.operatingSystem,
        'version': Utils.packageInfo.version,
      },
    });
    if (data['type'] == 'error') {
      return Resp<String>(
        false,
        data['message']?.toString() ?? 'create room failed',
        null,
      );
    }
    return Resp<String>(true, '', data['roomId']?.toString() ?? '');
  }

  Future<Resp> joinRoom(String roomId) async {
    final data = await _request({
      'type': 'joinRoom',
      'roomId': roomId,
      'payload': {
        'app': 'Simple Live',
        'platform': Platform.operatingSystem,
        'version': Utils.packageInfo.version,
      },
    });
    if (data['type'] == 'error') {
      return Resp(false, data['message']?.toString() ?? 'join room failed', null);
    }
    return Resp(true, '', data['roomId']?.toString() ?? roomId);
  }

  Future<Resp> sendContent({
    required String roomName,
    required String action,
    required bool overlay,
    required String content,
  }) async {
    final actionName = action.isEmpty
        ? action
        : action[0].toLowerCase() + action.substring(1);
    final data = await _request({
      'type': actionName,
      'roomId': roomName,
      'payload': {
        'overlay': overlay,
        'content': content,
      },
    });
    if (data['type'] == 'error') {
      return Resp(false, data['message']?.toString() ?? 'send failed', null);
    }
    return Resp(true, '', data);
  }

  void dispose() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final socket = _socket;
    _socket = null;
    socket?.close();
    _stateStreamController.close();
    _onFavoriteStreamController.close();
    _onHistoryStreamController.close();
    _onShieldWordStreamController.close();
    _onBiliAccountStreamController.close();
    _onRoomDestroyedStreamController.close();
    _onRoomUserUpdatedStreamController.close();
  }
}

class Resp<T> {
  final bool isSuccess;
  final String message;
  final T? data;
  Resp(this.isSuccess, this.message, this.data);

  factory Resp.fromJson(Map<String, dynamic> json) {
    return Resp(
      json['isSuccess'],
      json['message'] ?? "",
      json['data'],
    );
  }

  factory Resp.fromObject(Object? obj) {
    if (obj is Map<String, dynamic>) {
      return Resp.fromJson(obj);
    }
    return Resp(false, "unknown", null);
  }
}

class RoomUser {
  final String connectionId;
  final String shortId;
  final String platform;
  final String version;
  final String app;
  final bool? isCreator;

  RoomUser({
    required this.connectionId,
    required this.shortId,
    required this.platform,
    required this.version,
    required this.app,
    this.isCreator = false,
  });

  factory RoomUser.fromJson(Map<String, dynamic> json) {
    return RoomUser(
      connectionId: json['connectionId'],
      shortId: json['shortId'],
      platform: json['platform'],
      version: json['version'],
      app: json['app'],
      isCreator: json['isCreator'],
    );
  }

  factory RoomUser.fromObject(Object? obj) {
    if (obj is Map<String, dynamic>) {
      return RoomUser.fromJson(obj);
    }
    return RoomUser(
      connectionId: "",
      shortId: "",
      platform: "",
      version: "",
      app: "",
    );
  }
}
