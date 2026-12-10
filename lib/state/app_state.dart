import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:collection/collection.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../models/scan_models.dart';
import '../services/benchmark_service.dart';
import '../services/database_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/security_service.dart';
import '../services/storage_service.dart';
import '../services/vision_service.dart';

/// Quản lý trạng thái toàn cục của ứng dụng Scan Tài Liệu Cá Nhân.
class AppState extends ChangeNotifier {
  final DatabaseService databaseService;
  final StorageService storageService;
  final VisionService visionService;
  final OcrService ocrService;
  final PdfService pdfService;
  final SecurityService securityService;
  final BenchmarkService benchmarkService;

  final Uuid _uuid = const Uuid();

  List<ScanDocument> _documents = [];
  List<ScanDocument> _recoverableDrafts = [];
  ScanDocument? _activeDraft;

  String _searchQuery = '';
  String _selectedFolder = 'Tất cả tài liệu';
  String? _selectedTag;

  bool _isLoading = false;
  String? _busyMessage;
  String? _lastError;

  bool _biometricLockEnabled = false;
  bool _isLocked = false;
  String _languageCode = 'vi';
  bool _hasCompletedOnboarding = false;
  bool _isInitialized = false;

  // Tìm kiếm có debounce + chống kết quả cũ ghi đè kết quả mới.
  Timer? _searchDebounce;
  int _libraryRefreshToken = 0;

  // Hàng đợi OCR chạy nền: trang được hiển thị ngay sau khi làm nét,
  // chữ được nhận dạng dần phía sau mà không chặn giao diện.
  final List<_OcrJob> _ocrQueue = <_OcrJob>[];
  final Map<String, int> _ocrPendingByDoc = <String, int>{};
  final Map<String, List<Completer<void>>> _ocrWaiters =
      <String, List<Completer<void>>>{};
  bool _ocrWorkerRunning = false;
  bool _disposed = false;
  final StreamController<String> _documentChanges =
      StreamController<String>.broadcast();

  /// Phát id tài liệu mỗi khi dữ liệu của nó thay đổi từ tác vụ nền (VD: OCR xong 1 trang).
  Stream<String> get documentChanges => _documentChanges.stream;

  /// Số trang của tài liệu còn đang chờ OCR nền.
  int pendingOcrCount(String documentId) => _ocrPendingByDoc[documentId] ?? 0;
  bool isOcrPending(String documentId) => pendingOcrCount(documentId) > 0;

  AppState({
    DatabaseService? databaseService,
    StorageService? storageService,
    VisionService? visionService,
    OcrService? ocrService,
    PdfService? pdfService,
    SecurityService? securityService,
    BenchmarkService? benchmarkService,
  })  : databaseService = databaseService ?? DatabaseService(),
        storageService = storageService ?? StorageService(),
        visionService = visionService ?? VisionService(),
        ocrService = ocrService ?? OcrService(),
        pdfService = pdfService ?? PdfService(),
        securityService = securityService ?? SecurityService(),
        benchmarkService = benchmarkService ?? BenchmarkService();

  List<ScanDocument> get documents => _documents;

  /// TOÀN BỘ tài liệu (không phụ thuộc ô tìm kiếm / thư mục đang chọn) –
  /// dùng cho công cụ Gộp / Tách PDF.
  List<ScanDocument> get allDocuments => _allDocuments;
  List<ScanDocument> _allDocuments = [];
  List<ScanDocument> get recoverableDrafts => _recoverableDrafts;
  ScanDocument? get activeDraft => _activeDraft;

  String get searchQuery => _searchQuery;
  String get selectedFolder => _selectedFolder;
  String? get selectedTag => _selectedTag;

  bool get isLoading => _isLoading;
  String? get busyMessage => _busyMessage;
  String? get lastError => _lastError;

  bool get biometricLockEnabled => _biometricLockEnabled;
  bool get biometricEnabled => _biometricLockEnabled;
  bool get isLocked => _isLocked;
  String get languageCode => _languageCode;
  bool get isVi => _languageCode != 'en';
  bool get hasCompletedOnboarding => _hasCompletedOnboarding;
  bool get isInitialized => _isInitialized;

  String tr(String vi, String en) => isVi ? vi : en;

  Future<void> setLanguageCode(String code) async {
    final normalized = code == 'en' ? 'en' : 'vi';
    _languageCode = normalized;
    await securityService.setLanguageCode(normalized);
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    await setLanguageCode(isVi ? 'en' : 'vi');
  }

  Future<void> completeOnboarding() async {
    _hasCompletedOnboarding = true;
    await securityService.setCompletedOnboarding(true);
    notifyListeners();
  }

  final Set<String> _customFolders = <String>{};

  List<String> get availableFolders {
    final set = <String>{
      'Tất cả tài liệu',
      'Hóa đơn & Biên lai',
      'Hợp đồng & Pháp lý',
      'CCCD & Giấy tờ tùy thân',
      'Tài liệu học tập',
      ..._customFolders,
    };
    for (final doc in _documents) {
      if (doc.folder.trim().isNotEmpty) {
        set.add(doc.folder.trim());
      }
    }
    return set.toList();
  }

