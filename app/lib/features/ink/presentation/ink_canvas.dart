import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/ink_models.dart';

/// 손글씨를 받는 투명한 칸. 어두운 무대 위에 빛나는 하얀 글씨로 씁니다.
///
/// 손가락이 닿는 순간 입력을 독점합니다. 스크롤에 양보하면 "1" 같은 세로획이
/// 글씨가 아니라 화면 스크롤로 처리되고, 획 앞부분도 잘립니다.
///
/// 획은 중간점을 지나는 2차 베지에로 이어 붙여 각지지 않게 만들고,
/// 같은 경로를 넓고 옅게 한 번 더 겹쳐 빛이 번지게 합니다.
class InkCanvas extends StatefulWidget {
  const InkCanvas({
    required this.clearRevision,
    required this.onInkChanged,
    this.undoRevision = 0,
    this.hint = '여기에 답을 써 보세요',
    super.key,
  });

  /// 값이 바뀌면 모든 획을 지웁니다.
  final int clearRevision;

  /// 값이 바뀌면 마지막 획 하나만 지웁니다.
  final int undoRevision;

  /// 획 목록과 함께 캔버스 크기를 넘깁니다. 인식기는 필기 영역 크기를 알아야
  /// 글자 비율을 제대로 잡습니다.
  final void Function(List<InkStrokeData> strokes, Size canvasSize) onInkChanged;

  /// 아무것도 쓰지 않았을 때의 안내. 비우면 그리지 않습니다.
  final String hint;

  @override
  State<InkCanvas> createState() => _InkCanvasState();
}

class _InkCanvasState extends State<InkCanvas> {
  final List<InkStrokeData> _strokes = <InkStrokeData>[];
  List<InkPointData> _activePoints = <InkPointData>[];

  /// 지금 쓰고 있는 손가락. 둘째 손가락이나 손바닥은 무시합니다.
  int? _activePointer;

  /// 획 목록은 제자리에서 바뀌기 때문에 리스트 비교만으로는 다시 그릴 시점을
  /// 알 수 없습니다. 변경할 때마다 올리는 이 값으로 판단합니다.
  int _revision = 0;

  @override
  void didUpdateWidget(covariant InkCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.clearRevision != widget.clearRevision) {
      _strokes.clear();
      _activePoints = <InkPointData>[];
      _activePointer = null;
      _revision++;
      return;
    }

    if (oldWidget.undoRevision != widget.undoRevision && _strokes.isNotEmpty) {
      _strokes.removeLast();
      _activePoints = <InkPointData>[];
      _revision++;
      // 빌드 중에 부모 상태를 건드리지 않도록 프레임이 끝난 뒤에 알립니다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onInkChanged(List<InkStrokeData>.unmodifiable(_strokes), _canvasSize());
      });
    }
  }

  Size _canvasSize() {
    final box = context.findRenderObject() as RenderBox?;
    return box?.size ?? Size.zero;
  }

  void _beginStroke(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _activePoints = <InkPointData>[_pointAt(event.localPosition)];
    setState(() => _revision++);
  }

  void _appendPoint(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    _activePoints.add(_pointAt(event.localPosition));
    setState(() => _revision++);
  }

  InkPointData _pointAt(Offset position) => InkPointData(
        x: position.dx,
        y: position.dy,
        t: DateTime.now().millisecondsSinceEpoch,
      );

  void _endStroke(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    if (_activePoints.length < 2) {
      _activePoints = <InkPointData>[];
      setState(() => _revision++);
      return;
    }

    _strokes.add(InkStrokeData(points: List<InkPointData>.unmodifiable(_activePoints)));
    _activePoints = <InkPointData>[];
    _revision++;
    widget.onInkChanged(List<InkStrokeData>.unmodifiable(_strokes), _canvasSize());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final previewStroke = _activePoints.length > 1 ? InkStrokeData(points: _activePoints) : null;
    final isEmpty = _strokes.isEmpty && previewStroke == null;

    return RawGestureDetector(
      gestures: <Type, GestureRecognizerFactory>{
        EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _beginStroke,
        onPointerMove: _appendPoint,
        onPointerUp: _endStroke,
        onPointerCancel: _endStroke,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _InkPainter(
              revision: _revision,
              strokes: _strokes,
              previewStroke: previewStroke,
              hint: isEmpty ? widget.hint : null,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  const _InkPainter({
    required this.revision,
    required this.strokes,
    required this.previewStroke,
    required this.hint,
  });

  final int revision;
  final List<InkStrokeData> strokes;
  final InkStrokeData? previewStroke;
  final String? hint;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    _paintHint(canvas, size);

    // Optimization: 입력 지연이 바로 체감되므로 획 목록만 다시 그리고,
    // 빛 번짐은 같은 경로를 한 번 더 옅게 겹치는 방식으로 싸게 처리합니다.
    for (final stroke in strokes) {
      _drawStroke(canvas, stroke);
    }
    final preview = previewStroke;
    if (preview != null) {
      _drawStroke(canvas, preview);
    }

    canvas.restore();
  }

  void _paintHint(Canvas canvas, Size size) {
    final text = hint;
    if (text == null || text.isEmpty) return;

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.7),
          fontFamily: kDisplayFont,
          fontFamilyFallback: kDisplayFallback,
          fontSize: 20,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 40);

    painter.paint(
      canvas,
      Offset((size.width - painter.width) / 2, size.height * 0.84 - painter.height / 2),
    );
  }

  void _drawStroke(Canvas canvas, InkStrokeData stroke) {
    final points = stroke.points;
    if (points.length < 2) return;

    final path = _smoothPath(points);

    // 번지는 빛 → 하얀 본선 순서로 겹칩니다.
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x66C3A6FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  Path _smoothPath(List<InkPointData> points) {
    final path = Path()..moveTo(points.first.x, points.first.y);
    if (points.length == 2) {
      path.lineTo(points[1].x, points[1].y);
      return path;
    }

    for (var i = 1; i < points.length - 1; i++) {
      final current = points[i];
      final next = points[i + 1];
      path.quadraticBezierTo(
        current.x,
        current.y,
        (current.x + next.x) / 2,
        (current.y + next.y) / 2,
      );
    }
    path.lineTo(points.last.x, points.last.y);
    return path;
  }

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) {
    return oldDelegate.revision != revision ||
        oldDelegate.previewStroke != previewStroke ||
        oldDelegate.hint != hint;
  }
}
