import 'package:flutter/foundation.dart';

import '../../core/constants.dart';
import '../../providers/settings_provider.dart';
import '../services/builder_ai.dart';
import '../services/code_extractor.dart';

/// Builder ka dimaag: chat ke messages, website ka abhi ka code, AI se baat,
/// preview ki dikkatein, aur purane versions (Undo ke liye).
///
/// Kaam ka tareeka:
///   send("ek portfolio banao") -> AI ko code + request jaata hai -> jawab
///   tukde-tukde aata hai -> poora HTML milte hi [html] aur [revision] badal
///   jaate hain -> screen par preview apne aap dobara load ho jaata hai.
class BuilderProvider extends ChangeNotifier {
  BuilderProvider(this._settings, {BuilderAi? ai}) : _ai = ai ?? BuilderAi();

  final SettingsProvider _settings;
  final BuilderAi _ai;

  /// Undo ke liye kitne purane versions yaad rakhne hain.
  static const int maxVersions = 20;

  /// Preview ki kitni alag dikkatein yaad rakhni hain.
  static const int maxPreviewErrors = 30;

  /// Jawab likhte waqt screen kitni baar badle (bar-bar badalne se phone atakta hai).
  static const Duration _tick = Duration(milliseconds: 300);

  final List<BuilderMessage> _messages = [];
  final List<String> _versions = [];
  final List<String> _previewErrors = [];

  String _html = '';
  int _revision = 0;
  bool _generating = false;
  bool _stopRequested = false;
  bool _disposed = false;
  int _runId = 0;
  String? _error;
  String _liveReply = '';
  bool _writingCode = false;

  // ---------- Getters ----------

  /// Chat ke messages (user ka sawaal, AI ka chhota jawab).
  List<BuilderMessage> get messages => List.unmodifiable(_messages);

  /// Website ka abhi ka poora HTML ('' = abhi kuch nahi bana).
  String get html => _html;

  bool get hasCode => _html.trim().isNotEmpty;

  /// Har naye code par badhta hai. Preview isse dekhkar dobara load hota hai.
  int get revision => _revision;

  bool get isGenerating => _generating;

  /// Aakhri error ka text (user ko dikhane layak). Null = koi error nahi.
  String? get error => _error;

  /// Jawab likhte waqt: AI ka abhi tak ka chhota text (code ke bina).
  String get liveReply => _liveReply;

  /// Jawab likhte waqt: AI code likhna shuru kar chuka hai?
  bool get isWritingCode => _writingCode;

  /// Preview ne jo dikkatein batayi (JS error, resource fail, ...).
  List<String> get previewErrors => List.unmodifiable(_previewErrors);

  bool get hasPreviewErrors => _previewErrors.isNotEmpty;

  bool get canUndo => _versions.isNotEmpty;

  /// Code itna bada ho gaya ki free models ke liye bhaari hai.
  bool get isBigCode => BuilderAi.isBigCode(_html);

  // ---------- AI ko bhejna ----------

  /// Naya request bhejta hai. [errors] mein preview ki dikkatein de sakte ho
  /// (aage "Fix errors" button inhe bhejega).
  Future<void> send(String text, {List<String> errors = const []}) async {
    final request = text.trim();
    if (request.isEmpty || _generating) return;

    if (!_settings.hasKey) {
      _error = 'Pehle Settings mein API key daalo.';
      _safeNotify();
      return;
    }

    final history = List<BuilderMessage>.of(_messages);
    _messages.add(BuilderMessage.user(request));
    _error = null;
    _generating = true;
    _stopRequested = false;
    _liveReply = '';
    _writingCode = false;
    final runId = ++_runId;
    _safeNotify();

    final apiMessages = BuilderAi.buildMessages(
      history: history,
      request: request,
      currentHtml: _html,
      previewErrors: errors,
    );

    final model = _settings.lastModel.trim().isEmpty
        ? AppConstants.autoModel
        : _settings.lastModel;

    final raw = StringBuffer();
    var lastTick = DateTime.fromMillisecondsSinceEpoch(0);

    try {
      await for (final chunk in _ai.stream(
        baseUrl: _settings.baseUrl,
        apiKey: _settings.apiKey,
        model: model,
        messages: apiMessages,
      )) {
        if (runId != _runId) return;
        raw.write(chunk);

        final now = DateTime.now();
        if (now.difference(lastTick) >= _tick) {
          lastTick = now;
          final text = raw.toString();
          _liveReply = CodeExtractor.explanation(text);
          _writingCode = text.contains('```');

          // Poora code band ho chuka ho to preview turant badal do.
          final code = CodeExtractor.extract(text);
          if (code.found && code.isComplete) _applyCode(code.html);

          _safeNotify();
        }
      }
    } catch (e) {
      if (runId != _runId) return;
      // User ne khud roka ho to ise error mat batao.
      if (!_stopRequested) _error = BuilderAi.errorText(e);
    }

    // clear() ya naya project beech mein aa gaya: kuch mat karo.
    if (runId != _runId) return;

    _finishRun(raw.toString());
  }

