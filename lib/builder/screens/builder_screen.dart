import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/builder_provider.dart';
import '../services/builder_store.dart';
import '../widgets/builder_chat_panel.dart';
import '../widgets/live_preview.dart';

/// Builder screen: live preview on top, draggable divider, AI chat below.
/// The current project is saved to disk automatically and restored on open.
class BuilderScreen extends StatefulWidget {
  const BuilderScreen({super.key});

  @override
  State<BuilderScreen> createState() => _BuilderScreenState();
}

class _BuilderScreenState extends State<BuilderScreen> {
  late final BuilderProvider _provider;
  Timer? _saveTimer;
  bool _loaded = false;

  double _ratio = 0.55;
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    _provider = context.read<BuilderProvider>();
    _provider.addListener(_onProviderChanged);
    _restoreSaved();
  }

  @override
  void dispose() {
    _provider.removeListener(_onProviderChanged);
    _saveTimer?.cancel();
    if (_loaded) _saveNow();
    super.dispose();
  }

  Future<void> _restoreSaved() async {
    final p = _provider;
    if (!p.hasCode && p.messages.isEmpty) {
      final snap = await BuilderStore.load();
      if (snap != null && mounted && !p.hasCode && p.messages.isEmpty) {
        p.restore(html: snap.html, messages: snap.messages);
      }
    }
    _loaded = true;
    if (mounted) _onProviderChanged();
  }

  void _onProviderChanged() {
    if (!_loaded) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _saveNow);
  }

  void _saveNow() {
    final p = _provider;
    if (!p.hasCode && p.messages.isEmpty) {
      BuilderStore.delete();
    } else {
      BuilderStore.save(html: p.html, messages: List.of(p.messages));
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _doUndo(BuilderProvider p) {
    final ok = p.undo();
    _snack(ok ? 'Pichla version wapas aa gaya' : 'Undo ke liye kuch nahi hai');
  }

  Future<void> _confirmNew(BuilderProvider p) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = isDark ? Colors.white : Colors.black;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Naya project?'),
        content: const Text(
          'Abhi ka code aur chat hat jayega. Pakka naya shuru karna hai?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Nahi', style: TextStyle(color: fg)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Haan, naya', style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
    if (ok == true) {
      p.clear();
    }
  }

  void _showAllErrors(BuilderProvider p) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = isDark ? Colors.white : Colors.black;
    final Color bg = isDark ? Colors.black : Colors.white;
    final Color accent = fg;
    final Color onAccent = bg;
    final List<String> errors = List.of(p.previewErrors);
    final String joined = errors.join('\n\n');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final double maxH = MediaQuery.of(ctx).size.height * 0.7;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Preview errors (${errors.length})',
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: SingleChildScrollView(
                      child: SelectableText(
                        joined.isEmpty ? 'Koi error nahi' : joined,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: onAccent,
                          ),
                          icon: Icon(Icons.copy_rounded,
                              size: 18, color: onAccent),
                          label: Text('Copy sab',
                              style: TextStyle(color: onAccent)),
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: joined));
                            if (ctx.mounted) Navigator.pop(ctx);
                            _snack('Errors copy ho gaye');
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: fg.withOpacity(0.4)),
                          ),
                          onPressed: () {
                            p.clearPreviewErrors();
                            Navigator.pop(ctx);
                          },
                          child:
                              Text('Saaf karo', style: TextStyle(color: fg)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BuilderProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = isDark ? Colors.white : Colors.black;
    final Color bg = isDark ? Colors.black : Colors.white;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Builder',
          style: TextStyle(
            color: fg,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: p.hasCode ? () => setState(() => _reload++) : null,
          ),
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo_rounded),
            onPressed: p.canUndo ? () => _doUndo(p) : null,
          ),
          IconButton(
            tooltip: 'Naya',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _confirmNew(p),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double h = constraints.maxHeight;
            final double maxPreview = h - 190;
            final double hi = maxPreview < 90 ? 90.0 : maxPreview;
            final double previewH = (_ratio * h).clamp(90.0, hi).toDouble();

            return Column(
              children: [
                SizedBox(
                  height: previewH,
                  child: _buildPreviewSection(p, fg),
                ),
                _buildDivider(h, fg),
                const Expanded(child: BuilderChatPanel()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPreviewSection(BuilderProvider p, Color fg) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
            child: p.hasCode
                ? LivePreview(
                    html: p.html,
                    revision: p.revision + _reload * 100000,
                    onError: (msg) =>
                        context.read<BuilderProvider>().addPreviewError(msg),
                    onBlockedLink: (url) => _snack('Link blocked'),
                  )
                : Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: fg.withOpacity(0.2)),
                    ),
                    alignment: Alignment.center,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.web_rounded,
                              size: 36, color: fg.withOpacity(0.5)),
                          const SizedBox(height: 8),
                          Text(
                            'Preview yahan dikhega',
                            style: TextStyle(
                              color: fg.withOpacity(0.7),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        if (p.hasPreviewErrors) _buildErrorBanner(p),
      ],
    );
  }

  Widget _buildErrorBanner(BuilderProvider p) {
    final errors = p.previewErrors;
    final String last = errors.isEmpty ? '' : errors.last;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _showAllErrors(p),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 16, color: Colors.redAccent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${errors.length} error: $last\n(poora dekhne ke liye tap karo)',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded,
                size: 18, color: Colors.redAccent),
            onPressed: p.clearPreviewErrors,
          ),
        ],
      ),
    );
  }

  Widget _buildDivider(double totalHeight, Color fg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) {
        if (totalHeight <= 0) return;
        setState(() {
          _ratio = (_ratio + d.delta.dy / totalHeight)
              .clamp(0.2, 0.8)
              .toDouble();
        });
      },
      child: SizedBox(
        height: 24,
        width: double.infinity,
        child: Center(
          child: Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: fg.withOpacity(0.3),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }
}
