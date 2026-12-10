import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/stitch_theme.dart';

typedef N = StitchTheme;

// =============================================================================
// NỀN AURORA (vẽ một lần, cache bằng RepaintBoundary – không tốn khung hình)
// =============================================================================

class NovaBackground extends StatelessWidget {
  final Widget child;
  final bool showGrid;

  const NovaBackground({super.key, required this.child, this.showGrid = true});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: N.overlayStyle,
      child: ColoredBox(
        color: N.void1,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _AuroraPainter(showGrid)),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final bool grid;
  _AuroraPainter(this.grid);

  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset c, double r, Color color, double a) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: a), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, paint);
    }

    final w = size.width, h = size.height;
    glow(Offset(w * 0.05, h * 0.02), w * 0.85, N.neonCyan, 0.16);
    glow(Offset(w * 1.0, h * 0.35), w * 0.8, N.neonViolet, 0.16);
    glow(Offset(w * 0.2, h * 1.02), w * 0.9, N.neonMagenta, 0.10);

    if (grid) {
      final p = Paint()
        ..color = Colors.white.withValues(alpha: 0.025)
        ..strokeWidth = 1;
      const step = 36.0;
      for (double x = step; x < w; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, h), p);
      }
      for (double y = step; y < h; y += step) {
        canvas.drawLine(Offset(0, y), Offset(w, y), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.grid != grid;
}

// =============================================================================
// THẺ KÍNH (GLASS CARD)
// =============================================================================

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? tint;
  final bool neonBorder;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.onTap,
    this.onLongPress,
    this.tint,
    this.neonBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    Widget content = Ink(
      decoration: BoxDecoration(
        borderRadius: br,
        color: tint ?? N.panel.withValues(alpha: 0.78),
        border: Border.all(color: neonBorder ? Colors.transparent : N.stroke),
      ),
      child: InkWell(
        borderRadius: br,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: padding, child: child),
      ),
    );

    if (neonBorder) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          gradient: N.aurora,
          boxShadow: [
            BoxShadow(
              color: N.neonViolet.withValues(alpha: 0.28),
              blurRadius: 24,
              spreadRadius: -6,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(1.2),
          child: Material(
            color: N.panel,
            borderRadius: BorderRadius.circular(radius - 1.2),
            clipBehavior: Clip.antiAlias,
            child: content,
          ),
        ),
      );
      return content;
    }

    return Material(
      color: Colors.transparent,
      borderRadius: br,
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}

// =============================================================================
// NÚT NEON & NÚT TRÒN
// =============================================================================

class NeonButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final bool compact;
  final Gradient gradient;

  const NeonButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.expand = false,
    this.compact = false,
    this.gradient = StitchTheme.auroraSoft,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final br = BorderRadius.circular(compact ? 14 : 18);
    final btn = AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: enabled ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: br,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: N.neonViolet.withValues(alpha: 0.38),
                    blurRadius: 22,
                    spreadRadius: -6,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: br,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onPressed!();
                  }
                : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 14 : 20,
                vertical: compact ? 10 : 15,
              ),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: Colors.white, size: compact ? 18 : 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: compact ? 13.5 : 15,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

class GhostButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? color;
  final bool expand;

  const GhostButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.color,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? N.ink;
    final b = Material(
      color: N.panelHi.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: N.stroke),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: c),
                const SizedBox(width: 6),
              ],
              // Thu nhỏ chữ thay vì cắt "Nhập ả..." trên màn hẹp.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: c,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: b) : b;
  }
}

class NovaIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final Color? color;
  final bool active;

  const NovaIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 44,
    this.color,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color:
          active ? N.primaryContainerLight : N.panelHi.withValues(alpha: 0.85),
      shape: CircleBorder(
        side: BorderSide(color: active ? N.neonViolet : N.stroke),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: size * 0.45,
            color: onTap == null ? N.inkDim : (color ?? N.ink),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

// =============================================================================
// CHỮ GRADIENT, NHÃN, CHIP
// =============================================================================

class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Gradient gradient;
  final TextAlign? textAlign;

  const GradientText(
    this.text, {
    super.key,
    required this.style,
    this.gradient = StitchTheme.aurora,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => gradient.createShader(Offset.zero & r.size),
      child: Text(text, style: style, textAlign: textAlign),
    );
  }
}

class NovaLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const NovaLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            gradient: N.aurora,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
              color: N.inkMuted,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class NovaChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? accent;

  const NovaChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final a = accent ?? N.neonViolet;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: selected
            ? a.withValues(alpha: 0.18)
            : N.panelHi.withValues(alpha: 0.7),
        border: Border.all(
          color: selected ? a.withValues(alpha: 0.9) : N.stroke,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon,
                      size: 15, color: selected ? Colors.white : N.inkMuted),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : N.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hộp thoại xác nhận chuẩn Nova (dùng cho xóa / hành động không hoàn tác).
Future<bool> showNovaConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = true,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel, style: const TextStyle(color: N.inkMuted)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: destructive ? N.neonRed : N.primaryContainer,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

// =============================================================================
// LOGO SCAND V3 (vẽ vector – sắc nét mọi kích thước, có tia quét động)
// =============================================================================

class ScanDLogo extends StatefulWidget {
  final double size;
  final bool animate;
  final bool withBackground;

  const ScanDLogo({
    super.key,
    this.size = 44,
    this.animate = false,
    this.withBackground = true,
  });

