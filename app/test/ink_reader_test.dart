import 'dart:async';
import 'dart:ui';

import 'package:brain_math/features/ink/application/digital_ink_service.dart';
import 'package:brain_math/features/ink/application/ink_reader.dart';
import 'package:brain_math/features/ink/domain/ink_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ink.dart';

const Size _size = Size(300, 300);
const List<InkStrokeData> _stroke = <InkStrokeData>[
  InkStrokeData(points: <InkPointData>[InkPointData(x: 1, y: 1, t: 0)]),
];

/// 부를 때마다 결과를 직접 끝낼 수 있는 인식기.
class _SlowInk extends FakeInk {
  final List<Completer<RecognitionPreview?>> calls = <Completer<RecognitionPreview?>>[];

  @override
  Future<RecognitionPreview?> recognize(
    List<InkStrokeData> strokes, {
    double writingAreaWidth = 320,
    double writingAreaHeight = 180,
  }) {
    calls.add(Completer<RecognitionPreview?>());
    return calls.last.future;
  }
}

void main() {
  testWidgets('늦게 읽힌 앞 문제의 글씨는 버린다', (tester) async {
    final ink = _SlowInk();
    final read = <String>[];
    var revision = 0;
    final reader = InkReader(service: ink, onRead: read.add, revision: () => revision);

    reader.write(_stroke, _size);
    await tester.pump(const Duration(milliseconds: 100));
    revision++;
    ink.calls.single.complete(const RecognitionPreview(text: '7'));
    await tester.pump();
    expect(read, isEmpty);

    reader.dispose();
  });

  testWidgets('획을 더 그으면 먼저 부른 결과가 나중에 와도 덮어쓰지 않는다', (tester) async {
    final ink = _SlowInk();
    final read = <String>[];
    final reader = InkReader(service: ink, onRead: read.add, revision: () => 0);

    reader.write(_stroke, _size);
    await tester.pump(const Duration(milliseconds: 100));
    reader.write(_stroke, _size);
    await tester.pump(const Duration(milliseconds: 100));
    ink.calls[1].complete(const RecognitionPreview(text: '12'));
    await tester.pump();
    ink.calls[0].complete(const RecognitionPreview(text: '1'));
    await tester.pump();
    expect(read, <String>['12']);

    reader.dispose();
  });

  testWidgets('준비에 실패해도 다시 부르면 준비된다', (tester) async {
    final ink = FakeInk(missing: true);
    final reader = InkReader(service: ink, onRead: (_) {}, revision: () => 0);

    expect(await reader.prepare(), isFalse);
    expect(reader.hasFailed, isTrue);
    ink.missing = false;
    expect(await reader.prepare(), isTrue);
    expect(reader.isReady, isTrue);

    reader.dispose();
  });
}