  /// Jawab poora hone (ya roke jaane) ke baad: code lagao, chat mein jawab jodo.
  void _finishRun(String text) {
    final stopped = _stopRequested;
    final code = CodeExtractor.extract(text);

    var applied = false;
    final notes = <String>[];

    final usable = code.found &&
        code.html.trim().isNotEmpty &&
        (code.isComplete || !stopped);
    if (usable) {
      _applyCode(code.html);
      applied = true;
      if (code.wasRepaired) {
        notes.add('Jawab beech mein kat gaya tha, isliye code adhoora ho sakta hai. '
            'Dobara bhej kar dekho.');
      }
    } else if (stopped) {
      notes.add('Roka gaya. Page waisa hi hai.');
    }

    var reply = CodeExtractor.explanation(text);
    if (reply.isEmpty && applied) reply = 'Page update ho gaya.';

    if (reply.isEmpty && !applied && _error == null && !stopped) {
      _error = 'AI ne kuch nahi bheja. Dobara try karo.';
    }

    final parts = <String>[
      if (reply.isNotEmpty) reply,
      ...notes,
    ];
    // Error aaya aur kuch laga nahi: chat mein khaali jawab mat jodo.
    if (parts.isNotEmpty && (_error == null || applied)) {
      _messages.add(BuilderMessage.assistant(parts.join('\n\n')));
    }

    _generating = false;
    _stopRequested = false;
    _liveReply = '';
    _writingCode = false;
    _safeNotify();
  }

  /// Chalta hua jawab rok do. Jo code poora aa chuka hai wo lag jaata hai.
  void stop() {
    if (!_generating) return;
    _stopRequested = true;
    _ai.cancel();
  }

  // ---------- Code lagana / Undo ----------

  /// Naya HTML lagata hai. Purana Undo ke liye rakh leta hai.
  /// Wahi code ho to kuch nahi karta (preview bekaar dobara load na ho).
  bool _applyCode(String html) {
    if (html.trim().isEmpty || html.trim() == _html.trim()) return false;
    if (_html.trim().isNotEmpty) {
      _versions.add(_html);
      if (_versions.length > maxVersions) _versions.removeAt(0);
    }
    _html = html;
    _revision++;
    _previewErrors.clear();
    return true;
  }

  /// Pichhla version wapas laata hai. Mila to true.
  bool undo() {
    if (_generating || _versions.isEmpty) return false;
    _html = _versions.removeLast();
    _revision++;
    _previewErrors.clear();
    _safeNotify();
    return true;
  }

  // ---------- Preview ki dikkatein ----------

  /// LivePreview ke onError se bulao.
  void addPreviewError(String message) {
    final text = message.trim();
    if (text.isEmpty || _previewErrors.contains(text)) return;
    if (_previewErrors.length >= maxPreviewErrors) return;
    _previewErrors.add(text);
    _safeNotify();
  }

  void clearPreviewErrors() {
    if (_previewErrors.isEmpty) return;
    _previewErrors.clear();
    _safeNotify();
  }

  /// Dikkatein ki list deta hai aur use khaali kar deta hai
  /// ("Fix errors" button AI ko bhejne ke liye isse lega).
  List<String> consumeErrors() {
    final out = List<String>.of(_previewErrors);
    _previewErrors.clear();
    _safeNotify();
    return out;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _safeNotify();
  }

  // ---------- Naya project / purana project wapas ----------

  void _reset() {
    if (_generating) _ai.cancel();
    _runId++;
    _generating = false;
    _stopRequested = false;
    _messages.clear();
    _versions.clear();
    _previewErrors.clear();
    _html = '';
    _revision++;
    _error = null;
    _liveReply = '';
    _writingCode = false;
  }

  /// Sab saaf: naya khaali project.
  void clear() {
    _reset();
    _safeNotify();
  }

  /// Save kiya hua project wapas laao (aage ke step ke liye).
  void restore({
    required String html,
    List<BuilderMessage> messages = const [],
  }) {
    _reset();
    _html = html;
    _messages.addAll(messages);
    _safeNotify();
  }

  // ---------- Lifecycle ----------

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _runId++;
    _ai.cancel();
    super.dispose();
  }
}
