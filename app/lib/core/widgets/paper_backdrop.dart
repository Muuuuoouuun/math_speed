import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// 화면 전체에 깔리는 배경.
///
/// 글씨와 숫자가 먼저 보이도록 무늬 없이, 아래로 갈수록 아주 살짝 진해지는
/// 라벤더 한 장만 깝니다.
class PaperBackdrop extends StatelessWidget {
  const PaperBackdrop({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[AppPalette.paper, AppPalette.paper, AppPalette.paperDeep],
          stops: <double>[0, 0.6, 1],
        ),
      ),
      child: SizedBox.expand(child: child),
    );
  }
}
