import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../domain/ink_models.dart';
import 'digital_ink_service.dart';

enum PenStatus { preparing, ready, failed }

/// 쓴 글씨를 답으로 바꾸는 일. 연습·랭크전·시간제 화면이 함께 씁니다.
///
/// 답을 내는 방법이 손글씨뿐이라, 인식기가 준비되기 전에는 판을 시작하면 안 됩니다.
/// 화면은 [awaitReady]가 true를 돌려준 뒤에만 시계를 돌립니다.
class InkReader extends ChangeNotifier {
  InkReader({required this.onRead, required this.revision, DigitalInkService? service})
      : _service = service ?? DigitalInkService(),
        _ownsService = service == null;

  static const Duration _debounceDelay = Duration(milliseconds: 90);

  /// 획을 더 그을 시간을 준 뒤에만 "못 읽었다"고 말합니다.
  static const Duration _noticeDelay = Duration(milliseconds: 900);
  static const Duration _prepareTimeout = Duration(seconds: 60);

  /// 읽은 숫자. 못 읽었거나 획이 다 없어졌으면 빈 문자열입니다.
  final ValueChanged<String> onRead;

  /// 문제가 넘어가거나 지울 때마다 바뀌는 값. 앞 문제의 글씨가 늦게 읽혀도 버릴 수 있게
  /// 봅니다.
  final int Function() revision;

  final DigitalInkService _service;
  final bool _ownsService;

  PenStatus _status = PenStatus.preparing;
  bool _waiting = false;
  String? _notice;
  Future<bool>? _preparing;
  Timer? _debounce;
  Timer? _noticeTimer;
  int _token = 0;
  bool _disposed = false;

  bool get isReady => _status == PenStatus.ready;
  bool get hasFailed => _status == PenStatus.failed;

  /// 시작을 눌러 놓고 인식기를 기다리는 중인지.
  bool get isWaiting => _waiting;

  /// 글씨를 못 읽었을 때의 안내. 다시 쓰기 시작하면 사라집니다.
  String? get notice => _notice;

  /// 인식기를 준비합니다. 실패한 뒤에 다시 부르면 다시 받아 봅니다.
  Future<bool> prepare() {
    if (isReady) return Future<bool>.value(true);
    return _preparing ??= _prepare();
  }

  /// 시작 버튼에서 부릅니다. 준비가 끝날 때까지 [isWaiting]이 켜져 있습니다.
  Future<bool> awaitReady() async {
    if (isReady) return true;
    _waiting = true;
    notifyListeners();
    final ready = await prepare();
    _waiting = false;
    _notify();
    return ready;
  }

  Future<bool> _prepare() async {
    _status = PenStatus.preparing;
    try {
      await _service.ensureModelDownloaded().timeout(_prepareTimeout);
      _status = PenStatus.ready;
    } catch (_) {
      _status = PenStatus.failed;
    }
    _preparing = null;
    _notify();
    return isReady;
  }

  /// 획이 바뀔 때마다 부릅니다.
  void write(List<InkStrokeData> strokes, Size canvasSize) {
    _debounce?.cancel();
    _noticeTimer?.cancel();
    final token = ++_token;
    if (_notice != null) {
      _notice = null;
      notifyListeners();
    }
    if (strokes.isEmpty) {
      onRead('');
      return;
    }

    final startedAt = revision();
    bool isStale() => _disposed || token != _token || startedAt != revision();

    // 획마다 바로 부르면 플러그인 채널이 밀리므로 마지막 입력만 넘깁니다.
    _debounce = Timer(_debounceDelay, () async {
      var text = '';
      try {
        final preview = await _service.recognize(
          strokes,
          writingAreaWidth: canvasSize.width,
          writingAreaHeight: canvasSize.height,
        );
        text = preview?.text ?? '';
      } catch (_) {
        // 못 읽은 것과 똑같이 다룹니다. 다시 쓰면 다시 읽습니다.
      }
      if (isStale()) return;
      onRead(text);
      if (text.isNotEmpty) return;
      _noticeTimer = Timer(_noticeDelay, () {
        if (isStale()) return;
        _notice = '못 읽었어요.\n지우고 크게 써 주세요';
        notifyListeners();
      });
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _noticeTimer?.cancel();
    if (_ownsService) unawaited(_service.dispose());
    super.dispose();
  }
}
