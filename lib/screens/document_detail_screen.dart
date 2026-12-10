import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/scan_models.dart';
import '../state/app_state.dart';
import '../theme/stitch_theme.dart';
import '../widgets/nova.dart';
import '../widgets/scan_image.dart';
import 'page_editor_screen.dart';
import 'scanner_screen.dart';

/// Chi tiết tài liệu – giao diện Nova:
/// - Thanh tiêu đề kính (đổi tên / thư mục / thẻ), dải trạng thái OCR nền.
/// - Tab "Trang": thẻ trang kéo thả đổi thứ tự, sửa/lọc, OCR lại, quét lại, xóa.
/// - Tab "Văn bản AI": tìm trong văn bản, thống kê, sao chép / chia sẻ / xuất TXT.
/// - Bảng Xuất: PDF (khổ giấy + chất lượng) / ảnh JPG / văn bản, lưu máy, in.
class DocumentDetailScreen extends StatefulWidget {
  final AppState appState;
  final ScanDocument initialDocument;

  const DocumentDetailScreen({
    super.key,
    required this.appState,
    required this.initialDocument,
  });

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  final ImagePicker _picker = ImagePicker();
  late ScanDocument _doc;
  int _tab = 0;
  String _ocrQuery = '';
  bool _busyAction = false;

  StreamSubscription<String>? _docChangesSub;
  Timer? _reloadDebounce;

  AppState get _app => widget.appState;
  String _tr(String vi, String en) => _app.tr(vi, en);

  List<ScanPage> get _sortedPages => List<ScanPage>.from(_doc.pages)
    ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

  @override
  void initState() {
    super.initState();
    _doc = widget.initialDocument;
    // Tự làm mới khi OCR nền nhận dạng xong từng trang.
    _docChangesSub = _app.documentChanges.listen((docId) {
      if (docId != _doc.id) return;
      _reloadDebounce?.cancel();
      _reloadDebounce =
          Timer(const Duration(milliseconds: 150), () => _reloadDoc());
    });
  }

