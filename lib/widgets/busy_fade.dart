import 'package:flutter/material.dart';

/// Lớp phủ "Đang xử lý" hiện/ẩn mờ dần thay vì bật tắt đột ngột,
/// và chặn chạm trong lúc hiển thị.
class BusyFade extends StatelessWidget {
  final bool visible;
  final Widget child;

  const BusyFade({
    super.key,
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          child: visible ? child : const SizedBox.shrink(),
        ),
      ),
    );
  }
}
