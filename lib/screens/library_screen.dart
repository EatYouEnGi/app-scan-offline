import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/scan_models.dart';
import '../services/database_service.dart';
import '../state/app_state.dart';
import '../theme/stitch_theme.dart';
import '../widgets/nova.dart';
import '../widgets/scan_image.dart';
import 'document_detail_screen.dart';
import 'onboarding_screen.dart';
import 'pdf_tools_screen.dart';
import 'scanner_screen.dart';

/// Trang chủ "Nova Command Center":
/// - Thanh thương hiệu + nút cài đặt.
/// - Thẻ điều khiển viền neon: thống kê kho & nút Quét AI.
/// - Tìm kiếm toàn văn OCR, chip thư mục, banner phiên quét dở.
/// - Danh sách tài liệu dạng thẻ kính, dock nổi có nút quét trung tâm phát sáng.
class LibraryScreen extends StatefulWidget {
  final AppState appState;

  const LibraryScreen({super.key, required this.appState});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();
  bool _scanInProgress = false;

  AppState get _app => widget.appState;
  String _tr(String vi, String en) => _app.tr(vi, en);

  static const String _allFolder = 'Tất cả tài liệu';

  @override
  void initState() {
    super.initState();
    _searchController.text = _app.searchQuery;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ===========================================================================
  // HÀNH ĐỘNG
  // ===========================================================================

  String _displayFolderName(String folder) {
    if (_app.isVi) return folder;
    switch (folder) {
      case _allFolder:
        return 'All documents';
      case 'Hóa đơn & Biên lai':
        return 'Receipts & Bills';
      case 'Hợp đồng & Pháp lý':
        return 'Contracts & Legal';
      case 'CCCD & Giấy tờ tùy thân':
        return 'IDs & Passports';
      case 'Tài liệu học tập':
        return 'Study & Notes';
      default:
        return folder;
    }
  }

  IconData _iconForFolder(String folder) {
    final lower = folder.toLowerCase();
    if (lower.contains('tất cả')) return Icons.all_inclusive_rounded;
    if (lower.contains('hóa đơn') || lower.contains('biên lai')) {
      return Icons.receipt_long_rounded;
    }
    if (lower.contains('hợp đồng')) return Icons.gavel_rounded;
    if (lower.contains('giấy tờ') || lower.contains('cccd')) {
      return Icons.badge_rounded;
    }
    if (lower.contains('học tập')) return Icons.auto_stories_rounded;
    return Icons.folder_rounded;
  }

  /// Chặn chạm đúp làm mở trình quét 2 lần.
  Future<void> _startAiScan() async {
    if (_scanInProgress) return;
    _scanInProgress = true;
    HapticFeedback.mediumImpact();
    try {
      List<String>? captured = await _app.launchNativeAiScanner(maxPages: 24);
      var usedFallback = false;
      if (captured == null && mounted) {
        usedFallback = true;
        captured = await Navigator.of(context).push<List<String>>(
          MaterialPageRoute(builder: (_) => ScannerScreen(isVi: _app.isVi)),
        );
      }
      if (captured == null || captured.isEmpty || !mounted) return;
      final doc = await _app.createDocumentFromImages(
        sourceImagePaths: captured,
        alreadyCroppedByAi: !usedFallback,
      );
      if (doc != null && mounted) _openDocument(doc);
    } finally {
      _scanInProgress = false;
    }
  }

  Future<void> _importImagesFromGallery() async {
    final picked = await _picker.pickMultiImage();
    if (picked.isEmpty || !mounted) return;
    final doc = await _app.createDocumentFromImages(
      sourceImagePaths: picked.map((x) => x.path).toList(),
    );
    if (doc != null && mounted) _openDocument(doc);
  }

  Future<void> _openDocument(ScanDocument doc) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DocumentDetailScreen(appState: _app, initialDocument: doc),
      ),
    );
  }

  void _openPdfTools() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfToolsScreen(appState: _app)),
    );
  }

  Future<void> _confirmDeleteDocument(ScanDocument doc) async {
    HapticFeedback.selectionClick();
    final ok = await showNovaConfirm(
      context,
      title: _tr('Xóa tài liệu?', 'Delete document?'),
      message: _tr(
        '"${doc.title}" (${doc.pageCount} trang) sẽ bị xóa vĩnh viễn khỏi máy. Không thể hoàn tác.',
        '"${doc.title}" (${doc.pageCount} pages) will be permanently deleted from this device. This cannot be undone.',
      ),
      confirmLabel: _tr('Xóa', 'Delete'),
      cancelLabel: _tr('Hủy', 'Cancel'),
    );
    if (ok) await _app.deleteDocument(doc);
  }

  Future<void> _showDocumentMenu(ScanDocument doc) async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                doc.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: N.ink,
                ),
              ),
              const SizedBox(height: 14),
              _sheetAction(
                ctx,
                icon: Icons.open_in_new_rounded,
                label: _tr('Mở tài liệu', 'Open document'),
                onTap: () => _openDocument(doc),
              ),
              _sheetAction(
                ctx,
                icon: Icons.picture_as_pdf_rounded,
                label: _tr('Chia sẻ PDF', 'Share PDF'),
                onTap: () => _app.exportSearchablePdf(document: doc),
              ),
              _sheetAction(
                ctx,
                icon: Icons.collections_rounded,
                label: _tr('Chia sẻ ảnh JPG', 'Share JPG images'),
                onTap: () => _app.shareDocumentImages(doc),
              ),
              _sheetAction(
                ctx,
                icon: Icons.delete_outline_rounded,
                label: _tr('Xóa tài liệu', 'Delete document'),
                color: N.neonRed,
                onTap: () => _confirmDeleteDocument(doc),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetAction(
    BuildContext ctx, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        onTap: () {
          Navigator.of(ctx).pop();
          onTap();
        },
        child: Row(
          children: [
            Icon(icon, color: color ?? N.primary, size: 21),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: color ?? N.ink,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: N.inkDim),
          ],
        ),
      ),
    );
  }

  void _openCreateFolderDialog() {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Thư mục mới', 'New folder')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: _tr('VD: Thuế 2026', 'e.g. Tax 2026'),
            prefixIcon: const Icon(Icons.create_new_folder_rounded),
          ),
          onSubmitted: (v) {
            _app.addCustomFolder(v);
            Navigator.of(ctx).pop();
          },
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
            onPressed: () {
              _app.addCustomFolder(controller.text);
              Navigator.of(ctx).pop();
            },
            child: Text(_tr('Tạo', 'Create')),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: _app,
        builder: (ctx, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const ScanDLogo(size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('Cài đặt', 'Settings'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: N.ink,
                            ),
                          ),
                          Text(
                            _tr(
                              'Mọi xử lý diễn ra 100% trên thiết bị',
                              'All processing stays 100% on-device',
                            ),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: N.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.translate_rounded),
                        title: Text(_tr('Ngôn ngữ', 'Language')),
                        trailing: SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'vi', label: Text('VI')),
                            ButtonSegment(value: 'en', label: Text('EN')),
                          ],
                          selected: {_app.languageCode},
                          onSelectionChanged: (s) =>
                              _app.setLanguageCode(s.first),
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.fingerprint_rounded,
                          color: N.primary,
                        ),
                        title:
                            Text(_tr('Khóa sinh trắc học', 'Biometric lock')),
                        subtitle: Text(
                          _tr(
                            'Face ID / vân tay khi mở kho tài liệu',
                            'Face ID / fingerprint to open the vault',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: N.inkMuted,
                          ),
                        ),
                        value: _app.biometricEnabled,
                        onChanged: (v) => _app.toggleBiometricLock(v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: const Icon(Icons.auto_awesome_motion_rounded),
                        title: Text(_tr('Xem giới thiệu', 'View intro')),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: N.inkDim,
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => OnboardingScreen(
                                appState: _app,
                                fromSettings: true,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Center(
                  child: Text(
                    'ScanD 2.0 • Nova',
                    style: TextStyle(fontSize: 11.5, color: N.inkDim),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // GIAO DIỆN
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _app,
      builder: (context, _) {
        if (_app.isLocked) return _buildLockedScreen();

        final bottomInset = MediaQuery.paddingOf(context).bottom;
        return Scaffold(
          backgroundColor: N.void1,
          body: NovaBackground(
            child: Stack(
              children: [
                SafeArea(
                  bottom: false,
                  child: CustomScrollView(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(child: _buildTopBar()),
                      SliverToBoxAdapter(child: _buildCommandCard()),
                      SliverToBoxAdapter(child: _buildSearch()),
                      SliverToBoxAdapter(child: _buildFolderChips()),
                      if (_app.recoverableDrafts.isNotEmpty)
                        SliverToBoxAdapter(child: _buildDraftBanner()),
                      ..._buildDocumentSlivers(),
                      SliverToBoxAdapter(
                        child: SizedBox(height: 120 + bottomInset),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12 + bottomInset,
                  child: _buildDock(),
                ),
                NovaBusyOverlay(
                  visible: _app.isLoading,
                  message:
                      _app.busyMessage ?? _tr('Đang xử lý...', 'Processing...'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 6),
      child: Row(
        children: [
          const ScanDLogo(size: 38),
          const SizedBox(width: 10),
          const ScanDWordmark(fontSize: 22),
          const Spacer(),
          NovaIconButton(
            icon: Icons.tune_rounded,
            tooltip: _tr('Cài đặt', 'Settings'),
            onTap: _openSettingsSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildCommandCard() {
    // Thống kê toàn kho, không bị ô tìm kiếm / thư mục làm về 0.
    final docs = _app.allDocuments;
    final pages = docs.fold<int>(0, (s, d) => s + d.pageCount);
    final reading = docs.any((d) => _app.isOcrPending(d.id));
    final hour = DateTime.now().hour;
    final greet = hour < 11
        ? _tr('Chào buổi sáng', 'Good morning')
        : hour < 18
            ? _tr('Chào buổi chiều', 'Good afternoon')
            : _tr('Chào buổi tối', 'Good evening');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: GlassCard(
        neonBorder: true,
        radius: 26,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              greet,
              style: const TextStyle(
                fontSize: 13,
                color: N.inkMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _tr(
                'Số hóa mọi giấy tờ\nchỉ trong một chạm.',
                'Digitize any paper\nin a single tap.',
              ),
              style: const TextStyle(
                fontSize: 24,
                height: 1.2,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: N.ink,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _stat('${docs.length}', _tr('tài liệu', 'docs'), N.neonCyan),
                const SizedBox(width: 10),
                _stat('$pages', _tr('trang', 'pages'), N.neonViolet),
                const SizedBox(width: 10),
                _stat(
                  reading ? 'AI' : '100%',
                  reading
                      ? _tr('đang đọc chữ', 'reading text')
                      : _tr('ngoại tuyến', 'offline'),
                  N.neonMagenta,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: NeonButton(
                    expand: true,
                    icon: Icons.document_scanner_rounded,
                    label: _tr('Quét AI', 'AI Scan'),
                    onPressed: _startAiScan,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: GhostButton(
                    expand: true,
                    icon: Icons.add_photo_alternate_rounded,
                    label: _tr('Nhập ảnh', 'Import'),
                    onPressed: _importImagesFromGallery,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, String label, Color accent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: accent.withValues(alpha: 0.08),
          border: Border.all(color: accent.withValues(alpha: 0.28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: accent,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: N.inkMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: N.panel.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: N.stroke),
        ),
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          style: const TextStyle(color: N.ink, fontSize: 14.5),
          decoration: InputDecoration(
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            hintText: _tr(
              'Tìm theo tên hoặc nội dung chữ...',
              'Search titles or text inside...',
            ),
            prefixIcon: const Icon(Icons.search_rounded, color: N.inkMuted),
            suffixIcon: _app.searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, color: N.inkMuted),
                    onPressed: () {
                      _searchController.clear();
                      _app.setSearchQuery('');
                    },
                  )
                : const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: N.neonViolet,
                    ),
                  ),
            suffixIconConstraints: const BoxConstraints(minWidth: 40),
          ),
          onChanged: _app.setSearchQuery,
        ),
      ),
    );
  }

  Widget _buildFolderChips() {
    final folders = _app.availableFolders;
    return SizedBox(
      height: 54,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        scrollDirection: Axis.horizontal,
        itemCount: folders.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == folders.length) {
            return NovaChip(
              label: _tr('Thư mục', 'Folder'),
              icon: Icons.add_rounded,
              onTap: _openCreateFolderDialog,
            );
          }
          final f = folders[i];
          return NovaChip(
            label: _displayFolderName(f),
            icon: _iconForFolder(f),
            selected: _app.selectedFolder == f,
            onTap: () => _app.setFolderFilter(f),
          );
        },
      ),
    );
  }

  Widget _buildDraftBanner() {
    final draft = _app.recoverableDrafts.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: GlassCard(
        tint: N.neonAmber.withValues(alpha: 0.08),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            const Icon(Icons.history_toggle_off_rounded, color: N.neonAmber),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tr('Phiên quét chưa hoàn tất', 'Unfinished scan'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: N.ink,
                    ),
                  ),
                  Text(
                    '${draft.title} • ${draft.pageCount} ${_tr('trang', 'pages')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: N.inkMuted),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _app.deleteDocument(draft),
              child: Text(
                _tr('Bỏ', 'Discard'),
                style: const TextStyle(color: N.inkMuted),
              ),
            ),
            NeonButton(
              compact: true,
              label: _tr('Mở lại', 'Resume'),
              onPressed: () async {
                final resumed = await _app.finalizeDocument(draft);
                if (mounted) _openDocument(resumed);
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDocumentSlivers() {
    final docs = _app.documents;
    final header = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        child: NovaLabel(
          _app.searchQuery.isNotEmpty
              ? _tr('Kết quả tìm kiếm', 'Search results')
              : _tr('Tài liệu gần đây', 'Recent documents'),
          trailing: Text(
            '${docs.length}',
            style: const TextStyle(
              color: N.inkMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );

    if (docs.isEmpty) {
      return [header, SliverToBoxAdapter(child: _buildEmptyState())];
    }

    final dateFmt = DateFormat('dd/MM/yyyy · HH:mm');
    final query = _app.searchQuery;
    return [
      header,
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) => _buildDocCard(docs[i], dateFmt, query),
        ),
      ),
    ];
  }

  Widget _buildDocCard(ScanDocument doc, DateFormat fmt, String query) {
    final firstPage = doc.pages.isNotEmpty ? doc.pages.first : null;
    final snippet = query.trim().isNotEmpty
        ? DatabaseService.extractMatchingOcrSnippet(doc, query)
        : null;
    final preview = snippet ??
        (doc.combinedOcrText.trim().isNotEmpty
            ? doc.combinedOcrText.trim().replaceAll(RegExp(r'\s+'), ' ')
            : null);
    final ocrPending = _app.isOcrPending(doc.id);

    return GlassCard(
      key: ValueKey(doc.id),
      padding: const EdgeInsets.all(12),
      onTap: () => _openDocument(doc),
      onLongPress: () => _showDocumentMenu(doc),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 86,
            padding: const EdgeInsets.all(1.2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              gradient: StitchTheme.aurora,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ScanImage(
                    path: firstPage?.displayImagePath,
                    width: 62,
                    height: 84,
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: N.void0.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${doc.pageCount}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doc.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: N.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${fmt.format(doc.updatedAt)} · ${_displayFolderName(doc.folder)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: N.inkDim),
                ),
                const SizedBox(height: 8),
                if (ocrPending)
                  Row(
                    children: [
                      const NovaSpinner(size: 12),
                      const SizedBox(width: 6),
                      Text(
                        _tr('AI đang đọc chữ…', 'AI reading text…'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: N.neonCyan,
                        ),
                      ),
                    ],
                  )
                else if (preview != null)
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: snippet != null ? N.neonAmber : N.inkMuted,
                    ),
                  )
                else
                  Text(
                    _tr('Chưa có chữ nhận dạng', 'No recognized text yet'),
                    style: const TextStyle(fontSize: 12, color: N.inkDim),
                  ),
                if (doc.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: doc.tags.take(3).map((t) {
                      return Text(
                        '#$t',
                        style: const TextStyle(
                          fontSize: 11,
                          color: N.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: _tr('Tùy chọn', 'Options'),
            onPressed: () => _showDocumentMenu(doc),
            icon: const Icon(Icons.more_vert_rounded, color: N.inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final searching = _app.searchQuery.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Column(
        children: [
          ScanDLogo(size: 92, animate: !searching),
          const SizedBox(height: 20),
          Text(
            searching
                ? _tr('Không tìm thấy kết quả', 'No matches found')
                : _tr('Kho tài liệu đang trống', 'Your vault is empty'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: N.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            searching
                ? _tr(
                    'Thử từ khóa khác – ScanD tìm cả trong nội dung chữ của từng trang, có dấu hoặc không dấu.',
                    'Try another keyword – ScanD searches the text inside every page, with or without diacritics.',
                  )
                : _tr(
                    'Bấm nút quét phát sáng bên dưới. AI tự bắt mép giấy, làm phẳng và đọc chữ ngay trên máy.',
                    'Tap the glowing scan button below. AI finds paper edges, flattens and reads text on-device.',
                  ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: N.inkMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDock() {
    final allSelected = _app.selectedFolder == _allFolder;
    return SizedBox(
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            top: 8,
            child: Container(
              decoration: BoxDecoration(
                color: N.panel.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: N.strokeHi),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _dockItem(
                    Icons.space_dashboard_rounded,
                    _tr('Thư viện', 'Library'),
                    allSelected,
                    () => _app.setFolderFilter(_allFolder),
                  ),
                  _dockItem(
                    Icons.photo_library_rounded,
                    _tr('Nhập', 'Import'),
                    false,
                    _importImagesFromGallery,
                  ),
                  const SizedBox(width: 76),
                  _dockItem(
                    Icons.picture_as_pdf_rounded,
                    _tr('Công cụ', 'Tools'),
                    false,
                    _openPdfTools,
                  ),
                  _dockItem(
                    Icons.tune_rounded,
                    _tr('Cài đặt', 'Settings'),
                    false,
                    _openSettingsSheet,
                  ),
                ],
              ),
            ),
          ),
          Positioned(top: -14, child: _ScanOrb(onTap: _startAiScan)),
        ],
      ),
    );
  }

  Widget _dockItem(
    IconData icon,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: active ? N.neonCyan : N.inkMuted),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? N.ink : N.inkDim,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLockedScreen() {
    return Scaffold(
      backgroundColor: N.void1,
      body: NovaBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 3),
                const ScanDLogo(size: 104, animate: true),
                const SizedBox(height: 28),
                const Icon(Icons.lock_rounded, color: N.neonCyan, size: 26),
                const SizedBox(height: 12),
                Text(
                  _tr('Kho tài liệu đã khóa', 'Vault locked'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: N.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _tr(
                    'Xác thực bằng Face ID, vân tay hoặc mật mã thiết bị để mở.',
                    'Authenticate with Face ID, fingerprint or device passcode.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: N.inkMuted, height: 1.5),
                ),
                const Spacer(flex: 4),
                NeonButton(
                  expand: true,
                  icon: Icons.fingerprint_rounded,
                  label: _tr('Mở khóa', 'Unlock'),
                  onPressed: () => _app.unlockWithBiometrics(),
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút quét trung tâm dạng "quả cầu năng lượng" có vầng sáng thở nhẹ.
class _ScanOrb extends StatefulWidget {
  final VoidCallback onTap;
  const _ScanOrb({required this.onTap});

  @override
  State<_ScanOrb> createState() => _ScanOrbState();
}

class _ScanOrbState extends State<_ScanOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_pulse.value);
          return Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: N.neonViolet.withValues(alpha: 0.35 + 0.25 * t),
                  blurRadius: 22 + 14 * t,
                  spreadRadius: -2,
                ),
                BoxShadow(
                  color: N.neonCyan.withValues(alpha: 0.18 + 0.15 * t),
                  blurRadius: 30,
                  offset: const Offset(-6, -4),
                ),
              ],
            ),
            child: child,
          );
        },
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: StitchTheme.aurora,
            ),
            child: InkWell(
              onTap: widget.onTap,
              customBorder: const CircleBorder(),
              child: Container(
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                child: const Icon(
                  Icons.document_scanner_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
