import 'package:brain_math/features/ink/domain/ink_models.dart';
import 'package:brain_math/features/ink/presentation/ink_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('스크롤되는 화면 안에서도 세로획이 글씨로 남는다', (tester) async {
    var strokes = const <InkStrokeData>[];
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      home: ListView(
        controller: scroll,
        children: <Widget>[
          SizedBox(
            height: 300,
            child: InkCanvas(clearRevision: 0, onInkChanged: (value, _) => strokes = value),
          ),
          const SizedBox(height: 1200),
        ],
      ),
    ));

    // 숫자 1을 아래에서 위로 긋습니다. 손가락처럼 조금씩 움직입니다.
    final gesture = await tester.startGesture(const Offset(200, 240));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    await tester.pump();

    expect(scroll.offset, 0);
    expect(strokes, hasLength(1));
    // 획의 첫 점이 손가락이 닿은 자리여야 합니다. 앞부분이 잘리면 인식률이 떨어집니다.
    expect(strokes.single.points.first.y, closeTo(240, 1));
    expect(strokes.single.points.last.y, closeTo(80, 1));
  });
}
