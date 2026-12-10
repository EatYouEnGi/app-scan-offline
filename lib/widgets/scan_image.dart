import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/stitch_theme.dart';

/// Ảnh trang scan được giải mã ĐÚNG kích thước hiển thị (không decode ảnh 12MP
/// cho một thumbnail 60px), có hiệu ứng hiện mờ dần và không nhấp nháy khi đổi ảnh.
///
/// - [decodeWidth]: chiều rộng (pixel vật lý) tối đa khi giải mã. Nếu null sẽ tự
///   tính theo kích thước layout × devicePixelRatio.
/// - Không gọi `existsSync()` trong build: lỗi đọc file được xử lý qua errorBuilder.
class ScanImage extends StatelessWidget {
  final String? path;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? decodeWidth;
  final IconData fallbackIcon;
  final Color? fallbackColor;
  final bool fadeIn;

  const ScanImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.decodeWidth,
    this.fallbackIcon = Icons.description_outlined,
    this.fallbackColor,
    this.fadeIn = true,
  });

  /// Kích thước giải mã dùng chung cho màn hình chỉnh sửa / cắt 4 góc / kính lúp
  /// để các widget dùng CHUNG một bản cache ảnh.
  static const int editorDecodeWidth = 2048;

  /// Tạo ImageProvider đã thu nhỏ – dùng được cho precacheImage().
  static ImageProvider providerFor(String path, {int? decodeWidth}) {
    final base = FileImage(File(path));
    if (decodeWidth == null || decodeWidth <= 0) return base;
    return ResizeImage(
      base,
      width: decodeWidth,
      height: decodeWidth,
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null || p.isEmpty) return _fallback();

    return LayoutBuilder(
      builder: (context, constraints) {
        int? target = decodeWidth;
        if (target == null) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final w = width ??
              (constraints.hasBoundedWidth ? constraints.maxWidth : null);
          final h = height ??
              (constraints.hasBoundedHeight ? constraints.maxHeight : null);
          final longest = [w ?? 0.0, h ?? 0.0].reduce((a, b) => a > b ? a : b);
          if (longest > 0) {
            // Làm tròn lên bội số 64 để các ô cùng cỡ dùng chung cache.
            final raw = (longest * dpr * 1.25).ceil();
            target = ((raw + 63) ~/ 64) * 64;
          }
        }

        return Image(
          image: providerFor(p, decodeWidth: target),
          key: ValueKey('$p@$target'),
          fit: fit,
          width: width,
          height: height,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => _fallback(),
          frameBuilder: fadeIn
              ? (context, child, frame, wasSynchronouslyLoaded) {
                  if (wasSynchronouslyLoaded) return child;
                  return AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: child,
                  );
                }
              : null,
        );
      },
    );
  }

  Widget _fallback() {
    return Container(
      width: width,
      height: height,
      color: StitchTheme.surfaceContainerLow,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        color: fallbackColor ?? StitchTheme.primary,
      ),
    );
  }
}
