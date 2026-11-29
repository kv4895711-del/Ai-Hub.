import '../../services/api_service.dart';

/// Builder chat ka ek message: sirf role aur text.
/// Jawab ka code yahan nahi rakhte, sirf chhota text (code alag se save hota hai).
class BuilderMessage {
  const BuilderMessage({required this.role, required this.content});

  const BuilderMessage.user(this.content) : role = 'user';

  const BuilderMessage.assistant(this.content) : role = 'assistant';

  /// 'user' ya 'assistant'.
  final String role;
  final String content;

  bool get isUser => role == 'user';
}

/// Builder ka AI wala hissa: system prompt, messages banana, aur gateway se baat.
///
/// Ye apna alag [ApiService] use karta hai, taaki Builder rokne par (cancel)
/// normal chat ka kaam na ruke.
class BuilderAi {
  BuilderAi({ApiService? api}) : _api = api ?? ApiService();

  final ApiService _api;

  /// Purani baatcheet ke kitne messages bhejne hain (3 sawaal-jawab).
  static const int maxHistoryMessages = 6;

  /// Purane har message ki max lambai (token bachane ke liye).
  static const int maxHistoryChars = 700;

  /// Is se bada code free models ke liye bhaari ho sakta hai.
  static const int bigCodeChars = 30000;

  static const String systemPrompt = '''
You are Orbit Builder, an expert web developer inside a phone app. The user describes a website or a small web app, and you write it. The page is shown live in a small phone preview.

OUTPUT FORMAT (very important)
1. Start with at most 2 short sentences about what you built or changed. Write them in the same language the user writes in (Hindi, Hinglish or English).
2. Then ONE code block that starts with ```html and ends with ```. It must contain the COMPLETE page: <!DOCTYPE html>, <html>, <head> and <body>, with the CSS inside <style> and the JavaScript inside <script>.
3. Write nothing after the code block.

EDITING
- The current code of the page is given in the user message. Always edit that code.
- When the user asks for a change, return the FULL updated file, never only the changed part.
- Never write placeholders like "rest of the code here" or "unchanged".
- Keep everything the user did not ask to change.

RULES FOR THE CODE
- One single file only. Plain HTML, CSS and JavaScript. No React, no Vue, no npm, no build tools, no imports of local files.
- Mobile first. Include <meta name="viewport" content="width=device-width, initial-scale=1">, make the layout responsive, and use big tap-friendly buttons.
- Make it look modern and polished: good spacing, rounded corners, readable font sizes and a clear colour scheme.
- Keep it short and simple, under 400 lines if possible.
- Use a CDN library only if it is really needed (for example https://cdn.tailwindcss.com). Prefer plain CSS.
- Do not use remote image links. Use CSS gradients, emoji or inline SVG instead.
- Links are disabled in the preview. Do not use <a href> to move around. Use buttons with JavaScript (show and hide sections, or scrollIntoView).
- Do not use alert, confirm or prompt. Show messages inside the page.
- Avoid localStorage and sessionStorage. If you really need them, wrap every use in try/catch.
- There is no backend. Use sample data in JavaScript. If the user asks for a login or a database, make a working demo and say that it is not real.
- Write clean, working code and check it in your head before you answer. If the preview reports errors, fix them.
''';

  // ---------- Messages banana ----------

  /// Gateway ko bhejne ke liye message list:
  /// system prompt + chhoti purani baatcheet + (abhi ka code + naya request).
  ///
  /// [history] mein naya request nahi hona chahiye (wo [request] mein jaata hai).
  /// [currentHtml] khaali ho to nayi site banane ko kehte hain.
  /// [previewErrors] preview ki dikkatein, jo AI ko theek karne ke liye bhejni hain.
  static List<Map<String, dynamic>> buildMessages({
    required List<BuilderMessage> history,
    required String request,
    String currentHtml = '',
    List<String> previewErrors = const [],
  }) {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];

    // 1) Chhoti purani baatcheet (sirf text).
    final start = history.length > maxHistoryMessages
        ? history.length - maxHistoryMessages
        : 0;
    final recent = <Map<String, dynamic>>[];
    for (var i = start; i < history.length; i++) {
      final m = history[i];
      final text = _clip(m.content.trim(), maxHistoryChars);
      if (text.isEmpty) continue;
      final role = m.isUser ? 'user' : 'assistant';

      // Pehla message user ka hona chahiye (kuch models yahi maangte hain).
      if (recent.isEmpty && role == 'assistant') continue;

      // Do ek jaise role lagatar na aayein: jod do.
      if (recent.isNotEmpty && recent.last['role'] == role) {
        recent.last['content'] = '${recent.last['content']}\n\n$text';
      } else {
        recent.add({'role': role, 'content': text});
      }
    }

    messages.addAll(recent);

    // 2) Abhi ka code + naya request.
    final code = currentHtml.trim();
    final b = StringBuffer();

    if (code.isNotEmpty) {
      b.writeln('Here is the current page code. Edit it and return the FULL updated file.');
      b.writeln();
      b.writeln('```html');
      b.writeln(code);
      b.writeln('```');
      b.writeln();
    }

    if (previewErrors.isNotEmpty) {
      b.writeln('The live preview reported these problems. Fix them:');
      for (final e in previewErrors.take(10)) {
        b.writeln('- ${_clip(e, 200)}');
      }
      b.writeln();
    }

    final ask = request.trim();
    if (code.isEmpty) {
      b.write('Create a new page. My request: $ask');
    } else {
      b.write('My request: $ask');
    }

    // Pichhla message bhi user ka ho to usme jod do.
    if (messages.last['role'] == 'user' && messages.length > 1) {
      messages.last['content'] = '${messages.last['content']}\n\n${b.toString()}';
    } else {
      messages.add({'role': 'user', 'content': b.toString()});
    }

    return messages;
  }

  /// Code bahut bada ho gaya? (free models ke liye bhaari)
  static bool isBigCode(String html) => html.length > bigCodeChars;

  static String _clip(String text, int max) {
    if (text.length <= max) return text;
    return '${text.substring(0, max).trim()}...';
  }

  // ---------- Gateway se baat ----------

  /// Jawab tukde-tukde karke aata hai.
  Stream<String> stream({
    required String baseUrl,
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> messages,
  }) {
    return _api.streamChat(
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
      messages: messages,
    );
  }

  /// Poora jawab ek saath (stream na chale to).
  Future<String> ask({
    required String baseUrl,
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> messages,
  }) {
    return _api.chat(
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
      messages: messages,
    );
  }

  /// Chalta hua jawab rok do.
  void cancel() => _api.cancel();

  /// Error ko user ko dikhane layak text mein badalta hai.
  static String errorText(Object error) {
    if (error is ApiException) return error.friendlyMessage;
    return 'Kuch gadbad ho gayi. Dobara try karo.';
  }
}
