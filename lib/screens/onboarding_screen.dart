import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/stitch_theme.dart';
import '../widgets/nova.dart';
import 'library_screen.dart';

/// Giới thiệu ứng dụng kiểu Nova: 3 trang trượt với hình minh họa neon động,
/// chọn ngôn ngữ, chỉ báo tiến độ dạng thanh gradient.
class OnboardingScreen extends StatefulWidget {
  final AppState appState;
  final bool fromSettings;

  const OnboardingScreen({
    super.key,
    required this.appState,
    this.fromSettings = false,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  String _tr(String vi, String en) => widget.appState.tr(vi, en);

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    await widget.appState.completeOnboarding();
    if (!mounted) return;
    if (widget.fromSettings) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => LibraryScreen(appState: widget.appState),
        ),
      );
    }
  }

  List<_Slide> _slides() => [
        _Slide(
          tag: _tr('THỊ GIÁC AI', 'AI VISION'),
          title: _tr('Quét chuẩn từng mép giấy', 'Edge-perfect scanning'),
          body: _tr(
            'AI trên máy tự tìm 4 góc tài liệu ở mọi góc chụp, làm phẳng phối cảnh và làm trắng nền như bản scan thật.',
            'On-device AI finds all 4 corners at any angle, flattens perspective and cleans the background like a real scan.',
          ),
          icon: Icons.document_scanner_rounded,
          accent: StitchTheme.neonCyan,
          points: [
            _tr('Tự bắt mép & làm phẳng', 'Auto edge & flatten'),
            _tr('Bộ lọc Magic Color', 'Magic Color filter'),
            _tr('Kính lúp chỉnh góc 2.5x', '2.5x corner loupe'),
          ],
        ),
        _Slide(
          tag: _tr('ĐỌC CHỮ OCR', 'TEXT RECOGNITION'),
          title: _tr('Hiểu cả tiếng Việt có dấu', 'Fluent in Vietnamese'),
          body: _tr(
            'Nhận dạng chữ tiếng Việt & tiếng Anh ngay trên máy, chạy nền trong lúc bạn làm việc. Tìm kiếm mọi tài liệu theo nội dung.',
            'Recognizes Vietnamese & English text on-device, in the background while you keep working. Search every document by content.',
          ),
          icon: Icons.translate_rounded,
          accent: StitchTheme.neonViolet,
          points: [
            _tr('PDF tìm kiếm được', 'Searchable PDF'),
            _tr('Sao chép / xuất .TXT', 'Copy / export .TXT'),
            _tr('100% ngoại tuyến', '100% offline'),
          ],
        ),
        _Slide(
          tag: _tr('KÉT BẢO MẬT', 'SECURE VAULT'),
          title: _tr('Ký, gộp, chia sẻ, khóa', 'Sign, merge, share, lock'),
          body: _tr(
            'Ký tên, đóng dấu, gộp/tách PDF, in 300 DPI. Khóa kho tài liệu bằng Face ID / vân tay – dữ liệu không bao giờ rời khỏi máy.',
            'Sign, stamp, merge/split PDFs, print at 300 DPI. Lock your vault with Face ID / fingerprint – data never leaves your device.',
          ),
          icon: Icons.shield_moon_rounded,
          accent: StitchTheme.neonMagenta,
          points: [
            _tr('Chữ ký & con dấu', 'Signatures & stamps'),
            _tr('Gộp / tách / nén PDF', 'Merge / split / compress'),
            _tr('Khóa sinh trắc học', 'Biometric lock'),
          ],
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final slides = _slides();
        final isLast = _currentPage == slides.length - 1;

        return Scaffold(
          backgroundColor: StitchTheme.void1,
          body: NovaBackground(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                    child: Row(
                      children: [
                        const ScanDLogo(size: 34),
                        const SizedBox(width: 10),
                        const ScanDWordmark(fontSize: 19),
                        const Spacer(),
                        _LangToggle(appState: widget.appState),
                        TextButton(
                          onPressed: _finishOnboarding,
                          child: Text(
                            _tr('Bỏ qua', 'Skip'),
                            style: const TextStyle(color: StitchTheme.inkMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: slides.length,
                      onPageChanged: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => _currentPage = i);
                      },
                      itemBuilder: (_, i) => _SlideView(slide: slides[i]),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(slides.length, (i) {
                            final active = i == _currentPage;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: active ? 34 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: active ? StitchTheme.aurora : null,
                                color: active ? null : StitchTheme.strokeHi,
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 22),
                        NeonButton(
                          expand: true,
                          icon: isLast
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          label: isLast
                              ? _tr('Bắt đầu quét', 'Start scanning')
                              : _tr('Tiếp tục', 'Continue'),
                          onPressed: () {
                            if (isLast) {
                              _finishOnboarding();
                            } else {
                              _pageController.nextPage(
                                duration: const Duration(milliseconds: 380),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LangToggle extends StatelessWidget {
  final AppState appState;
  const _LangToggle({required this.appState});

  @override
  Widget build(BuildContext context) {
    Widget chip(String code, String label) {
      final selected = appState.languageCode == code;
      return GestureDetector(
        onTap: () => appState.setLanguageCode(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: selected ? StitchTheme.auroraSoft : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : StitchTheme.inkMuted,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: StitchTheme.panelHi,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: StitchTheme.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [chip('vi', 'VI'), chip('en', 'EN')],
      ),
    );
  }
}

class _Slide {
  final String tag;
  final String title;
  final String body;
  final IconData icon;
  final Color accent;
  final List<String> points;

  const _Slide({
    required this.tag,
    required this.title,
    required this.body,
    required this.icon,
    required this.accent,
    required this.points,
  });
}

class _SlideView extends StatelessWidget {
  final _Slide slide;
  const _SlideView({required this.slide});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final heroSize = (c.maxHeight * 0.42).clamp(180.0, 300.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 12),
              SizedBox.square(
                dimension: heroSize,
                child: _HoloHero(icon: slide.icon, accent: slide.accent),
              ),
              const SizedBox(height: 22),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: slide.accent.withValues(alpha: 0.12),
                  border:
                      Border.all(color: slide.accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  slide.tag,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: slide.accent,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                slide.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  letterSpacing: -0.6,
                  color: StitchTheme.ink,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                slide.body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: StitchTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: slide.points
                    .map(
                      (p) => NovaChip(
                        label: p,
                        icon: Icons.check_rounded,
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}

/// Minh họa "hologram": vòng quỹ đạo neon xoay chậm quanh biểu tượng.
class _HoloHero extends StatefulWidget {
  final IconData icon;
  final Color accent;
  const _HoloHero({required this.icon, required this.accent});

  @override
  State<_HoloHero> createState() => _HoloHeroState();
}

class _HoloHeroState extends State<_HoloHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        alignment: Alignment.center,
        children: [
          RotationTransition(
            turns: _c,
            child: CustomPaint(
              size: Size.infinite,
              painter: _OrbitPainter(widget.accent),
            ),
          ),
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: StitchTheme.panel,
              border: Border.all(
                  color: widget.accent.withValues(alpha: 0.7), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: widget.accent.withValues(alpha: 0.45),
                  blurRadius: 48,
                  spreadRadius: -4,
                ),
              ],
            ),
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) =>
                  StitchTheme.aurora.createShader(Offset.zero & r.size),
              child: Icon(widget.icon, size: 52),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  final Color accent;
  _OrbitPainter(this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final f in [0.62, 0.82, 0.98]) {
      ring.shader = SweepGradient(
        colors: [
          accent.withValues(alpha: 0),
          accent.withValues(alpha: 0.7),
          StitchTheme.neonViolet.withValues(alpha: 0.15),
          accent.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r * f));
      canvas.drawCircle(c, r * f, ring);
    }
    final dot = Paint()..color = accent;
    canvas.drawCircle(c + Offset(r * 0.82, 0), 4, dot);
    canvas.drawCircle(
        c + Offset(0, -r * 0.98), 3, dot..color = StitchTheme.neonMagenta);
    canvas.drawCircle(c + Offset(-r * 0.62 * 0.7, r * 0.62 * 0.7), 3,
        dot..color = StitchTheme.neonCyan);
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter old) => old.accent != accent;
}
