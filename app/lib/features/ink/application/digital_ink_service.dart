import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart';

import '../domain/digit_reading.dart';
import '../domain/ink_models.dart';

class RecognitionPreview {
  const RecognitionPreview({required this.text});

  final String text;
}

class DigitalInkService {
  DigitalInkService({
    String languageCode = 'ko',
  })  : _languageCode = languageCode,
        _modelManager = DigitalInkRecognizerModelManager();

  final String _languageCode;
  final DigitalInkRecognizerModelManager _modelManager;
  DigitalInkRecognizer? _recognizer;

  Future<void> ensureModelDownloaded() async {
    // ModelManager는 모델 객체가 아니라 BCP 47 언어 태그 문자열을 받습니다.
    final isDownloaded = await _modelManager.isModelDownloaded(_languageCode);
    if (!isDownloaded) {
      // 기본값은 Wi-Fi 전용이라, 모바일 데이터에서는 실패도 없이 끝없이 기다립니다.
      // 답을 쓰려면 꼭 필요한 파일이니 어떤 연결에서든 받습니다.
      final downloaded = await _modelManager.downloadModel(
        _languageCode,
        isWifiRequired: false,
      );
      if (!downloaded) throw StateError('손글씨 모델을 받지 못했어요.');
    }
    _recognizer ??= DigitalInkRecognizer(languageCode: _languageCode);
  }

  /// 쓴 숫자를 읽습니다. 숫자로 읽을 수 있는 후보가 없으면 null입니다.
  Future<RecognitionPreview?> recognize(
    List<InkStrokeData> strokes, {
    double writingAreaWidth = 320,
    double writingAreaHeight = 180,
  }) async {
    if (strokes.isEmpty) {
      return null;
    }

    _recognizer ??= DigitalInkRecognizer(languageCode: _languageCode);

    final ink = Ink()
      ..strokes = strokes
          .map(
            (strokeData) => Stroke()
              ..points = strokeData.points
                  .map(
                    (point) => StrokePoint(
                      x: point.x,
                      y: point.y,
                      t: point.t,
                    ),
                  )
                  .toList(growable: false),
          )
          .toList(growable: false);

    final context = DigitalInkRecognitionContext(
      writingArea: WritingArea(
        width: writingAreaWidth,
        height: writingAreaHeight,
      ),
    );

    final candidates = await _recognizer!.recognize(ink, context: context);
    final digits = readDigits(candidates.map((candidate) => candidate.text));
    return digits.isEmpty ? null : RecognitionPreview(text: digits);
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}
