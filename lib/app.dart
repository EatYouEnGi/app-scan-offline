import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme/stitch_theme.dart';

/// Gốc ứng dụng. Chỉ dựng lại MaterialApp khi ĐỔI NGÔN NGỮ – không dựng lại
/// toàn bộ cây widget mỗi lần trạng thái bận/OCR/thư viện thay đổi (giảm giật lag).
class AppScanApp extends StatefulWidget {
  final AppState appState;

  const AppScanApp({
    super.key,
    required this.appState,
  });

  @override
  State<AppScanApp> createState() => _AppScanAppState();
}

class _AppScanAppState extends State<AppScanApp> {
  static final ThemeData _lightTheme = StitchTheme.buildLightTheme();
  static final ThemeData _darkTheme = StitchTheme.buildDarkTheme();

  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late String _languageCode;
  bool _errorScheduled = false;
  late final Widget _home = SplashScreen(appState: widget.appState);

  @override
  void initState() {
    super.initState();
    _languageCode = widget.appState.languageCode;
    widget.appState.addListener(_onAppStateChanged);
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onAppStateChanged);
    super.dispose();
  }

  void _onAppStateChanged() {
    final code = widget.appState.languageCode;
    if (code != _languageCode) {
      setState(() => _languageCode = code);
    }
    if (widget.appState.lastError != null && !_errorScheduled) {
      _errorScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _errorScheduled = false;
        final error = widget.appState.lastError;
        if (!mounted || error == null) return;
        _messengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(error),
              behavior: SnackBarBehavior.floating,
              backgroundColor: StitchTheme.error,
              duration: const Duration(seconds: 4),
            ),
          );
        widget.appState.clearError();
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScanD',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      locale: _languageCode == 'en'
          ? const Locale('en', 'US')
          : const Locale('vi', 'VN'),
      supportedLocales: const [
        Locale('vi', 'VN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: ThemeMode.light,
      home: _home,
    );
  }
}
