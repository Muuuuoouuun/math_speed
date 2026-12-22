import 'package:brain_math/features/ink/domain/digit_reading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('글자로 읽힌 숫자를 숫자로 바꾼다', () {
    expect(readDigits(<String>['l']), '1');
    expect(readDigits(<String>['ㅣ']), '1');
    expect(readDigits(<String>['lO']), '10');
    expect(readDigits(<String>['S7']), '57');
    expect(readDigits(<String>['ㄱ']), '7');
  });

  test('띄어쓰기와 점, 쉼표는 무시한다', () {
    expect(readDigits(<String>['1 2']), '12');
    expect(readDigits(<String>['1,234.']), '1234');
  });

  test('숫자가 아닌 후보는 건너뛰고 다음 후보를 본다', () {
    expect(readDigits(<String>['가', '나', '14']), '14');
    // 일부만 숫자인 후보를 "1"로 줄이지 않습니다.
    expect(readDigits(<String>['1가', '19']), '19');
  });

  test('인식기가 앞에 둔 후보를 따른다', () {
    expect(readDigits(<String>['l2', '72', '12']), '12');
  });

  test('음수 부호는 맨 앞에서만 인정한다', () {
    expect(readDigits(<String>['-3']), '-3');
    expect(readDigits(<String>['−3']), '-3');
    expect(readDigits(<String>['3-']), '');
  });

  test('숫자가 없으면 빈 문자열', () {
    expect(readDigits(const <String>[]), '');
    expect(readDigits(<String>['가', '-', '']), '');
  });
}
