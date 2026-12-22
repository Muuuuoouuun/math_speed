/// 인식 후보에서 숫자로 읽을 수 있는 첫 후보를 고릅니다. 없으면 빈 문자열입니다.
///
/// 이 앱에서 쓰는 답은 언제나 숫자인데, 인식기는 글자도 함께 알아봅니다. 그래서 "1"이
/// "l"이나 "ㅣ"로 먼저 올라오곤 합니다. 그대로 채점에 넘기면 숫자가 아니라고 버려져서
/// 맞게 쓴 답이 빈 답이 되므로, 채점 전에 여기서 숫자로 바꿉니다.
///
/// 후보 순서는 인식기의 판단을 따릅니다. 정답과 맞는 후보를 골라내지는 않습니다.
String readDigits(Iterable<String> candidates) {
  for (final candidate in candidates) {
    final reading = _asDigits(candidate);
    if (reading != null) return reading;
  }
  return '';
}

const Map<String, String> _lookalikes = <String, String>{
  'O': '0', 'o': '0', 'D': '0', 'Q': '0', 'ㅇ': '0', '○': '0', '〇': '0', //
  'l': '1', 'I': '1', 'i': '1', '|': '1', '/': '1', '!': '1', 'ㅣ': '1', //
  'Z': '2', 'z': '2', 'ㄹ': '2', //
  'S': '5', 's': '5', //
  'b': '6', 'G': '6', //
  'ㄱ': '7', //
  'B': '8', //
  'g': '9', 'q': '9', //
};

/// 글자 전부가 숫자로 읽힐 때만 값을 돌려줍니다. 일부만 숫자인 후보를 살리면
/// 쓰지 않은 답을 낸 것이 됩니다.
String? _asDigits(String text) {
  final compact = text.replaceAll(RegExp(r'[\s.,]'), '');
  final negative = compact.startsWith(RegExp('[-−–]'));
  final body = negative ? compact.substring(1) : compact;
  if (body.isEmpty) return null;

  final digits = StringBuffer();
  for (final char in body.split('')) {
    final digit = _lookalikes[char] ?? char;
    if (!RegExp(r'^[0-9]$').hasMatch(digit)) return null;
    digits.write(digit);
  }
  return '${negative ? '-' : ''}$digits';
}
