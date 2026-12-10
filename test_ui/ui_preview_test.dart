// Render ảnh chụp giao diện Nova để kiểm tra trực quan (không chạy trong CI).
// Chạy: flutter test test_ui/ui_preview_test.dart --update-goldens
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_scan/models/scan_models.dart';
import 'package:app_scan/screens/document_detail_screen.dart';
import 'package:app_scan/screens/library_screen.dart';
import 'package:app_scan/screens/onboarding_screen.dart';
import 'package:app_scan/screens/page_editor_screen.dart';
import 'package:app_scan/screens/pdf_tools_screen.dart';
import 'package:app_scan/screens/splash_screen.dart';
import 'package:app_scan/services/database_service.dart';
import 'package:app_scan/services/ocr_service.dart';
import 'package:app_scan/services/storage_service.dart';
import 'package:app_scan/state/app_state.dart';
import 'package:app_scan/theme/stitch_theme.dart';

class _FakeOcr extends OcrService {
  int n = 0;
  @override
  Future<OcrResult> recognizePageImage(String imagePath,
      {bool enhanceHandwriting = true}) async {
    n++;
    return OcrResult(
      fullText: n.isEven
          ? 'HỢP ĐỒNG THUÊ NHÀ\nBên A: Công ty TNHH ScanD\nĐịa chỉ: 12 Lý Thường Kiệt, Hà Nội\nTổng giá trị: 12.500.000 VNĐ'
          : 'HÓA ĐƠN GIÁ TRỊ GIA TĂNG\nSố: 0002468 – Ngày 10/12/2026\nCà phê sữa đá x2 ............ 58.000đ',
      boxes: const [],
      recognizedAt: DateTime.now(),
    );
  }
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('BeVietnamPro', [
    'assets/fonts/BeVietnamPro-Regular.ttf',
    'assets/fonts/BeVietnamPro-Medium.ttf',
    'assets/fonts/BeVietnamPro-SemiBold.ttf',
    'assets/fonts/BeVietnamPro-Bold.ttf',
  ]);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['USERPROFILE']}/flutter';
  await load('MaterialIcons', [
    '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  ]);
}

void main() {
  sqfliteFfiInit();
  late AppState app;
  late Directory tmp;

  setUpAll(() async {
    await _loadFonts();
  });

  Future<void> seed(WidgetTester tester) async {
    await tester.runAsync(() async {
      tmp = await Directory.systemTemp.createTemp('ui_prev_');
      final storage = StorageService();
      await storage.initialize(overrideBaseDir: tmp);
      final db = DatabaseService();
      await db.initializeWithDatabase(await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false)));
      app = AppState(databaseService: db, storageService: storage, ocrService: _FakeOcr());
      final titles = ['Hợp đồng thuê nhà 2026', 'Hóa đơn GTGT tháng 12', 'CCCD mặt trước'];
      for (int d = 0; d < 3; d++) {
        final srcs = <String>[];
        for (int i = 0; i < 2 + d; i++) {
          final im = img.Image(width: 300, height: 420);
          img.fill(im, color: img.ColorRgb8(245, 243, 238));
          for (int y = 40; y < 380; y += 22) {
            img.fillRect(im, x1: 30, y1: y, x2: 30 + (240 - (y * 7 % 90)), y2: y + 8,
                color: img.ColorRgb8(60, 60, 70));
          }
          final f = File('${tmp.path}/s_${d}_$i.jpg');
          await f.writeAsBytes(Uint8List.fromList(img.encodeJpg(im)));
          srcs.add(f.path);
        }
        final doc = await app.createDocumentFromImages(
            sourceImagePaths: srcs, alreadyCroppedByAi: true, customTitle: titles[d]);
        if (d == 0) {
          await app.updateDocumentMetadata(doc: doc!, tags: ['Pháp lý', 'Quan trọng'], folder: 'Hợp đồng & Pháp lý');
        }
      }
      while (app.documents.any((d) => app.isOcrPending(d.id))) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await app.refreshLibrary();
    });
  }

  Future<void> shoot(WidgetTester tester, Widget home, String name,
      {Future<void> Function()? after}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: StitchTheme.buildDarkTheme(),
      home: home,
    ));
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (after != null) {
      await after();
      for (int i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 250));
      }
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('library', (t) async {
    await seed(t);
    await shoot(t, LibraryScreen(appState: app), '01_library');
  });
  testWidgets('library_empty', (t) async {
    await seed(t);
    await t.runAsync(() => app.setSearchQuery('khongcogi'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await shoot(t, LibraryScreen(appState: app), '02_library_search_empty');
  });
  testWidgets('settings', (t) async {
    await seed(t);
    await shoot(t, LibraryScreen(appState: app), '03_settings', after: () async {
      await t.tap(find.text('Cài đặt').first);
    });
  });
  testWidgets('detail_pages', (t) async {
    await seed(t);
    final doc = app.documents.firstWhere((d) => d.title.startsWith('Hợp'));
    await shoot(t, DocumentDetailScreen(appState: app, initialDocument: doc), '04_detail_pages');
  });
  testWidgets('detail_text', (t) async {
    await seed(t);
    final doc = app.documents.firstWhere((d) => d.title.startsWith('Hợp'));
    await shoot(t, DocumentDetailScreen(appState: app, initialDocument: doc), '05_detail_text',
        after: () async => t.tap(find.text('Văn bản AI')));
  });
  testWidgets('export_sheet', (t) async {
    await seed(t);
    final doc = app.documents.first;
    await shoot(t, DocumentDetailScreen(appState: app, initialDocument: doc), '06_export',
        after: () async => t.tap(find.text('Xuất').last));
  });
  testWidgets('onboarding', (t) async {
    await seed(t);
    await shoot(t, OnboardingScreen(appState: app), '07_onboarding');
  });
  testWidgets('pdf_tools', (t) async {
    await seed(t);
    await shoot(t, PdfToolsScreen(appState: app), '08_pdf_tools');
  });
  testWidgets('splash', (t) async {
    await seed(t);
    await shoot(t, SplashScreen(appState: app), '09_splash');
  });
  testWidgets('editor_notice', (t) async {
    await seed(t);
    final page = app.documents.first.pages.first;
    await shoot(t, PageEditorScreen(appState: app, initialPage: page), '10_editor',
        after: () async {
      await t.tap(find.text('Xoay 90°'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
      await t.pump(const Duration(milliseconds: 100));
    });
  });
}
