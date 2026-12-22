import 'dart:async';

import 'package:brain_math/features/ink/application/digital_ink_service.dart';
import 'package:brain_math/features/ink/domain/ink_models.dart';
import 'package:brain_math/features/ink/presentation/ink_canvas.dart';
import 'package:flutter_test/flutter_test.dart';

/// 정해 둔 글자를 읽어 주는 인식기. [text]가 비어 있으면 못 읽은 것입니다.
class FakeInk implements DigitalInkService {
  FakeInk({this.text = '', this.gate, this.missing = false});

  String text;

  /// 있으면 이 값이 끝날 때까지 모델 준비가 멈춰 있습니다.
  Completer<void>? gate;

  /// 모델을 받지 못하는 상태.
  bool missing;

  @override
  Future<void> ensureModelDownloaded() async {
    await gate?.future;
    if (missing) throw StateError('모델 없음');
  }

  @override
  Future<RecognitionPreview?> recognize(
    List<InkStrokeData> strokes, {
    double writingAreaWidth = 320,
    double writingAreaHeight = 180,
  }) async =>
      text.isEmpty ? null : RecognitionPreview(text: text);

  @override
  Future<void> dispose() async {}
}

/// 무대에 획 하나를 긋고, [ink]가 그 글씨를 [value]로 읽게 합니다.
Future<void> writeAnswer(WidgetTester tester, FakeInk ink, String value) async {
  ink.text = value;
  final gesture = await tester.startGesture(tester.getCenter(find.byType(InkCanvas)));
  for (var i = 0; i < 6; i++) {
    await gesture.moveBy(const Offset(0, 8));
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}
