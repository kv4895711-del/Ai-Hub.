import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/builder_provider.dart';
import '../services/builder_ai.dart';

/// Compact AI chat panel for the Builder screen.
/// Reads everything from BuilderProvider via context.watch.
class BuilderChatPanel extends StatefulWidget {
  const BuilderChatPanel({super.key});

  @override
  State<BuilderChatPanel> createState() => _BuilderChatPanelState();
}

class _BuilderChatPanelState extends State<BuilderChatPanel> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();

  int _lastSig = -1;

  static const List<String> _examples = [
    'Ek simple portfolio website banao',
    'Ek todo list app banao jo list save kare',
    'Ek calculator banao dark theme ke saath',
    'Ek landing page banao coffee shop ke liye',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _send(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    final p = context.read<BuilderProvider>();
    if (p.isGenerating) return;
    _ctrl.clear();
    p.send(t);
  }

  Future<void> _copyError(String err) async {
    await Clipboard.setData(ClipboardData(text: err));
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      const SnackBar(
        content: Text('Error copy ho gaya'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BuilderProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = isDark ? Colors.white : Colors.black;
    final Color accent = isDark ? Colors.white : Colors.black;
    final Color onAccent = isDark ? Colors.black : Colors.white;

    final List<BuilderMessage> messages = p.messages;
    final bool generating = p.isGenerating;
    final String live = (p.liveReply as String?) ?? '';
    final String? err = p.error;

    final sig = messages.length * 1000003 +
        live.length * 3 +
        (generating ? 1 : 0) +
        (p.isWritingCode ? 2 : 0);
    if (sig != _lastSig) {
      _lastSig = sig;
      _scrollToEnd();
    }

    final bool showEmpty = messages.isEmpty && !generating;
    final int itemCount = messages.length + (generating ? 1 : 0);

    return Column(
      children: [
        Expanded(
          child: showEmpty
              ? _buildEmpty(fg)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  itemCount: itemCount,
                  itemBuilder: (context, i) {
                    if (i < messages.length) {
                      return _buildBubble(
                        messages[i].content,
                        messages[i].isUser,
                        fg,
                        accent,
                        onAccent,
                      );
                    }
                    return _buildLiveBubble(
                      live,
                      p.isWritingCode,
                      fg,
                    );
                  },
                ),
        ),
        if (err != null && err.trim().isNotEmpty) _buildError(err, p),
        _buildInput(p, generating, fg, accent, onAccent),
      ],
    );
  }

  Widget _buildEmpty(Color fg) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.code_rounded, size: 34, color: fg.withOpacity(0.7)),
            const SizedBox(height: 10),
            Text(
              'Kya banana hai?',
              style: TextStyle(
                color: fg,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Neeche likho ya koi example chuno',
              style: TextStyle(color: fg.withOpacity(0.6), fontSize: 13),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final e in _examples)
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _send(e),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: fg.withOpacity(0.25)),
                      ),
                      child: Text(
                        e,
                        style: TextStyle(color: fg, fontSize: 12.5),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBubble(
    String text,
    bool isUser,
    Color fg,
    Color accent,
    Color onAccent,
  ) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.85,
        ),
        decoration: BoxDecoration(
          color: isUser ? accent : fg.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(
          text,
          style: TextStyle(
            color: isUser ? onAccent : fg,
            fontSize: 14,
            height: 1.35,
          ),
        ),
      ),
    );
  }

  Widget _buildLiveBubble(String live, bool writingCode, Color fg) {
    final hasText = live.trim().isNotEmpty;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.85,
        ),
        decoration: BoxDecoration(
          color: fg.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasText)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  live,
                  style: TextStyle(color: fg, fontSize: 14, height: 1.35),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: fg.withOpacity(0.7),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  writingCode
                      ? 'Code likha ja raha hai...'
                      : 'Soch raha hoon...',
                  style: TextStyle(color: fg.withOpacity(0.65), fontSize: 12.5),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Full error text (no "..."). Long errors scroll inside the box,
  /// text is selectable, and there is a copy button.
  Widget _buildError(String err, BuilderProvider p) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: Scrollbar(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SelectableText(
                    err,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Copy',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded,
                    size: 17, color: Colors.redAccent),
                onPressed: () => _copyError(err),
              ),
              IconButton(
                tooltip: 'Band karo',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: Colors.redAccent),
                onPressed: p.clearError,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInput(
    BuilderProvider p,
    bool generating,
    Color fg,
    Color accent,
    Color onAccent,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: fg.withOpacity(0.07),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: fg.withOpacity(0.18)),
              ),
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                minLines: 1,
                maxLines: 4,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                style: TextStyle(color: fg, fontSize: 14.5),
                cursorColor: fg,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  hintText: 'Kya banana ya badalna hai?',
                  hintStyle:
                      TextStyle(color: fg.withOpacity(0.45), fontSize: 14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: accent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                if (generating) {
                  p.stop();
                } else {
                  _send(_ctrl.text);
                }
              },
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  generating ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                  color: onAccent,
                  size: 22,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
