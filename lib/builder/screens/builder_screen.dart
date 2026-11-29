import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/aurora_background.dart';
import '../../widgets/glass_card.dart';
import '../widgets/live_preview.dart';

/// Step 1 of the Builder: a test screen. It shows a ready-made website in the
/// live preview, so we can check the mini browser works on your phone, that
/// JavaScript runs, and that errors are caught.
/// The AI chat panel arrives in Step 2 (this file will be replaced then).
class BuilderScreen extends StatefulWidget {
  const BuilderScreen({super.key});

  @override
  State<BuilderScreen> createState() => _BuilderScreenState();
}

class _BuilderScreenState extends State<BuilderScreen> {
  String _html = _demoPage;
  int _revision = 0;
  final List<String> _errors = [];
  String? _blockedLink;

  // ---------- Callbacks from the preview ----------

  void _onError(String message) {
    if (!mounted) return;
    setState(() => _errors.add(message));
  }

  void _onBlockedLink(String url) {
    if (!mounted) return;
    setState(() => _blockedLink = url);
  }

  void _show(String html) {
    setState(() {
      _errors.clear();
      _blockedLink = null;
      _html = html;
      _revision++;
    });
  }

  void _reload() {
    setState(() {
      _errors.clear();
      _blockedLink = null;
      _revision++;
    });
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(isDark),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.glassBorder(isDark)),
                    ),
                    child: LivePreview(
                      html: _html,
                      revision: _revision,
                      radius: 19,
                      onError: _onError,
                      onBlockedLink: _onBlockedLink,
                    ),
                  ),
                ),
              ),
              _buildToolbar(isDark),
              if (_blockedLink != null) _buildBlockedNote(isDark),
              if (_errors.isNotEmpty) _buildErrors(isDark),
              Expanded(flex: 2, child: _buildComingSoon(isDark)),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Top bar ----------

  Widget _buildTopBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: GlassCard(
              radius: 22,
              padding: EdgeInsets.zero,
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Builder',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary(isDark),
                  ),
                ),
                Text(
                  'Step 1: preview test',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary(isDark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }

  // ---------- Buttons under the preview ----------

  Widget _buildToolbar(bool isDark) {
    Widget button(String label, IconData icon, VoidCallback onTap) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: OutlinedButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 18),
            label: Text(label, style: const TextStyle(fontSize: 13)),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textPrimary(isDark),
              side: BorderSide(color: AppTheme.glassBorder(isDark)),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Row(
        children: [
          button('Reload', Icons.refresh_rounded, _reload),
          button('Demo page', Icons.web_rounded, () => _show(_demoPage)),
          button('Break it', Icons.bug_report_outlined, () => _show(_brokenPage)),
        ],
      ),
    );
  }

  // ---------- Notes ----------

  Widget _buildBlockedNote(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: GlassCard(
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.link_off_rounded, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Link blocked, so the preview stays on your page:\n$_blockedLink',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.3,
                  color: AppTheme.textPrimary(isDark),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrors(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: GlassCard(
        radius: 16,
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    size: 18, color: Color(0xFFEF4444)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Page problems (${_errors.length})',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary(isDark),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(_errors.clear),
                  child: const Text('Clear'),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 84),
              child: SingleChildScrollView(
                child: SelectableText(
                  _errors.take(6).join('\n'),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.35,
                    color: AppTheme.textSecondary(isDark),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Bottom panel (placeholder for Step 2) ----------

  Widget _buildComingSoon(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: GlassCard(
        radius: 22,
        padding: const EdgeInsets.all(18),
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.chat_bubble_outline_rounded,
                  size: 30, color: AppTheme.textSecondary(isDark)),
              const SizedBox(height: 10),
              Text(
                'The AI chat will be here (Step 2).',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Test now:\n'
                '1. Tap "Tap me" in the page above: the number must go up.\n'
                '2. Tap "Break it": a red problem list must appear.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppTheme.textSecondary(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Ready-made test pages ----------

const String _demoPage = r'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Orbit Demo</title>
<style>
  body { margin: 0; font-family: sans-serif; background: #0b0b0f; color: #f4f4f6;
         display: flex; align-items: center; justify-content: center; min-height: 100vh; }
  .card { text-align: center; padding: 28px; }
  h1 { font-size: 28px; margin: 0 0 8px; }
  p { color: #a6a6b0; margin: 0 0 22px; }
  button { font-size: 18px; padding: 12px 28px; border: 0; border-radius: 999px;
           background: #f4f4f6; color: #0b0b0f; font-weight: 600; }
  #n { font-size: 44px; margin: 18px 0; font-weight: 700; }
  a { color: #8ab4ff; }
</style>
</head>
<body>
  <div class="card">
    <h1>Hello from Orbit Builder</h1>
    <p>If you can read this, the live preview works.</p>
    <button id="b">Tap me</button>
    <div id="n">0</div>
    <a href="https://example.com">A link (it will be blocked)</a>
  </div>
  <script>
    var count = 0;
    document.getElementById('b').addEventListener('click', function () {
      count++;
      document.getElementById('n').textContent = count;
    });
  </script>
</body>
</html>''';

const String _brokenPage = r'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Broken page</title>
<style>
  body { font-family: sans-serif; background: #1a0b0b; color: #f4f4f6; padding: 28px; }
</style>
</head>
<body>
  <h1>This page is broken on purpose</h1>
  <p>The app should list two problems under the preview.</p>
  <img src="https://orbit-test.invalid/missing.png" alt="missing">
  <script>
    thisFunctionDoesNotExist();
  </script>
</body>
</html>''';
