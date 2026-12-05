import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() => runApp(const AladProApp());

const navy = Color(0xFF101827);
const panel = Color(0xFF1B2638);
const teal = Color(0xFF36D6C3);

class AladProApp extends StatelessWidget {
  const AladProApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ALAD PRO',
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: navy,
      colorScheme: ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.dark),
      fontFamily: null,
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _inputController = TextEditingController();
  String _mode = 'العربية الفصحى';
  String _model = 'Gemini (ترجمة سحابية)';
  String _noise = 'عادي';
  double _sensitivity = 0.65;
  bool _ready = false, _listening = false, _busy = false, _showKey = false;
  String _recognized = '', _translated = '', _status = 'جاهز';
  String _lastError = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _initSpeech();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      _keyController.text = p.getString('gemini_key') ?? '';
      _mode = p.getString('arabic_mode') ?? 'العربية الفصحى';
      _model = p.getString('model') ?? 'Gemini (ترجمة سحابية)';
      _noise = p.getString('noise') ?? 'عادي';
      _sensitivity = p.getDouble('sensitivity') ?? 0.65;
    });
  }

  Future<void> _saveSettings() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('gemini_key', _keyController.text.trim());
    await p.setString('arabic_mode', _mode);
    await p.setString('model', _model);
    await p.setString('noise', _noise);
    await p.setDouble('sensitivity', _sensitivity);
  }

  Future<void> _initSpeech() async {
    try {
      final ok = await _speech.initialize(
        onStatus: (s) { if (mounted) setState(() { _status = s == 'listening' ? 'يستمع الآن' : 'جاهز'; _listening = _speech.isListening; }); },
        onError: (e) { if (mounted) setState(() { _lastError = e.errorMsg; _listening = false; _status = 'تعذر الاستماع'; }); },
      );
      if (mounted) setState(() => _ready = ok);
    } catch (e) {
      if (mounted) setState(() => _lastError = 'تعذر تهيئة التعرف الصوتي: $e');
    }
  }

  Future<void> _startListening() async {
    if (!_ready) await _initSpeech();
    if (!_ready) {
      _message('خدمة التعرف الصوتي غير متاحة على هذا الجهاز.');
      return;
    }
    setState(() { _recognized = ''; _translated = ''; _lastError = ''; _listening = true; _status = 'يستمع الآن'; });
    await _speech.listen(
      localeId: 'en_US',
      listenFor: const Duration(minutes: 2),
      pauseFor: const Duration(seconds: 4),
      partialResults: true,
      onResult: (r) {
        if (!mounted) return;
        setState(() => _recognized = r.recognizedWords);
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) _translate(r.recognizedWords);
      },
    );
  }

  Future<void> _stopListening() async {
    await _speech.stop();
    if (mounted) setState(() { _listening = false; _status = 'متوقف'; });
  }

  Future<void> _translate(String text) async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      if (mounted) setState(() => _lastError = 'أضف مفتاح Gemini API من الإعدادات لتفعيل الترجمة.');
      return;
    }
    setState(() { _busy = true; _lastError = ''; });
    final style = _mode == 'اللهجة العراقية'
        ? 'Translate into natural everyday Iraqi Arabic (Iraqi dialect), not Modern Standard Arabic.'
        : 'Translate into clear, accurate Modern Standard Arabic (الفصحى).';
    try {
      final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${Uri.encodeQueryComponent(key)}');
      final response = await http.post(uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'system_instruction': {'parts': [{'text': 'You are a professional English-to-Arabic translator. $style Return only the translation. Preserve meaning and names.'}]},
          'contents': [{'parts': [{'text': text}]}],
          'generationConfig': {'temperature': 0.2}
        })).timeout(const Duration(seconds: 25));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('خطأ من خدمة الترجمة (${response.statusCode}). تحقق من المفتاح والاتصال.');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = data['candidates'] as List?;
      final parts = candidates?.first['content']?['parts'] as List?;
      final result = parts?.map((e) => e['text'] ?? '').join().trim() ?? '';
      if (result.isEmpty) throw Exception('لم تصل ترجمة من الخدمة.');
      if (mounted) setState(() => _translated = result);
    } on TimeoutException {
      if (mounted) setState(() => _lastError = 'انتهت مهلة الاتصال. حاول مرة أخرى.');
    } catch (e) {
      if (mounted) setState(() => _lastError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating));

  @override
  void dispose() {
    _speech.stop();
    _keyController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: navy,
        title: const Row(children: [
          Icon(Icons.graphic_eq_rounded, color: teal, size: 27),
          SizedBox(width: 9),
          Text('ALAD PRO', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
        ]),
        actions: [IconButton(onPressed: _openSettings, icon: const Icon(Icons.tune_rounded), tooltip: 'الإعدادات')],
      ),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        children: [
          _header(),
          const SizedBox(height: 18),
          _languagePanel(),
          const SizedBox(height: 14),
          _listenPanel(),
          const SizedBox(height: 14),
          _translationPanel(),
          const SizedBox(height: 14),
          _manualPanel(),
          if (_lastError.isNotEmpty) ...[
            const SizedBox(height: 12),
            _errorPanel(_lastError),
          ],
          const SizedBox(height: 14),
          const Center(child: Text('التعرف الصوتي يعتمد على خدمة النظام • الترجمة تحتاج اتصال إنترنت', style: TextStyle(color: Colors.white38, fontSize: 11), textAlign: TextAlign.center)),
        ],
      )),
    ),
  );

  Widget _header() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF183A4A), Color(0xFF202B43)], begin: Alignment.topRight, end: Alignment.bottomLeft),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: teal.withOpacity(.22)),
    ),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(color: teal.withOpacity(.13), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.translate_rounded, color: teal, size: 27)),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ترجمة صوتية مباشرة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(_status, style: const TextStyle(color: teal, fontSize: 12)),
      ])),
      Container(width: 9, height: 9, decoration: BoxDecoration(color: _listening ? Colors.greenAccent : Colors.white24, shape: BoxShape.circle)),
    ]),
  );

  Widget _languagePanel() => _panel(
    title: 'اللغات والترجمة',
    icon: Icons.language_rounded,
    child: Column(children: [
      Row(children: [
        Expanded(child: _languageTile('من', 'English', Icons.volume_up_rounded)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 9), child: Icon(Icons.arrow_back_rounded, color: teal)),
        Expanded(child: _languageTile('إلى', _mode, Icons.translate_rounded)),
      ]),
      const SizedBox(height: 13),
      Row(children: [
        const Text('صيغة العربية', style: TextStyle(color: Colors.white70)),
        const Spacer(),
        _choiceChip('الفصحى', _mode == 'العربية الفصحى', () => setState(() => _mode = 'العربية الفصحى')),
        const SizedBox(width: 7),
        _choiceChip('العراقية', _mode == 'اللهجة العراقية', () => setState(() => _mode = 'اللهجة العراقية')),
      ]),
    ]),
  );

  Widget _languageTile(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: navy.withOpacity(.65), borderRadius: BorderRadius.circular(14)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white38, fontSize: 11)),
      const SizedBox(height: 6),
      Row(children: [Icon(icon, size: 16, color: teal), const SizedBox(width: 6), Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis))]),
    ]),
  );

  Widget _listenPanel() => _panel(
    title: 'الاستماع',
    icon: Icons.hearing_rounded,
    child: Column(children: [
      Text(_listening ? 'يتم التقاط الكلام باللغة الإنجليزية' : 'اضغط للبدء بالتعرف على الكلام', style: const TextStyle(color: Colors.white70)),
      const SizedBox(height: 16),
      GestureDetector(
        onTap: _listening ? _stopListening : _startListening,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 82, height: 82,
          decoration: BoxDecoration(shape: BoxShape.circle, color: _listening ? Colors.redAccent.withOpacity(.18) : teal.withOpacity(.15), border: Border.all(color: _listening ? Colors.redAccent : teal, width: 2), boxShadow: [BoxShadow(color: (_listening ? Colors.redAccent : teal).withOpacity(.12), blurRadius: 22, spreadRadius: 4)]),
          child: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, color: _listening ? Colors.redAccent : teal, size: 36),
        ),
      ),
      const SizedBox(height: 10),
      Text(_listening ? 'إيقاف الاستماع' : 'بدء الاستماع', style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 15),
      Row(children: [
        const Icon(Icons.speed_rounded, color: Colors.white54, size: 18),
        const SizedBox(width: 8),
        const Text('حساسية الالتقاط', style: TextStyle(color: Colors.white70, fontSize: 12)),
        Expanded(child: Slider(value: _sensitivity, onChanged: (v) => setState(() => _sensitivity = v), onChangeEnd: (_) => _saveSettings(), activeColor: teal)),
        Text('${(_sensitivity * 100).round()}%', style: const TextStyle(color: teal, fontSize: 12)),
      ]),
      const Text('ملاحظة: الحساسية هنا إعداد محفوظ للواجهة؛ لا تتحكم مباشرةً بحساسية محرك التعرف في كل الأجهزة.', style: TextStyle(color: Colors.white38, fontSize: 10)),
    ]),
  );

  Widget _translationPanel() => _panel(
    title: 'النتيجة المباشرة',
    icon: Icons.subtitles_rounded,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('النص الأصلي', style: TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 6),
      SelectableText(_recognized.isEmpty ? 'سيظهر الكلام الإنجليزي هنا...' : _recognized, style: const TextStyle(fontSize: 15, height: 1.5)),
      const Divider(height: 24, color: Colors.white12),
      Row(children: [const Text('الترجمة العربية', style: TextStyle(color: teal, fontSize: 12, fontWeight: FontWeight.bold)), const Spacer(), if (_busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))]),
      const SizedBox(height: 7),
      SelectableText(_translated.isEmpty ? 'ستظهر الترجمة هنا...' : _translated, style: const TextStyle(fontSize: 17, height: 1.7)),
      if (_translated.isNotEmpty) Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: _translated)); _message('تم نسخ الترجمة'); }, icon: const Icon(Icons.copy_rounded, size: 19))),
    ]),
  );

  Widget _manualPanel() => _panel(
    title: 'ترجمة نص يدوي',
    icon: Icons.edit_note_rounded,
    child: Column(children: [
      TextField(controller: _inputController, minLines: 2, maxLines: 4, textDirection: TextDirection.ltr, decoration: InputDecoration(hintText: 'اكتب نصاً باللغة الإنجليزية...', filled: true, fillColor: navy, border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none))),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _busy ? null : () { if (_inputController.text.trim().isNotEmpty) _translate(_inputController.text.trim()); }, icon: const Icon(Icons.translate), label: const Text('ترجمة النص'))),
    ]),
  );

  Widget _errorPanel(String error) => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.withOpacity(.10), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.redAccent.withOpacity(.3))), child: Row(children: [const Icon(Icons.info_outline, color: Colors.redAccent), const SizedBox(width: 9), Expanded(child: Text(error, style: const TextStyle(color: Colors.white70, fontSize: 12)))]));

  Widget _panel({required String title, required IconData icon, required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(19), border: Border.all(color: Colors.white.withOpacity(.045))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: teal, size: 19), const SizedBox(width: 8), Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))]),
      const SizedBox(height: 15), child,
    ]),
  );

  Widget _choiceChip(String text, bool selected, VoidCallback tap) => InkWell(
    onTap: () { tap(); _saveSettings(); },
    borderRadius: BorderRadius.circular(30),
    child: Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8), decoration: BoxDecoration(color: selected ? teal.withOpacity(.16) : navy, borderRadius: BorderRadius.circular(30), border: Border.all(color: selected ? teal : Colors.white12)), child: Text(text, style: TextStyle(color: selected ? teal : Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
  );

  void _openSettings() {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: panel, builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: StatefulBuilder(builder: (ctx, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Text('الإعدادات المتقدمة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          const Text('محرك الترجمة'),
          const SizedBox(height: 7),
          DropdownButtonFormField<String>(value: _model, items: const [
            DropdownMenuItem(value: 'Gemini (ترجمة سحابية)', child: Text('Gemini — سحابي')),
            DropdownMenuItem(value: 'Whisper (يتطلب ملفات نموذج)', child: Text('Whisper — يتطلب ملفات نموذج')),
            DropdownMenuItem(value: 'Parakeet (يتطلب ملفات نموذج)', child: Text('Parakeet — يتطلب ملفات نموذج')),
            DropdownMenuItem(value: 'Zipformer (يتطلب ملفات نموذج)', child: Text('Zipformer — يتطلب ملفات نموذج')),
          ], onChanged: (v) { if (v != null) { setState(() => _model = v); refresh(() {}); } }),
          const SizedBox(height: 15),
          const Text('إزالة الضوضاء (إعداد محفوظ؛ يتطلب محرك صوت لمعالجته)'),
          const SizedBox(height: 7),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'إيقاف', label: Text('إيقاف')), ButtonSegment(value: 'عادي', label: Text('عادي')), ButtonSegment(value: 'قوي', label: Text('قوي'))], selected: {_noise}, onSelectionChanged: (s) { setState(() => _noise = s.first); refresh(() {}); }),
          const SizedBox(height: 15),
          const Text('مفتاح Gemini API'),
          const SizedBox(height: 7),
          TextField(controller: _keyController, obscureText: !_showKey, decoration: InputDecoration(hintText: 'ألصق مفتاح API هنا', suffixIcon: IconButton(onPressed: () { setState(() => _showKey = !_showKey); refresh(() {}); }, icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility)))),
          const SizedBox(height: 10),
          const Text('Whisper وParakeet وZipformer تظهر كخيارات فقط حالياً؛ تشغيلها يحتاج ملفات النماذج ومحركاتها الأصلية، وهي غير مرفقة بهذا الإصدار.', style: TextStyle(color: Colors.orangeAccent, fontSize: 11, height: 1.5)),
          const SizedBox(height: 18),
          FilledButton(onPressed: () async { await _saveSettings(); if (ctx.mounted) Navigator.pop(ctx); _message('تم حفظ الإعدادات'); }, child: const Text('حفظ الإعدادات')),
        ])),
      )),
    ));
  }
}