  @override
  void dispose() {
    _docChangesSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Chặn bấm liên tiếp vào các hành động nặng (quét/xuất) gây chạy chồng.
  Future<void> _guard(Future<void> Function() action) async {
    if (_busyAction) return;
    _busyAction = true;
    try {
      await action();
    } finally {
      _busyAction = false;
    }
  }

  // ===========================================================================
  // HÀNH ĐỘNG
  // ===========================================================================

  Future<void> _reloadDoc() async {
    final fresh = await _app.databaseService.getDocumentById(_doc.id);
    if (fresh != null && mounted) setState(() => _doc = fresh);
  }

  Future<void> _scanMorePages() => _guard(() async {
        List<String>? captured = await _app.launchNativeAiScanner(maxPages: 20);
        var usedFallback = false;
        if (captured == null && mounted) {
          usedFallback = true;
          captured = await Navigator.of(context).push<List<String>>(
            MaterialPageRoute(builder: (_) => ScannerScreen(isVi: _app.isVi)),
          );
        }
        if (captured == null || captured.isEmpty || !mounted) return;
        final updated = await _app.addImagesToDocument(
          document: _doc,
          sourceImagePaths: captured,
          alreadyCroppedByAi: !usedFallback,
        );
        if (mounted) setState(() => _doc = updated);
      });

  Future<void> _importMoreImages() => _guard(() async {
        final picked = await _picker.pickMultiImage();
        if (picked.isEmpty || !mounted) return;
        final updated = await _app.addImagesToDocument(
          document: _doc,
          sourceImagePaths: picked.map((e) => e.path).toList(),
        );
        if (mounted) setState(() => _doc = updated);
      });

  Future<void> _retakePage(ScanPage page) => _guard(() async {
        List<String>? captured = await _app.launchNativeAiScanner(maxPages: 1);
        var usedFallback = false;
        if (captured == null && mounted) {
          usedFallback = true;
          captured = await Navigator.of(context).push<List<String>>(
            MaterialPageRoute(
              builder: (_) =>
                  ScannerScreen(isVi: _app.isVi, singleShotMode: true),
            ),
          );
        }
        if (captured == null || captured.isEmpty || !mounted) return;
        await _app.retakePage(
          oldPage: page,
          newSourceImagePath: captured.first,
          alreadyCroppedByAi: !usedFallback,
        );
        await _reloadDoc();
      });

  Future<void> _openPageEditor(ScanPage page) async {
    await Navigator.of(context).push<ScanPage>(
      MaterialPageRoute(
        builder: (_) => PageEditorScreen(appState: _app, initialPage: page),
      ),
    );
    await _reloadDoc();
  }

  Future<void> _rerunOcr(ScanPage page) async {
    await _app.rerunPageAiOcr(page);
    await _reloadDoc();
    _toast(_tr(
      'Đã đọc lại chữ trang ${page.pageIndex + 1}.',
      'Re-read text on page ${page.pageIndex + 1}.',
    ));
  }

  Future<void> _editPageOcr(ScanPage page) async {
    final ctrl = TextEditingController(text: page.ocrResult?.fullText ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr(
          'Sửa văn bản – Trang ${page.pageIndex + 1}',
          'Edit text – Page ${page.pageIndex + 1}',
        )),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: ctrl,
            maxLines: 12,
            minLines: 6,
            style: const TextStyle(color: N.ink, height: 1.45),
            decoration: InputDecoration(
              hintText: _tr('Nhập văn bản...', 'Type text...'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              _tr('Hủy', 'Cancel'),
              style: const TextStyle(color: N.inkMuted),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: Text(_tr('Lưu', 'Save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || !mounted) return;
    await _app.updatePageOcrText(page: page, editedText: saved);
    await _reloadDoc();
    _toast(_tr('Đã lưu văn bản.', 'Text saved.'));
  }

  Future<void> _deletePage(ScanPage page) async {
    HapticFeedback.selectionClick();
    final last = _doc.pages.length <= 1;
    final ok = await showNovaConfirm(
      context,
      title: _tr(
        'Xóa trang ${page.pageIndex + 1}?',
        'Delete page ${page.pageIndex + 1}?',
      ),
      message: last
          ? _tr(
              'Đây là trang cuối cùng – tài liệu cũng sẽ bị xóa. Không thể hoàn tác.',
              'This is the last page – the document will be deleted too. This cannot be undone.',
            )
          : _tr(
              'Ảnh gốc và ảnh đã xử lý của trang này sẽ bị xóa vĩnh viễn.',
              'The original and processed images of this page will be permanently deleted.',
            ),
      confirmLabel: _tr('Xóa', 'Delete'),
      cancelLabel: _tr('Hủy', 'Cancel'),
    );
    if (!ok || !mounted) return;
    final updated = await _app.deletePage(_doc, page);
    if (!mounted) return;
    if (updated == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _doc = updated);
    }
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final local = _sortedPages;
    final target = oldIndex < newIndex ? newIndex - 1 : newIndex;
    if (target == oldIndex) return;
    // Cập nhật lạc quan: thẻ nằm ngay vị trí mới, không bị giật về chỗ cũ.
    final moved = local.removeAt(oldIndex);
    local.insert(target.clamp(0, local.length), moved);
    setState(() {
      _doc = _doc.copyWith(
        pages: [
          for (int i = 0; i < local.length; i++)
            local[i].copyWith(pageIndex: i),
        ],
      );
    });
    final updated = await _app.reorderPages(_doc, oldIndex, newIndex);
    if (mounted) setState(() => _doc = updated);
  }

  Future<void> _copyAllText() async {
    final text = _doc.combinedOcrText.trim();
    if (text.isEmpty) {
      _toast(_tr('Chưa có văn bản để sao chép.', 'No text to copy yet.'));
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    _toast(_tr('Đã sao chép toàn bộ văn bản.', 'All text copied.'));
  }

  Future<void> _exportTxt() async {
    final text = _doc.combinedOcrText.trim();
    if (text.isEmpty) {
      _toast(_tr('Chưa có văn bản để xuất.', 'No text to export yet.'));
      return;
    }
    final tempDir = await getTemporaryDirectory();
    final safeName = _doc.title
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(' ', '_');
    final file = File('${tempDir.path}/$safeName.txt');
    await file.writeAsString(text, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/plain')],
      subject: _doc.title,
      sharePositionOrigin: const Rect.fromLTWH(0, 0, 300, 300),
    );
  }

  Future<void> _editMetadata() async {
    final titleCtrl = TextEditingController(text: _doc.title);
    final tagsCtrl = TextEditingController(text: _doc.tags.join(', '));
    final folders = _app.availableFolders;
    var folder = folders.contains(_doc.folder) ? _doc.folder : folders.first;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            18 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tr('Thông tin tài liệu', 'Document info'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: N.ink,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: N.ink),
                decoration: InputDecoration(
                  labelText: _tr('Tên tài liệu', 'Title'),
                  prefixIcon: const Icon(Icons.title_rounded),
                ),
              ),
              const SizedBox(height: 14),
              NovaLabel(_tr('Thư mục', 'Folder')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: folders
                    .map(
                      (f) => NovaChip(
                        label: f,
                        selected: f == folder,
                        onTap: () => setSheet(() => folder = f),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: tagsCtrl,
                style: const TextStyle(color: N.ink),
                decoration: InputDecoration(
                  labelText: _tr(
                    'Thẻ (cách nhau bằng dấu phẩy)',
                    'Tags (comma separated)',
                  ),
                  hintText:
                      _tr('VD: Thuế 2026, Quan trọng', 'e.g. Tax, Important'),
                  prefixIcon: const Icon(Icons.sell_outlined),
                ),
              ),
              const SizedBox(height: 18),
              NeonButton(
                expand: true,
                icon: Icons.check_rounded,
                label: _tr('Lưu thay đổi', 'Save changes'),
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        ),
      ),
    );

    final title = titleCtrl.text;
    final tagsText = tagsCtrl.text;
    titleCtrl.dispose();
    tagsCtrl.dispose();
    if (saved != true || !mounted) return;

    final tags = tagsText
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final updated = await _app.updateDocumentMetadata(
      doc: _doc,
      title: title,
      folder: folder,
      tags: tags,
    );
    if (mounted) setState(() => _doc = updated);
  }

  Future<void> _showExportSheet() async {
    var format = 0; // 0 PDF, 1 JPG, 2 TXT
    var paper = PaperSizePreset.a4;
    var quality = PdfQualityPreset.high;

    String paperLabel(PaperSizePreset p) {
      switch (p) {
        case PaperSizePreset.autoFit:
          return _tr('Tự động', 'Auto');
        case PaperSizePreset.a4:
          return 'A4';
        case PaperSizePreset.letter:
          return 'Letter';
        case PaperSizePreset.legal:
          return 'Legal';
        case PaperSizePreset.receipt:
          return _tr('Hóa đơn 80mm', 'Receipt 80mm');
      }
    }

    String qualityLabel(PdfQualityPreset q) {
      switch (q) {
        case PdfQualityPreset.high:
          return _tr('In 300 DPI', 'Print 300 DPI');
        case PdfQualityPreset.medium:
          return _tr('Cân bằng', 'Balanced');
        case PdfQualityPreset.compressed:
          return _tr('Nhẹ', 'Small');
      }
    }

    Future<void> share() async {
      if (format == 0) {
        await _app.exportSearchablePdf(
          document: _doc,
          paperSize: paper,
          quality: quality,
        );
        await _reloadDoc();
      } else if (format == 1) {
        await _app.shareDocumentImages(_doc);
      } else {
        final text = _doc.combinedOcrText.trim();
        if (text.isEmpty) {
          _toast(_tr('Chưa có văn bản để chia sẻ.', 'No text to share yet.'));
          return;
        }
        await _app.shareOcrText(text, subject: _doc.title);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Widget formatTile(int idx, IconData icon, String title, String sub) {
            final sel = format == idx;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setSheet(() => format = idx);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: sel
                        ? N.neonViolet.withValues(alpha: 0.16)
                        : N.panelHi.withValues(alpha: 0.7),
                    border: Border.all(
                      color: sel ? N.neonViolet : N.stroke,
                      width: sel ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(icon, color: sel ? N.neonCyan : N.inkMuted),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: sel ? N.ink : N.inkMuted,
                        ),
                      ),
                      Text(
                        sub,
                        style: const TextStyle(fontSize: 10.5, color: N.inkDim),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tr('Xuất & chia sẻ', 'Export & share'),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: N.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_doc.title} · ${_doc.pageCount} ${_tr('trang', 'pages')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: N.inkMuted),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      formatTile(0, Icons.picture_as_pdf_rounded, 'PDF',
                          _tr('Có lớp chữ', 'Searchable')),
                      const SizedBox(width: 10),
                      formatTile(1, Icons.collections_rounded, 'JPG',
                          '${_doc.pageCount} ${_tr('ảnh', 'images')}'),
                      const SizedBox(width: 10),
                      formatTile(2, Icons.notes_rounded, _tr('Văn bản', 'Text'),
                          'OCR'),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: format != 0
                        ? const SizedBox(width: double.infinity)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 18),
                              NovaLabel(_tr('Khổ giấy', 'Paper size')),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: PaperSizePreset.values
                                    .map((p) => NovaChip(
                                          label: paperLabel(p),
                                          selected: p == paper,
                                          onTap: () =>
                                              setSheet(() => paper = p),
                                        ))
                                    .toList(),
                              ),
                              const SizedBox(height: 14),
                              NovaLabel(_tr('Chất lượng', 'Quality')),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: PdfQualityPreset.values
                                    .map((q) => NovaChip(
                                          label: qualityLabel(q),
                                          selected: q == quality,
                                          accent: N.neonCyan,
                                          onTap: () =>
                                              setSheet(() => quality = q),
                                        ))
                                    .toList(),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 20),
                  NeonButton(
                    expand: true,
                    icon: Icons.ios_share_rounded,
                    label: _tr('Chia sẻ', 'Share'),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _guard(share);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (format == 0) ...[
                        Expanded(
                          child: GhostButton(
                            expand: true,
                            icon: Icons.download_rounded,
                            label: _tr('Lưu máy', 'Save'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _guard(() async {
                                final path = await _app.savePdfToDeviceFolder(
                                  document: _doc,
                                  paperSize: paper,
                                  quality: quality,
                                );
                                if (path != null) {
                                  _toast(_tr('Đã lưu PDF.', 'PDF saved.'));
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GhostButton(
                            expand: true,
                            icon: Icons.print_rounded,
                            label: _tr('In', 'Print'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _guard(() => _app.previewAndPrintPdf(
                                    document: _doc,
                                    paperSize: paper,
                                    quality: quality,
                                  ));
                            },
                          ),
                        ),
                      ] else
                        Expanded(
                          child: GhostButton(
                            expand: true,
                            icon: Icons.copy_all_rounded,
                            label: _tr('Sao chép chữ', 'Copy text'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _copyAllText();
                            },
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.shield_rounded,
                          size: 14, color: N.neonLime),
                      const SizedBox(width: 6),
                      Text(
                        _tr('Xử lý 100% trên thiết bị',
                            'Processed 100% on-device'),
                        style: const TextStyle(fontSize: 11.5, color: N.inkDim),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // GIAO DIỆN
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: N.void1,
      body: NovaBackground(
        showGrid: false,
        child: ListenableBuilder(
          listenable: _app,
          builder: (context, _) {
            return Stack(
              children: [
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      _buildHeader(),
                      _buildOcrIndicator(),
                      _buildTabs(),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          child: _tab == 0
                              ? KeyedSubtree(
                                  key: const ValueKey('pages'),
                                  child: _buildPagesTab(),
                                )
                              : KeyedSubtree(
                                  key: const ValueKey('text'),
                                  child: _buildTextTab(),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomBar(),
                ),
                NovaBusyOverlay(
                  visible: _app.isLoading,
                  message:
                      _app.busyMessage ?? _tr('Đang xử lý...', 'Processing...'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          NovaIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: _tr('Quay lại', 'Back'),
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _editMetadata,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _doc.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: N.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.edit_rounded,
                            size: 15, color: N.inkDim),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _doc.isDraft ? N.neonAmber : N.neonLime,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${_doc.pageCount} ${_tr('trang', 'pages')} · ${_doc.folder}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: N.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_doc.isDraft) ...[
            NovaIconButton(
              icon: Icons.check_rounded,
              tooltip: _tr('Lưu vào thư viện', 'Save to library'),
              color: N.neonLime,
              onTap: () async {
                final saved = await _app.finalizeDocument(_doc);
                if (!mounted) return;
                setState(() => _doc = saved);
                _toast(_tr('Đã lưu vào thư viện.', 'Saved to library.'));
              },
            ),
            const SizedBox(width: 8),
          ],
          NovaIconButton(
            icon: Icons.ios_share_rounded,
            tooltip: _tr('Xuất & chia sẻ', 'Export & share'),
            onTap: _showExportSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildOcrIndicator() {
    final pending = _app.pendingOcrCount(_doc.id);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: pending == 0
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: Row(
                children: [
                  const NovaSpinner(size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr(
                        'AI đang đọc chữ nền – còn $pending trang',
                        'AI reading text in background – $pending page(s) left',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: N.neonCyan,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildTabs() {
    Widget tab(int idx, IconData icon, String label) {
      final sel = _tab == idx;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_tab == idx) return;
            HapticFeedback.selectionClick();
            setState(() => _tab = idx);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: sel ? StitchTheme.auroraSoft : null,
              boxShadow: sel
                  ? [
                      BoxShadow(
                        color: N.neonViolet.withValues(alpha: 0.35),
                        blurRadius: 14,
                        spreadRadius: -4,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: sel ? Colors.white : N.inkMuted),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : N.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: N.panel.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: N.stroke),
        ),
        child: Row(
          children: [
            tab(0, Icons.grid_view_rounded,
                '${_tr('Trang', 'Pages')} · ${_doc.pageCount}'),
            tab(1, Icons.auto_awesome_rounded, _tr('Văn bản AI', 'AI Text')),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB TRANG
  // ---------------------------------------------------------------------------

  Widget _buildPagesTab() {
    final pages = _sortedPages;
    final bottomPad = 110 + MediaQuery.paddingOf(context).bottom;

    if (pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _tr(
              'Tài liệu chưa có trang nào. Bấm "Quét thêm" hoặc "Thêm ảnh".',
              'No pages yet. Tap "Scan more" or "Add photos".',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: N.inkMuted),
          ),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPad),
      itemCount: pages.length,
      buildDefaultDragHandles: false,
      header: _doc.tags.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _doc.tags
                    .map((t) => NovaChip(
                          label: '#$t',
                          onTap: _editMetadata,
                        ))
                    .toList(),
              ),
            ),
      onReorderStart: (_) => HapticFeedback.mediumImpact(),
      onReorder: _onReorder,
      proxyDecorator: (child, _, anim) => AnimatedBuilder(
        animation: anim,
        builder: (context, child) => Transform.scale(
          scale: 1 + 0.03 * anim.value,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: N.neonViolet.withValues(alpha: 0.4 * anim.value),
                  blurRadius: 28,
                ),
              ],
            ),
            child: child,
          ),
        ),
        child: child,
      ),
      itemBuilder: (context, index) {
        final page = pages[index];
        return Padding(
          key: ValueKey(page.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: ReorderableDelayedDragStartListener(
            index: index,
            child: _buildPageCard(page, index),
          ),
        );
      },
    );
  }

  Widget _buildPageCard(ScanPage page, int index) {
    final text = page.ocrResult?.fullText.trim() ?? '';
    final ocrWaiting = page.ocrResult == null && _app.isOcrPending(_doc.id);

    return GlassCard(
      padding: const EdgeInsets.all(12),
      onTap: () => _openPageEditor(page),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 84,
            height: 112,
            padding: const EdgeInsets.all(1.2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: StitchTheme.aurora,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ScanImage(
                    path: page.displayImagePath,
                    width: 82,
                    height: 110,
                    fallbackIcon: Icons.broken_image_outlined,
                  ),
                  if (page.annotations.isNotEmpty)
                    Positioned(
                      top: 5,
                      right: 5,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: N.neonMagenta,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.draw_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GradientText(
                      '${_tr('TRANG', 'PAGE')} ${(index + 1).toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _app.isVi ? page.filter.label : page.filter.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: N.inkDim),
                      ),
                    ),
                    const Spacer(),
                    ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          color: N.inkDim,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: ocrWaiting
                      ? Row(
                          children: [
                            const NovaSpinner(size: 12),
                            const SizedBox(width: 6),
                            Text(
                              _tr('Đang đọc chữ…', 'Reading text…'),
                              style: const TextStyle(
                                fontSize: 12,
                                color: N.neonCyan,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          text.isEmpty
                              ? _tr('Không phát hiện chữ', 'No text detected')
                              : text.replaceAll(RegExp(r'\s+'), ' '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: text.isEmpty ? N.inkDim : N.inkMuted,
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _miniAction(Icons.tune_rounded, _tr('Sửa', 'Edit'),
                        () => _openPageEditor(page)),
                    const SizedBox(width: 6),
                    _miniAction(Icons.auto_awesome_rounded, 'OCR',
                        () => _rerunOcr(page)),
                    const SizedBox(width: 6),
                    _miniAction(Icons.replay_rounded, _tr('Chụp lại', 'Retake'),
                        () => _retakePage(page)),
                    const Spacer(),
                    InkWell(
                      onTap: () => _deletePage(page),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: N.neonRed.withValues(alpha: 0.1),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: N.neonRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniAction(IconData icon, String label, VoidCallback onTap) {
    return Flexible(
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: N.panelHi,
              border: Border.all(color: N.stroke),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: N.primary),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: N.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB VĂN BẢN AI
  // ---------------------------------------------------------------------------

  Widget _buildTextTab() {
    final pages = _sortedPages;
    final fullText = _doc.combinedOcrText.trim();
    final words = fullText.isEmpty
        ? 0
        : fullText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final q = _ocrQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? pages
        : pages
            .where(
                (p) => (p.ocrResult?.fullText ?? '').toLowerCase().contains(q))
            .toList();
    final bottomPad = 110 + MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPad),
      children: [
        GlassCard(
          neonBorder: true,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  _textStat('$words', _tr('từ', 'words'), N.neonCyan),
                  _textStat('${fullText.length}', _tr('ký tự', 'chars'),
                      N.neonViolet),
                  _textStat(
                    '${pages.where((p) => p.ocrResult?.hasText ?? false).length}/${pages.length}',
                    _tr('trang có chữ', 'pages w/ text'),
                    N.neonMagenta,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GhostButton(
                      expand: true,
                      icon: Icons.copy_all_rounded,
                      label: _tr('Sao chép', 'Copy'),
                      onPressed: fullText.isEmpty ? null : _copyAllText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GhostButton(
                      expand: true,
                      icon: Icons.description_outlined,
                      label: '.TXT',
                      onPressed: fullText.isEmpty ? null : _exportTxt,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GhostButton(
                      expand: true,
                      icon: Icons.send_rounded,
                      label: _tr('Gửi', 'Send'),
                      onPressed: fullText.isEmpty
                          ? null
                          : () =>
                              _app.shareOcrText(fullText, subject: _doc.title),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: N.panel.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: N.stroke),
          ),
          child: TextField(
            style: const TextStyle(color: N.ink),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: _tr('Tìm trong văn bản...', 'Find in text...'),
              prefixIcon: const Icon(Icons.search_rounded, color: N.inkMuted),
            ),
            onChanged: (v) => setState(() => _ocrQuery = v),
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              q.isEmpty
                  ? _tr('Chưa có trang nào.', 'No pages yet.')
                  : _tr('Không tìm thấy "$_ocrQuery".',
                      'No match for "$_ocrQuery".'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: N.inkMuted),
            ),
          )
        else
          ...filtered.map(_buildTextCard),
      ],
    );
  }

  Widget _textStat(String value, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 11, color: N.inkMuted)),
        ],
      ),
    );
  }

  Widget _buildTextCard(ScanPage page) {
    final text = page.ocrResult?.fullText.trim() ?? '';
    final waiting = page.ocrResult == null && _app.isOcrPending(_doc.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientText(
                  '${_tr('TRANG', 'PAGE')} ${(page.pageIndex + 1).toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _tr('Đọc lại chữ', 'Re-run OCR'),
                  icon: const Icon(Icons.refresh_rounded,
                      size: 19, color: N.inkMuted),
                  onPressed: () => _rerunOcr(page),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _tr('Sửa', 'Edit'),
                  icon: const Icon(Icons.edit_note_rounded,
                      size: 20, color: N.inkMuted),
                  onPressed: () => _editPageOcr(page),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _tr('Sao chép', 'Copy'),
                  icon: const Icon(Icons.content_copy_rounded,
                      size: 17, color: N.inkMuted),
                  onPressed: text.isEmpty
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: text));
                          HapticFeedback.lightImpact();
                          _toast(_tr(
                            'Đã sao chép trang ${page.pageIndex + 1}.',
                            'Copied page ${page.pageIndex + 1}.',
                          ));
                        },
                ),
              ],
            ),
            if (waiting)
              Row(
                children: [
                  const NovaSpinner(size: 12),
                  const SizedBox(width: 6),
                  Text(
                    _tr('Đang đọc chữ…', 'Reading text…'),
                    style: const TextStyle(fontSize: 12.5, color: N.neonCyan),
                  ),
                ],
              )
            else
              SelectableText(
                text.isEmpty
                    ? _tr('Không phát hiện chữ trên trang này.',
                        'No text detected on this page.')
                    : text,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: text.isEmpty ? N.inkDim : N.ink,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + inset),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            N.void1.withValues(alpha: 0),
            N.void1.withValues(alpha: 0.96)
          ],
          stops: const [0, 0.35],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GhostButton(
              expand: true,
              icon: Icons.add_photo_alternate_rounded,
              label: _tr('Thêm ảnh', 'Add'),
              onPressed: _importMoreImages,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GhostButton(
              expand: true,
              icon: Icons.document_scanner_rounded,
              label: _tr('Quét thêm', 'Scan'),
              onPressed: _scanMorePages,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: NeonButton(
              expand: true,
              compact: true,
              icon: Icons.ios_share_rounded,
              label: _tr('Xuất', 'Export'),
              onPressed: _showExportSheet,
            ),
          ),
        ],
      ),
    );
  }
}
