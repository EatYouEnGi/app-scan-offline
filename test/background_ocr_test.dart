import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_scan/models/scan_models.dart';
import 'package:app_scan/services/database_service.dart';
import 'package:app_scan/services/ocr_service.dart';
import 'package:app_scan/services/storage_service.dart';
import 'package:app_scan/state/app_state.dart';

/// OCR giả lập: trả về văn bản theo tên tệp, có độ trễ để mô phỏng OCR thật.
class _FakeOcrService extends OcrService {
  int calls = 0;

  @override
  Future<OcrResult> recognizePageImage(
    String imagePath, {
    bool enhanceHandwriting = true,
  }) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return OcrResult(
      fullText: 'Nội dung trang $calls',
      boxes: const [],
      recognizedAt: DateTime.now(),
    );
  }
}

Future<void> _waitUntil(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Hết thời gian chờ OCR nền.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  sqfliteFfiInit();

  test(
    'Quét nhiều trang: trang hiển thị ngay theo đúng thứ tự, OCR hoàn tất ở chế độ nền',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('app_scan_bg_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final storage = StorageService();
      await storage.initialize(overrideBaseDir: tempDir);
      final db = DatabaseService();
      await db.initializeWithDatabase(
        await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
      );
      final ocr = _FakeOcrService();
      final appState = AppState(
        databaseService: db,
        storageService: storage,
        ocrService: ocr,
      );

      // 4 ảnh nguồn với màu khác nhau để phân biệt.
      final sources = <String>[];
      for (int i = 0; i < 4; i++) {
        final image = img.Image(width: 120, height: 160);
        img.fill(image, color: img.ColorRgb8(200 - i * 30, 190, 180));
        final f = File('${tempDir.path}/src_$i.jpg');
        await f.writeAsBytes(Uint8List.fromList(img.encodeJpg(image)));
        sources.add(f.path);
      }

      final changes = <String>[];
      final sub = appState.documentChanges.listen(changes.add);
      addTearDown(sub.cancel);

      final doc = (await appState.createDocumentFromImages(
        sourceImagePaths: sources,
        alreadyCroppedByAi: true,
      ))!;

      expect(doc.pages.length, 4);
      expect(
        doc.pages.map((p) => p.pageIndex).toList(),
        [0, 1, 2, 3],
      );
      expect(doc.isDraft, isFalse);

      await _waitUntil(() => !appState.isOcrPending(doc.id));

      final reloaded = await db.getDocumentById(doc.id);
      expect(reloaded, isNotNull);
      for (final page in reloaded!.pages) {
        expect(page.ocrResult, isNotNull);
        expect(page.ocrResult!.fullText, startsWith('Nội dung trang'));
      }
      expect(ocr.calls, 4);
      expect(changes.where((id) => id == doc.id).length, 4);

      // Kéo thả đổi thứ tự sau OCR nền không làm mất chữ đã nhận dạng.
      final reordered = await appState.reorderPages(reloaded, 0, 4);
      expect(reordered.pages.first.id, reloaded.pages[1].id);
      expect(reordered.pages.last.id, reloaded.pages[0].id);
      expect(
        reordered.pages.every((p) => p.ocrResult != null),
        isTrue,
      );
    },
  );

  test('Tìm kiếm có debounce: chỉ truy vấn kết quả cuối cùng', () async {
    final tempDir = await Directory.systemTemp.createTemp('app_scan_search_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final storage = StorageService();
    await storage.initialize(overrideBaseDir: tempDir);
    final db = DatabaseService();
    await db.initializeWithDatabase(
      await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
    );
    final appState = AppState(databaseService: db, storageService: storage);

    unawaited(appState.setSearchQuery('h'));
    unawaited(appState.setSearchQuery('ho'));
    unawaited(appState.setSearchQuery('hoa'));
    expect(appState.searchQuery, 'hoa');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(appState.documents, isEmpty);

    await appState.setSearchQuery('');
    expect(appState.searchQuery, isEmpty);
  });

  test('Không ảnh nào xử lý được: không để lại tài liệu 0 trang', () async {
    final tempDir = await Directory.systemTemp.createTemp('app_scan_empty_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final storage = StorageService();
    await storage.initialize(overrideBaseDir: tempDir);
    final db = DatabaseService();
    await db.initializeWithDatabase(
      await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
    );
    final appState = AppState(
      databaseService: db,
      storageService: storage,
      ocrService: _FakeOcrService(),
    );

    final doc = await appState.createDocumentFromImages(
      sourceImagePaths: ['${tempDir.path}/khong_ton_tai.jpg'],
      alreadyCroppedByAi: true,
    );
    expect(doc, isNull);
    final all = await db.loadAllDocuments(includeDrafts: true);
    expect(all.where((d) => d.pages.isEmpty), isEmpty);
    expect(appState.lastError, isNotNull);
  });

  test('Xuất PDF lần mới dọn tệp PDF cũ, xóa tài liệu dọn tệp xuất', () async {
    final tempDir = await Directory.systemTemp.createTemp('app_scan_exp_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final storage = StorageService();
    await storage.initialize(overrideBaseDir: tempDir);

    final first = await storage.saveExportedPdf('Doc', Uint8List.fromList([1, 2, 3]));
    expect(await File(first).exists(), isTrue);
    await storage.deleteExportedFileIfExists(first);
    expect(await File(first).exists(), isFalse);

    // Không bao giờ xóa tệp nằm ngoài thư mục exports.
    final outside = File('${tempDir.path}/user_file.pdf');
    await outside.writeAsBytes([1]);
    await storage.deleteExportedFileIfExists(outside.path);
    expect(await outside.exists(), isTrue);
  });
}
