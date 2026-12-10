import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/stitch_theme.dart';
import '../widgets/nova.dart';
import 'library_screen.dart';
import 'onboarding_screen.dart';

/// Màn hình khởi động Nova: logo vector có tia laser quét lên xuống,
/// chữ ScanD gradient và dòng trạng thái – chuyển cảnh mờ dần vào app.
class SplashScreen extends StatefulWidget {
  final AppState appState;

  const SplashScreen({super.key, required this.appState});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _waitAndNavigate();
  }

  Future<void> _waitAndNavigate() async {
    // Người dùng quay lại: vào app nhanh; lần đầu: giữ hiệu ứng giới thiệu lâu hơn.
    final minDelay = Future<void>.delayed(
      Duration(
        milliseconds: widget.appState.hasCompletedOnboarding ? 750 : 1300,
      ),
    );
    while (!widget.appState.isInitialized) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    await minDelay;
    if (!mounted || _navigated) return;
    _navigated = true;

    final target = widget.appState.hasCompletedOnboarding
        ? LibraryScreen(appState: widget.appState)
        : OnboardingScreen(appState: widget.appState);

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) => target,
        transitionsBuilder: (_, anim, __, child) {
          final curved =
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.04, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVi = widget.appState.isVi;
    final fade = CurvedAnimation(parent: _intro, curve: Curves.easeOut);

    return Scaffold(
      backgroundColor: StitchTheme.void1,
      body: NovaBackground(
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 5),
              FadeTransition(
                opacity: fade,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.86, end: 1).animate(fade),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [
                        BoxShadow(
                          color: StitchTheme.neonViolet.withValues(alpha: 0.45),
                          blurRadius: 60,
                          spreadRadius: -10,
                        ),
                      ],
                    ),
                    child: const ScanDLogo(size: 132, animate: true),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              FadeTransition(
                opacity: fade,
                child: const ScanDWordmark(fontSize: 38),
              ),
              const SizedBox(height: 8),
              FadeTransition(
                opacity: fade,
                child: Text(
                  isVi ? 'MÁY QUÉT TÀI LIỆU AI' : 'AI DOCUMENT SCANNER',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3.2,
                    color: StitchTheme.inkMuted,
                  ),
                ),
              ),
              const Spacer(flex: 6),
              FadeTransition(
                opacity: fade,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const NovaSpinner(size: 14),
                    const SizedBox(width: 10),
                    Text(
                      isVi
                          ? 'Khởi động lõi AI trên thiết bị'
                          : 'Booting on-device AI core',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: StitchTheme.inkDim,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }
}