  static const String _customFoldersKey = 'custom_folders_v1';

  /// Thư mục tự tạo được lưu bền (trước đây chỉ nằm trong RAM nên mất khi mở lại app
  /// nếu thư mục chưa có tài liệu).
  void addCustomFolder(String folderName) {
    final trimmed = folderName.trim();
    if (trimmed.isEmpty) return;
    _customFolders.add(trimmed);
    _selectedFolder = trimmed;
    unawaited(_persistCustomFolders());
    refreshLibrary();
  }

  Future<void> _persistCustomFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_customFoldersKey, _customFolders.toList());
    } catch (e) {
      debugPrint('Persist folders failed: $e');
    }
  }

  Future<void> _loadCustomFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _customFolders.addAll(prefs.getStringList(_customFoldersKey) ?? const []);
    } catch (e) {
      debugPrint('Load folders failed: $e');
    }
  }

  /// Bản nháp 0 trang (app bị tắt ngay khi vừa bắt đầu quét) không có gì để khôi phục.
  Future<void> _discardEmptyDrafts() async {
    final drafts = await databaseService.loadDraftDocuments();
    for (final d in drafts) {
      if (d.pages.isEmpty) {
        await databaseService.deleteDocument(d.id);
      }
    }
  }

  List<String> get availableTags {
    final set = <String>{};
    for (final doc in _documents) {
      set.addAll(doc.tags);
    }
    final list = set.toList()..sort();
    return list;
  }

  Future<void> initialize() async {
    _setBusy(true, 'Đang khởi tạo kho tài liệu ngoại tuyến...');
    try {
      await storageService.initialize();
      _languageCode = await securityService.getLanguageCode();
      _hasCompletedOnboarding = await securityService.hasCompletedOnboarding();
      _biometricLockEnabled = await securityService.isBiometricLockEnabled();
      if (_biometricLockEnabled) {
        _isLocked = true;
      }
      await _loadCustomFolders();
      await _discardEmptyDrafts();
      await refreshLibrary();
      // Tiếp tục OCR cho các trang bị gián đoạn lần trước (chạy nền, trễ nhẹ để mở app mượt).
      Future<void>.delayed(const Duration(seconds: 2), _resumeInterruptedOcr);
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _isInitialized = true;
      _setBusy(false, null);
    }
  }

  Future<void> _resumeInterruptedOcr() async {
    if (_disposed) return;
    try {
      final docs = await databaseService.loadAllDocuments();
      for (final doc in docs) {
        for (final page in doc.pages) {
          if (page.ocrResult == null) {
            _enqueueOcr(page);
          }
        }
      }
    } catch (e) {
      debugPrint('Resume OCR failed: $e');
    }
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchDebounce?.cancel();
    _documentChanges.close();
    super.dispose();
  }

  Future<bool> unlockWithBiometrics() async {
    final ok = await securityService.authenticateUser();
    if (ok) {
      _isLocked = false;
      notifyListeners();
    }
    return ok;
  }

  Future<void> toggleBiometricLock(bool enabled) async {
    if (enabled) {
      final canUse = await securityService.canCheckBiometrics();
      if (!canUse) {
        _lastError =
            'Thiết bị hiện chưa cài đặt Face ID / Touch ID hoặc vân tay.';
        notifyListeners();
        return;
      }
      final verified = await securityService.authenticateUser(
        reason: 'Xác nhận sinh trắc học để bật khóa ứng dụng',
      );
      if (!verified) return;
    }
    await securityService.setBiometricLockEnabled(enabled);
    _biometricLockEnabled = enabled;
    _isLocked = false;
    notifyListeners();
  }

  Future<void> setBiometricLockEnabled(bool enabled) =>
      toggleBiometricLock(enabled);

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  /// Ghi nhận lỗi bất ngờ (VD: lỗi bất đồng bộ không được bắt) để hiển thị
  /// thông báo thân thiện thay vì im lặng thất bại.
  void reportError(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '');
    final msg = raw.length > 160 ? '${raw.substring(0, 160)}…' : raw;
    _lastError = error is StorageException
        ? msg
        : tr('Thao tác chưa hoàn tất: $msg', 'Action not completed: $msg');
    if (_isLoading) {
      _isLoading = false;
      _busyMessage = null;
    }
    notifyListeners();
  }

  Future<void> refreshLibrary() async {
    final token = ++_libraryRefreshToken;
    final docs = await databaseService.searchDocuments(
      query: _searchQuery,
      folderFilter: _selectedFolder,
      tagFilter: _selectedTag,
    );
    final drafts = await databaseService.loadDraftDocuments();
    final unfiltered = _searchQuery.trim().isEmpty &&
        _selectedFolder == 'Tất cả tài liệu' &&
        _selectedTag == null;
    final all = unfiltered ? docs : await databaseService.loadAllDocuments();
    // Một lần làm mới mới hơn đã bắt đầu -> bỏ kết quả cũ để không nhấp nháy.
    if (token != _libraryRefreshToken) return;
    _documents = docs;
    _allDocuments = all;
    _recoverableDrafts = drafts;
    notifyListeners();
  }

  /// Tìm kiếm có debounce 220ms: gõ phím mượt, không truy vấn SQLite mỗi ký tự.
  Future<void> setSearchQuery(String query) async {
    _searchQuery = query;
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      await refreshLibrary();
      return;
    }
    notifyListeners();
    _searchDebounce = Timer(
      const Duration(milliseconds: 220),
      () => refreshLibrary(),
    );
  }

  Future<void> setFolderFilter(String folder) async {
    _selectedFolder = folder;
    await refreshLibrary();
  }

  Future<void> setSelectedFolder(String folder) => setFolderFilter(folder);

  /// Tạo tài liệu mới từ ảnh. Trả về `null` nếu KHÔNG trang nào xử lý được
  /// (khi đó bản nháp rỗng bị dọn đi thay vì để lại tài liệu 0 trang trong thư viện).
  Future<ScanDocument?> createDocumentFromImages({
    required List<String> sourceImagePaths,
    bool alreadyCroppedByAi = false,
    String? customTitle,
  }) async {
    final draft = await startNewDraft(customTitle: customTitle);
    final populated = await addImagesToDocument(
      document: draft,
      sourceImagePaths: sourceImagePaths,
      alreadyCroppedByAi: alreadyCroppedByAi,
    );
    if (populated.pages.isEmpty) {
      await deleteDocument(populated);
      _lastError ??= tr(
        'Không xử lý được ảnh nào. Vui lòng thử chụp lại.',
        'No image could be processed. Please try again.',
      );
      notifyListeners();
      return null;
    }
    return finalizeDocument(populated);
  }

  Future<void> setTagFilter(String? tag) async {
    _selectedTag = tag;
    await refreshLibrary();
  }

  /// Mở trình quét AI trên thiết bị (Google ML Kit Document Scanner trên Android /
  /// Apple VisionKit trên iOS): vào thẳng máy ảnh, tự bắt mép, tự chụp và làm phẳng trang.
  /// - Trả về danh sách đường dẫn ảnh nếu chụp thành công.
  /// - Trả về `[]` (rỗng) nếu người dùng chủ động bấm Hủy / (X) để thoát.
  /// - Trả về `null` CHỈ KHI thiết bị không hỗ trợ trình quét gốc.
  Future<List<String>?> launchNativeAiScanner({int maxPages = 100}) async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: maxPages,
        scannerSource: ScannerSource.camera,
        output: ScanOutput.images,
        androidScannerMode: AndroidScannerMode.full,
      );
      if (result == null || result.images.isEmpty) {
        return const <String>[];
      }
      return result.images.toList();
    } catch (_) {
      return null;
    }
  }

  Future<ScanDocument> startNewDraft({String? customTitle}) async {
    final now = DateTime.now();
    final formatted = DateFormat('dd/MM/yyyy HH:mm').format(now);
    final draft = ScanDocument(
      id: _uuid.v4(),
      title: customTitle ?? 'Scan $formatted',
      folder: _selectedFolder == 'Tất cả tài liệu'
          ? 'Tất cả tài liệu'
          : _selectedFolder,
      tags: const [],
      createdAt: now,
      updatedAt: now,
      isDraft: true,
      pages: const [],
    );
    await databaseService.upsertDocument(draft);
    _activeDraft = draft;
    notifyListeners();
    return draft;
  }

  Future<ScanDocument> resumeDraft(ScanDocument draft) async {
    final latest = await databaseService.getDocumentById(draft.id) ?? draft;
    _activeDraft = latest;
    notifyListeners();
    return latest;
  }

  Future<ScanDocument> finalizeDocument(ScanDocument doc) async {
    final latest = await databaseService.getDocumentById(doc.id) ?? doc;
    final finalized = latest.copyWith(
      isDraft: false,
      updatedAt: DateTime.now(),
    );
    await databaseService.upsertDocument(finalized);
    if (_activeDraft?.id == finalized.id) {
      _activeDraft = null;
    }
    await refreshLibrary();
    return finalized;
  }

  /// Thêm một hoặc nhiều ảnh vào tài liệu.
  /// Nếu `alreadyCroppedByAi = true` (ảnh trả về từ ML Kit Document Scanner / VisionKit),
  /// giữ nguyên khung trang đã được AI cắt phẳng và chạy OCR kết hợp (Offline + AI).
  Future<ScanDocument> addImagesToDocument({
    required ScanDocument document,
    required List<String> sourceImagePaths,
    ScanFilterType defaultFilter = ScanFilterType.magicColor,
    bool alreadyCroppedByAi = false,
    bool runOcrImmediately = false,
  }) async {
    var currentDoc =
        await databaseService.getDocumentById(document.id) ?? document;
    final existingPages = List<ScanPage>.from(currentDoc.pages)
      ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

    final total = sourceImagePaths.length;
    if (total == 0) return currentDoc;

    // Xử lý song song 2 trang trên máy đủ mạnh (mỗi trang chạy trên Isolate riêng),
    // giữ nguyên thứ tự trang khi ghép lại.
    final workers = math.min(
      total,
      Platform.numberOfProcessors >= 6 ? 2 : 1,
    );
    final prepared = List<ScanPage?>.filled(total, null);
    var nextIndex = 0;
    var completed = 0;

    _setBusy(
      true,
      tr(
        'Đang làm phẳng & làm nét trang 1/$total...',
        'Flattening & enhancing page 1/$total...',
      ),
    );

    Future<void> worker() async {
      while (true) {
        final i = nextIndex++;
        if (i >= total) return;
        try {
          final origPath =
              await storageService.importOriginalImage(sourceImagePaths[i]);
          final detectedQuad = alreadyCroppedByAi
              ? CropQuad.fullPage()
              : await visionService.detectDocumentCorners(origPath);
          final pageId = _uuid.v4();
          final processedBytes = await visionService.processPageImage(
            originalImagePath: origPath,
            cropQuad: detectedQuad,
            rotationDegrees: 0,
            filter: defaultFilter,
          );
          final procPath =
              await storageService.saveProcessedBytes(pageId, processedBytes);

          OcrResult? ocr;
          if (runOcrImmediately) {
            ocr = await ocrService.recognizePageImage(
              procPath,
              enhanceHandwriting: true,
            );
          }

          prepared[i] = ScanPage(
            id: pageId,
            documentId: currentDoc.id,
            pageIndex: 0,
            originalImagePath: origPath,
            processedImagePath: procPath,
            cropQuad: detectedQuad,
            rotationDegrees: 0,
            filter: defaultFilter,
            ocrResult: ocr,
            updatedAt: DateTime.now(),
          );
        } catch (e) {
          _lastError = tr(
            'Lỗi khi thêm ảnh thứ ${i + 1}: $e',
            'Failed to add image ${i + 1}: $e',
          );
        }
        completed++;
        if (completed < total) {
          _setBusy(
            true,
            tr(
              'Đang làm phẳng & làm nét trang ${completed + 1}/$total...',
              'Flattening & enhancing page ${completed + 1}/$total...',
            ),
          );
        }
      }
    }

    try {
      await Future.wait(List.generate(workers, (_) => worker()));

      final newPages = <ScanPage>[];
      for (final page in prepared) {
        if (page == null) continue;
        newPages.add(page.copyWith(
          pageIndex: existingPages.length + newPages.length,
        ));
      }
      currentDoc = currentDoc.copyWith(
        pages: [...existingPages, ...newPages],
        updatedAt: DateTime.now(),
      );
      await databaseService.upsertDocument(currentDoc);

      if (!runOcrImmediately) {
        for (final page in newPages) {
          _enqueueOcr(page);
        }
      }
    } finally {
      _setBusy(false, null);
    }

    if (_activeDraft?.id == currentDoc.id) {
      _activeDraft = currentDoc;
    }
    await refreshLibrary();
    return currentDoc;
  }

  /// Chỉnh sửa không phá hủy một trang.
  Future<ScanPage> updatePageTransform({
    required ScanPage page,
    CropQuad? cropQuad,
    int? rotationDegrees,
    ScanFilterType? filter,
    List<PageAnnotation>? annotations,
    bool rerunOcr = true,
  }) async {
    _setBusy(true, 'Đang áp dụng chỉnh sửa & nhận dạng OCR...');
    try {
      final newQuad = cropQuad ?? page.cropQuad;
      final newRotation = (rotationDegrees ?? page.rotationDegrees) % 360;
      final newFilter = filter ?? page.filter;
      final newAnnotations = annotations ?? page.annotations;

      final processedBytes = await visionService.processPageImage(
        originalImagePath: page.originalImagePath,
        cropQuad: newQuad,
        rotationDegrees: newRotation,
        filter: newFilter,
      );

      final oldProcessed = page.processedImagePath;
      final newProcessedPath =
          await storageService.saveProcessedBytes(page.id, processedBytes);
      await storageService.deleteProcessedFileIfExists(oldProcessed);

      final updatedPage = page.copyWith(
        processedImagePath: newProcessedPath,
        cropQuad: newQuad,
        rotationDegrees: newRotation,
        filter: newFilter,
        annotations: newAnnotations,
        updatedAt: DateTime.now(),
      );

      await databaseService.upsertPage(updatedPage);
      // OCR lại chạy nền -> nút Áp dụng phản hồi gần như tức thì.
      if (rerunOcr) {
        _enqueueOcr(updatedPage, force: true);
      }
      await refreshLibrary();
      return updatedPage;
    } finally {
      _setBusy(false, null);
    }
  }

  /// Cho phép người dùng chỉnh sửa trực tiếp văn bản OCR hoặc chạy lại AI OCR.
  Future<ScanPage> updatePageOcrText({
    required ScanPage page,
    required String editedText,
  }) async {
    final normalized = OcrService.normalizeVietnameseText(editedText);
    final updatedOcr = OcrResult(
      fullText: normalized,
      boxes: page.ocrResult?.boxes ?? const [],
      recognizedAt: DateTime.now(),
      languageHint: 'vi-edited',
    );
    final updatedPage = page.copyWith(
      ocrResult: updatedOcr,
      updatedAt: DateTime.now(),
    );
    await databaseService.upsertPage(updatedPage);
    await refreshLibrary();
    return updatedPage;
  }

  /// Chạy lại AI OCR tăng cường (dành cho chữ viết tay & dấu Tiếng Việt mờ).
  Future<ScanPage> rerunPageAiOcr(ScanPage page) async {
    _setBusy(
      true,
      'Đang chạy AI OCR tăng cường (Tiếng Việt & Chữ viết tay)...',
    );
    try {
      final ocr = await ocrService.recognizePageImage(
        page.displayImagePath,
        enhanceHandwriting: true,
      );
      final updatedPage = page.copyWith(
        ocrResult: ocr,
        updatedAt: DateTime.now(),
      );
      await databaseService.upsertPage(updatedPage);
      await refreshLibrary();
      return updatedPage;
    } finally {
      _setBusy(false, null);
    }
  }

  Future<ScanPage> retakePage({
    required ScanPage oldPage,
    required String newSourceImagePath,
    bool alreadyCroppedByAi = false,
  }) async {
    _setBusy(true, 'Đang thay thế trang chụp lại...');
    try {
      final newOrigPath =
          await storageService.importOriginalImage(newSourceImagePath);
      final detectedQuad = alreadyCroppedByAi
          ? CropQuad.fullPage()
          : await visionService.detectDocumentCorners(newOrigPath);
      final processedBytes = await visionService.processPageImage(
        originalImagePath: newOrigPath,
        cropQuad: detectedQuad,
        rotationDegrees: 0,
        filter: alreadyCroppedByAi ? ScanFilterType.original : oldPage.filter,
      );
      final newProcPath =
          await storageService.saveProcessedBytes(oldPage.id, processedBytes);

      await storageService.deletePageFiles(
        originalPath: oldPage.originalImagePath,
        processedPath: oldPage.processedImagePath,
      );

      final replaced = oldPage.copyWith(
        originalImagePath: newOrigPath,
        processedImagePath: newProcPath,
        cropQuad: detectedQuad,
        rotationDegrees: 0,
        updatedAt: DateTime.now(),
      );
      await databaseService.upsertPage(replaced);
      _enqueueOcr(replaced, force: true);
      await refreshLibrary();
      return replaced;
    } finally {
      _setBusy(false, null);
    }
  }

  Future<ScanDocument> reorderPages(
    ScanDocument doc,
    int oldIndex,
    int newIndex,
  ) async {
    final fresh = await databaseService.getDocumentById(doc.id) ?? doc;
    final pages = List<ScanPage>.from(fresh.pages)
      ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));
    if (oldIndex < 0 || oldIndex >= pages.length) return fresh;
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final moved = pages.removeAt(oldIndex);
    pages.insert(newIndex.clamp(0, pages.length), moved);

    final reindexed = <ScanPage>[];
    for (int i = 0; i < pages.length; i++) {
      reindexed.add(pages[i].copyWith(pageIndex: i));
    }

    await databaseService.replaceDocumentPages(doc.id, reindexed);
    await refreshLibrary();
    return (await databaseService.getDocumentById(doc.id))!;
  }

  Future<ScanDocument?> deletePage(
    ScanDocument doc,
    ScanPage pageToDelete,
  ) async {
    await storageService.deletePageFiles(
      originalPath: pageToDelete.originalImagePath,
      processedPath: pageToDelete.processedImagePath,
    );
    final fresh = await databaseService.getDocumentById(doc.id) ?? doc;
    final remaining = fresh.pages.where((p) => p.id != pageToDelete.id).toList()
      ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

    if (remaining.isEmpty) {
      await deleteDocument(fresh);
      return null;
    }

    await databaseService.replaceDocumentPages(doc.id, remaining);
    await refreshLibrary();
    return databaseService.getDocumentById(doc.id);
  }

  Future<ScanDocument> updateDocumentMetadata({
    required ScanDocument doc,
    String? title,
    String? folder,
    List<String>? tags,
  }) async {
    final updated = doc.copyWith(
      title: title?.trim().isNotEmpty == true ? title!.trim() : doc.title,
      folder: folder ?? doc.folder,
      tags: tags ?? doc.tags,
      isDraft: false,
      updatedAt: DateTime.now(),
    );
    await databaseService.upsertDocument(updated);
    await refreshLibrary();
    return updated;
  }

  Future<void> deleteDocument(ScanDocument doc) async {
    for (final page in doc.pages) {
      await storageService.deletePageFiles(
        originalPath: page.originalImagePath,
        processedPath: page.processedImagePath,
      );
    }
    await storageService.deleteExportedFileIfExists(doc.lastExportedPdfPath);
    await databaseService.deleteDocument(doc.id);
    if (_activeDraft?.id == doc.id) {
      _activeDraft = null;
    }
    await refreshLibrary();
  }

  // ===========================================================================
  // XUẤT FILE, LƯU VÀO MÁY, IN ẤN & CHIA SẺ ĐA ỨNG DỤNG (Zalo, Gmail, Drive...)
  // ===========================================================================

  /// Tạo PDF nhiều trang có lớp chữ OCR Tiếng Việt và mở bảng Chia sẻ sang ứng dụng khác.
  Future<String> exportSearchablePdf({
    required ScanDocument document,
    PaperSizePreset paperSize = PaperSizePreset.a4,
    PdfQualityPreset quality = PdfQualityPreset.high,
    bool openShareSheet = true,
  }) async {
    _setBusy(true, 'Đang tạo tệp PDF nhiều trang chuẩn Tiếng Việt...');
    try {
      await _waitForPendingOcr(document.id);
      final latestDoc =
          await databaseService.getDocumentById(document.id) ?? document;
      final pdfBytes = await pdfService.buildSearchablePdf(
        document: latestDoc,
        paperSize: paperSize,
        quality: quality,
      );
      final savedPath =
          await storageService.saveExportedPdf(latestDoc.title, pdfBytes);
      // Mỗi lần xuất trước đây đều để lại 1 file PDF trong máy -> dọn bản cũ.
      if (latestDoc.lastExportedPdfPath != savedPath) {
        await storageService
            .deleteExportedFileIfExists(latestDoc.lastExportedPdfPath);
      }

      final updatedDoc = latestDoc.copyWith(
        isDraft: false,
        lastExportedPdfPath: savedPath,
        updatedAt: DateTime.now(),
      );
      await databaseService.upsertDocument(updatedDoc);
      await refreshLibrary();

      if (openShareSheet) {
        await Share.shareXFiles(
          [
            XFile(
              savedPath,
              mimeType: 'application/pdf',
              name: '${_safeFileName(latestDoc.title)}.pdf',
            ),
          ],
          subject: latestDoc.title,
          text: latestDoc.title,
          sharePositionOrigin: const Rect.fromLTWH(0, 0, 300, 300),
        );
      }
      return savedPath;
    } finally {
      _setBusy(false, null);
    }
  }

  /// Lưu trực tiếp tệp PDF vào thư mục người dùng chọn trên máy (Downloads / Files).
  Future<String?> savePdfToDeviceFolder({
    required ScanDocument document,
    PaperSizePreset paperSize = PaperSizePreset.a4,
    PdfQualityPreset quality = PdfQualityPreset.high,
  }) async {
    _setBusy(true, 'Đang chuẩn bị tệp PDF để lưu vào thiết bị...');
    try {
      await _waitForPendingOcr(document.id);
      final latestDoc =
          await databaseService.getDocumentById(document.id) ?? document;
      final pdfBytes = await pdfService.buildSearchablePdf(
        document: latestDoc,
        paperSize: paperSize,
        quality: quality,
      );
      final fileName = '${_safeFileName(latestDoc.title)}.pdf';
      // Trả về null khi người dùng HỦY (trước đây vẫn báo "Đã lưu" bằng đường dẫn nội bộ).
      return await FilePicker.platform.saveFile(
        dialogTitle: tr('Chọn nơi lưu tệp PDF', 'Choose where to save the PDF'),
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: pdfBytes,
      );
    } finally {
      _setBusy(false, null);
    }
  }

  /// Xem trước PDF trực quan hoặc In tài liệu qua trình in của hệ điều hành.
  Future<void> previewAndPrintPdf({
    required ScanDocument document,
    PaperSizePreset paperSize = PaperSizePreset.a4,
    PdfQualityPreset quality = PdfQualityPreset.high,
  }) async {
    if (isOcrPending(document.id)) {
      _setBusy(true, tr('Đang hoàn tất OCR...', 'Finishing OCR...'));
      try {
        await _waitForPendingOcr(document.id);
      } finally {
        _setBusy(false, null);
      }
    }
    final latestDoc =
        await databaseService.getDocumentById(document.id) ?? document;
    await Printing.layoutPdf(
      name: '${_safeFileName(latestDoc.title)}.pdf',
      onLayout: (_) => pdfService.buildSearchablePdf(
        document: latestDoc,
        paperSize: paperSize,
        quality: quality,
      ),
    );
  }

  /// Chia sẻ bộ ảnh JPG của các trang sang Zalo, Messenger, Gmail, Photos...
  Future<void> shareDocumentImages(ScanDocument document) async {
    final sorted = List<ScanPage>.from(document.pages)
      ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));
    final files = <XFile>[];
    for (int i = 0; i < sorted.length; i++) {
      final path = sorted[i].displayImagePath;
      if (File(path).existsSync()) {
        files.add(
          XFile(
            path,
            mimeType: 'image/jpeg',
            name: '${_safeFileName(document.title)}_trang_${i + 1}.jpg',
          ),
        );
      }
    }
    if (files.isEmpty) return;
    await Share.shareXFiles(
      files,
      subject: document.title,
      text: '${document.title} (${files.length} trang)',
      sharePositionOrigin: const Rect.fromLTWH(0, 0, 300, 300),
    );
  }

  /// Chia sẻ nội dung văn bản OCR qua các ứng dụng nhắn tin/email/ghi chú.
  Future<void> shareOcrText(String text, {String? subject}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await Share.share(
      trimmed,
      subject: subject ?? 'Văn bản OCR',
      sharePositionOrigin: const Rect.fromLTWH(0, 0, 300, 300),
    );
  }

  static String _safeFileName(String title) {
    final cleaned = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'Tai_lieu_scan' : cleaned;
  }

  // ===========================================================================
  // CÔNG CỤ PDF MỞ RỘNG (Nhập PDF, Gộp, Tách)
  // ===========================================================================

  Future<ScanDocument> importExistingPdf({
    required String pdfPath,
    required String customTitle,
    bool runOcr = true,
  }) async {
    _setBusy(true, 'Đang đọc và tách trang tệp PDF...');
    try {
      final pagePngs = await pdfService.rasterizeImportedPdf(pdfPath);
      final now = DateTime.now();
      final docId = _uuid.v4();
      final List<ScanPage> pages = [];

      for (int i = 0; i < pagePngs.length; i++) {
        _setBusy(
          true,
          'Đang nhập trang PDF ${i + 1}/${pagePngs.length}...',
        );
        final origPath =
            await storageService.saveOriginalBytes(pagePngs[i], ext: '.png');
        final pageId = _uuid.v4();
        pages.add(
          ScanPage(
            id: pageId,
            documentId: docId,
            pageIndex: i,
            originalImagePath: origPath,
            processedImagePath: origPath,
            cropQuad: CropQuad.fullPage(),
            rotationDegrees: 0,
            filter: ScanFilterType.original,
            ocrResult: runOcr
                ? null
                : OcrResult(
                    fullText: '',
                    boxes: const [],
                    recognizedAt: DateTime.now(),
                  ),
            updatedAt: DateTime.now(),
          ),
        );
      }

      final importedDoc = ScanDocument(
        id: docId,
        title: customTitle,
        folder: 'Tất cả tài liệu',
        tags: const ['PDF Nhập'],
        createdAt: now,
        updatedAt: now,
        isDraft: false,
        pages: pages,
      );
      await databaseService.upsertDocument(importedDoc);
      if (runOcr) {
        for (final page in pages) {
          _enqueueOcr(page);
        }
      }
      await refreshLibrary();
      return importedDoc;
    } finally {
      _setBusy(false, null);
    }
  }

  Future<ScanDocument> mergeDocuments({
    required List<ScanDocument> sourceDocuments,
    required String mergedTitle,
  }) async {
    _setBusy(true, 'Đang gộp ${sourceDocuments.length} tài liệu...');
    try {
      final now = DateTime.now();
      final newDocId = _uuid.v4();
      final List<ScanPage> mergedPages = [];
      int pageCounter = 0;

      for (final doc in sourceDocuments) {
        final fullDoc = await databaseService.getDocumentById(doc.id) ?? doc;
        final sorted = List<ScanPage>.from(fullDoc.pages)
          ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

        for (final srcPage in sorted) {
          final newOrigPath = await storageService
              .importOriginalImage(srcPage.originalImagePath);
          final newPageId = _uuid.v4();
          String? newProcPath;
          if (srcPage.processedImagePath != null) {
            newProcPath = await storageService
                .importOriginalImage(srcPage.processedImagePath!);
          }

          mergedPages.add(
            ScanPage(
              id: newPageId,
              documentId: newDocId,
              pageIndex: pageCounter++,
              originalImagePath: newOrigPath,
              processedImagePath: newProcPath,
              cropQuad: srcPage.cropQuad,
              rotationDegrees: srcPage.rotationDegrees,
              filter: srcPage.filter,
              ocrResult: srcPage.ocrResult,
              annotations: srcPage.annotations,
              updatedAt: DateTime.now(),
            ),
          );
        }
      }

      final mergedDoc = ScanDocument(
        id: newDocId,
        title: mergedTitle,
        folder: 'Tất cả tài liệu',
        tags: const ['Đã gộp'],
        createdAt: now,
        updatedAt: now,
        isDraft: false,
        pages: mergedPages,
      );
      await databaseService.upsertDocument(mergedDoc);
      await refreshLibrary();
      return mergedDoc;
    } finally {
      _setBusy(false, null);
    }
  }

  Future<ScanDocument> splitDocument({
    required ScanDocument sourceDocument,
    required List<int> selectedPageIndexes,
    required String newTitle,
  }) async {
    _setBusy(true, 'Đang tách ${selectedPageIndexes.length} trang...');
    try {
      final fullDoc =
          await databaseService.getDocumentById(sourceDocument.id) ??
              sourceDocument;
      final sorted = List<ScanPage>.from(fullDoc.pages)
        ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

      final now = DateTime.now();
      final newDocId = _uuid.v4();
      final List<ScanPage> splitPages = [];
      int idxCounter = 0;

      for (final pageIdx in selectedPageIndexes) {
        if (pageIdx < 0 || pageIdx >= sorted.length) continue;
        final srcPage = sorted[pageIdx];
        final newOrigPath =
            await storageService.importOriginalImage(srcPage.originalImagePath);
        String? newProcPath;
        if (srcPage.processedImagePath != null) {
          newProcPath = await storageService
              .importOriginalImage(srcPage.processedImagePath!);
        }

        splitPages.add(
          ScanPage(
            id: _uuid.v4(),
            documentId: newDocId,
            pageIndex: idxCounter++,
            originalImagePath: newOrigPath,
            processedImagePath: newProcPath,
            cropQuad: srcPage.cropQuad,
            rotationDegrees: srcPage.rotationDegrees,
            filter: srcPage.filter,
            ocrResult: srcPage.ocrResult,
            annotations: srcPage.annotations,
            updatedAt: DateTime.now(),
          ),
        );
      }

      final splitDoc = ScanDocument(
        id: newDocId,
        title: newTitle,
        folder: fullDoc.folder,
        tags: [...fullDoc.tags, 'Đã tách'],
        createdAt: now,
        updatedAt: now,
        isDraft: false,
        pages: splitPages,
      );
      await databaseService.upsertDocument(splitDoc);
      await refreshLibrary();
      return splitDoc;
    } finally {
      _setBusy(false, null);
    }
  }

  void _setBusy(bool value, String? message) {
    if (_isLoading == value && _busyMessage == message) return;
    _isLoading = value;
    _busyMessage = message;
    notifyListeners();
  }

  // ===========================================================================
  // OCR NỀN (BACKGROUND OCR QUEUE)
  // ===========================================================================

  void _enqueueOcr(ScanPage page, {bool force = false}) {
    if (_disposed) return;
    // Bỏ job cũ của cùng trang (ảnh đã thay đổi) để không OCR thừa.
    for (int i = _ocrQueue.length - 1; i >= 0; i--) {
      if (_ocrQueue[i].pageId == page.id) {
        final removed = _ocrQueue.removeAt(i);
        _decrementPendingOcr(removed.documentId, notify: false);
      }
    }
    _ocrQueue.add(
      _OcrJob(
        documentId: page.documentId,
        pageId: page.id,
        imagePath: page.displayImagePath,
        force: force,
      ),
    );
    _ocrPendingByDoc[page.documentId] =
        (_ocrPendingByDoc[page.documentId] ?? 0) + 1;
    notifyListeners();
    unawaited(_runOcrWorker());
  }

  Future<void> _runOcrWorker() async {
    if (_ocrWorkerRunning) return;
    _ocrWorkerRunning = true;
    try {
      while (_ocrQueue.isNotEmpty && !_disposed) {
        final job = _ocrQueue.removeAt(0);
        try {
          await _processOcrJob(job);
        } catch (e) {
          debugPrint('Background OCR failed for ${job.pageId}: $e');
        } finally {
          _decrementPendingOcr(job.documentId);
        }
      }
    } finally {
      _ocrWorkerRunning = false;
    }
  }

  Future<void> _processOcrJob(_OcrJob job) async {
    final before = await _loadPage(job.documentId, job.pageId);
    if (before == null || before.displayImagePath != job.imagePath) return;
    if (!job.force && before.ocrResult != null) return;

    final ocr = await ocrService.recognizePageImage(
      job.imagePath,
      enhanceHandwriting: true,
    );

    // Đọc lại ngay trước khi ghi: tránh ghi đè chỉnh sửa người dùng làm trong lúc OCR.
    final latest = await _loadPage(job.documentId, job.pageId);
    if (latest == null || latest.displayImagePath != job.imagePath) return;
    if (latest.ocrResult?.recognizedAt != before.ocrResult?.recognizedAt) {
      return;
    }
    await databaseService.upsertPage(latest.copyWith(ocrResult: ocr));
    if (!_documentChanges.isClosed) {
      _documentChanges.add(job.documentId);
    }
    await refreshLibrary();
  }

  Future<ScanPage?> _loadPage(String documentId, String pageId) async {
    final doc = await databaseService.getDocumentById(documentId);
    return doc?.pages.firstWhereOrNull((p) => p.id == pageId);
  }

  void _decrementPendingOcr(String documentId, {bool notify = true}) {
    final left = (_ocrPendingByDoc[documentId] ?? 1) - 1;
    if (left <= 0) {
      _ocrPendingByDoc.remove(documentId);
      final waiters = _ocrWaiters.remove(documentId) ?? const [];
      for (final c in waiters) {
        if (!c.isCompleted) c.complete();
      }
    } else {
      _ocrPendingByDoc[documentId] = left;
    }
    if (notify) notifyListeners();
  }

  /// Chờ OCR nền của tài liệu xong (dùng trước khi xuất PDF để có lớp chữ tìm kiếm được).
  Future<void> _waitForPendingOcr(String documentId) async {
    if (!isOcrPending(documentId)) return;
    _busyMessage = tr(
      'Đang hoàn tất nhận dạng chữ (OCR) trước khi xuất...',
      'Finishing text recognition (OCR) before export...',
    );
    notifyListeners();
    final c = Completer<void>();
    _ocrWaiters.putIfAbsent(documentId, () => <Completer<void>>[]).add(c);
    await c.future.timeout(const Duration(minutes: 3), onTimeout: () {});
  }
}

class _OcrJob {
  final String documentId;
  final String pageId;
  final String imagePath;
  final bool force;

  const _OcrJob({
    required this.documentId,
    required this.pageId,
    required this.imagePath,
    required this.force,
  });
}