  @override
  State<ScanDLogo> createState() => _ScanDLogoState();
}

class _ScanDLogoState extends State<ScanDLogo>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1800),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: ctrl == null
            ? CustomPaint(painter: _LogoPainter(0.5, widget.withBackground))
            : AnimatedBuilder(
                animation: ctrl,
                builder: (_, __) => CustomPaint(
                  painter: _LogoPainter(
                    Curves.easeInOutSine.transform(ctrl.value),
                    widget.withBackground,
                  ),
                ),
              ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final double scanT; // 0..1 vị trí tia quét
  final bool bg;

  _LogoPainter(this.scanT, this.bg);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1024.0;
    canvas.save();
    canvas.scale(s);
    const full = Rect.fromLTWH(0, 0, 1024, 1024);
    final rr = RRect.fromRectAndRadius(full, const Radius.circular(230));

    if (bg) {
      canvas.clipRRect(rr);
      canvas.drawRect(
        full,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.44, -0.64),
            radius: 1.0,
            colors: [Color(0xFF1C2360), Color(0xFF0A0E26), Color(0xFF04050C)],
            stops: [0, 0.5, 1],
          ).createShader(full),
      );
      canvas.drawRect(
        full,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.76, 0.84),
            radius: 0.62,
            colors: [
              N.neonMagenta.withValues(alpha: 0.42),
              N.neonMagenta.withValues(alpha: 0),
            ],
          ).createShader(full),
      );
    }

    const aurora = LinearGradient(
      colors: [N.neonCyan, N.neonViolet, N.neonMagenta],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final brackets = Path()
      ..moveTo(196, 346)
      ..lineTo(196, 236)
      ..arcToPoint(const Offset(236, 196), radius: const Radius.circular(40))
      ..lineTo(346, 196)
      ..moveTo(678, 196)
      ..lineTo(788, 196)
      ..arcToPoint(const Offset(828, 236), radius: const Radius.circular(40))
      ..lineTo(828, 346)
      ..moveTo(828, 678)
      ..lineTo(828, 788)
      ..arcToPoint(const Offset(788, 828), radius: const Radius.circular(40))
      ..lineTo(678, 828)
      ..moveTo(346, 828)
      ..lineTo(236, 828)
      ..arcToPoint(const Offset(196, 788), radius: const Radius.circular(40))
      ..lineTo(196, 678);

    final bracketShader = aurora.createShader(full);
    canvas.drawPath(
      brackets,
      Paint()
        ..shader = bracketShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 64
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawPath(
      brackets,
      Paint()
        ..shader = bracketShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 56
        ..strokeCap = StrokeCap.round,
    );

    final d = Path()
      ..moveTo(382, 362)
      ..lineTo(382, 662)
      ..moveTo(382, 362)
      ..lineTo(492, 362)
      ..arcToPoint(const Offset(492, 662), radius: const Radius.circular(150))
      ..lineTo(382, 662);
    canvas.drawPath(
      d,
      Paint()
        ..color = const Color(0xFF9FB4FF).withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 72
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      d,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0xFFC8D6FF)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTWH(382, 330, 300, 364))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 64
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Tia laser: dao động quanh tâm (330 → 694)
    final y = 340 + (684 - 340) * scanT;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(150, y - 18, 724, 36),
        const Radius.circular(18),
      ),
      Paint()
        ..color = N.neonCyan.withValues(alpha: 0.75)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    final lineRect = Rect.fromLTWH(170, y - 10, 684, 20);
    canvas.drawRRect(
      RRect.fromRectAndRadius(lineRect, const Radius.circular(10)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            N.neonCyan.withValues(alpha: 0),
            N.neonCyan,
            Colors.white,
            N.neonCyan,
            N.neonCyan.withValues(alpha: 0),
          ],
          stops: const [0, 0.2, 0.5, 0.8, 1],
        ).createShader(lineRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter old) =>
      old.scanT != scanT || old.bg != bg;
}

class ScanDWordmark extends StatelessWidget {
  final double fontSize;
  const ScanDWordmark({super.key, this.fontSize = 22});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          'Scan',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: N.ink,
            height: 1.1,
          ),
        ),
        GradientText(
          'D',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// Vòng tiến trình gradient xoay (dùng trong lớp phủ xử lý).
class NovaSpinner extends StatefulWidget {
  final double size;
  const NovaSpinner({super.key, this.size = 46});

  @override
  State<NovaSpinner> createState() => _NovaSpinnerState();
}

class _NovaSpinnerState extends State<NovaSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: RotationTransition(
        turns: _c,
        child: SizedBox.square(
          dimension: widget.size,
          child: const CustomPaint(painter: _SpinnerPainter()),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const SweepGradient(
        colors: [Color(0x002EE6F6), N.neonCyan, N.neonViolet, N.neonMagenta],
        stops: [0, 0.35, 0.7, 1],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
        rect.deflate(size.width * 0.06), 0, math.pi * 1.8, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Lớp phủ "đang xử lý" kiểu Nova (kính tối + vòng gradient + thông điệp).
class NovaBusyOverlay extends StatelessWidget {
  final bool visible;
  final String message;

  const NovaBusyOverlay({
    super.key,
    required this.visible,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: !visible
              ? const SizedBox.shrink()
              : ColoredBox(
                  color: N.void0.withValues(alpha: 0.72),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: GlassCard(
                        neonBorder: true,
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const NovaSpinner(),
                            const SizedBox(height: 18),
                            Text(
                              message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: N.ink,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
