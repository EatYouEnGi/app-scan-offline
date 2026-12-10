import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app.dart';
import 'theme/stitch_theme.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(StitchTheme.overlayStyle);
  final appState = AppState();
  await appState.initialize();

  // Lỗi bất đồng bộ không được bắt -> hiện thông báo thân thiện, không văng app.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught: $error\n$stack');
    appState.reportError(error);
    return true;
  };
  runApp(AppScanApp(appState: appState));
}
