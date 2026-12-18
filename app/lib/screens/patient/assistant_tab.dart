import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import '../../widgets/emergency_widgets.dart';

class _Msg {
  final String role; // user | assistant
  String text;
  final Map<String, dynamic>? alert; // set for emergency cards
  _Msg(this.role, this.text, {this.alert});
  bool get isEmergency => alert != null;
}

class AssistantTab extends StatefulWidget {
  final VoidCallback onSos;
  const AssistantTab({super.key, required this.onSos});
  @override
  State<AssistantTab> createState() => _AssistantTabState();
}

class _AssistantTabState extends State<AssistantTab> {
  final List<_Msg> _msgs = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _streaming = false;

  // voice
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _speechReady = false;
  bool _listening = false;
  String _locale = 'en_US'; // en_US | ur_PK
  bool _autoSend = true;
  bool _autoRead = false;
  _Msg? _speaking;

  static const _suggestions = [
    'I have fever and a skin rash',
    'What does low hemoglobin mean?',
    'How can I lower my blood pressure?',
    'Tips for better sleep',
  ];

  @override
  void initState() {
    super.initState();
    _initVoice();
  }

  @override
  void dispose() {
    _speech.cancel();
    _tts.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ voice
  Future<void> _initVoice() async {
    try {
      _speechReady = await _speech.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted && _listening) {
            setState(() {
              _listening = false;
            });
          }
        },
        onError: (e) {
          if (!mounted) return;
          setState(() {
            _listening = false;
          });
          if (e.errorMsg != 'error_no_match' &&
              e.errorMsg != 'error_speech_timeout') {
            snack(context, 'Voice input problem: ${e.errorMsg}', error: true);
          }
        },
      );
    } catch (_) {
      _speechReady = false;
    }
    try {
      _tts.setCompletionHandler(() {
        if (mounted) {
          setState(() {
            _speaking = null;
          });
        }
      });
      _tts.setCancelHandler(() {
        if (mounted) {
          setState(() {
            _speaking = null;
          });
        }
      });
      _tts.setErrorHandler((_) {
        if (mounted) {
          setState(() {
            _speaking = null;
          });
        }
      });
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _toggleMic() async {
    if (!_speechReady) {
      snack(
        context,
        'Voice input is not available. Allow the microphone and make sure Google speech services are installed.',
        error: true,
      );
      return;
    }
    if (_listening) {
      await _speech.stop();
      if (mounted) {
        setState(() {
          _listening = false;
        });
      }
      return;
    }
    await _stopSpeaking();
    setState(() {
      _listening = true;
    });
    await _speech.listen(
      localeId: _locale,
      listenFor: const Duration(seconds: 40),
      pauseFor: const Duration(seconds: 4),
      onResult: (r) {
        if (!mounted) return;
        setState(() {
          _input.text = r.recognizedWords;
          _input.selection = TextSelection.collapsed(
            offset: _input.text.length,
          );
          if (r.finalResult) _listening = false;
        });
        if (r.finalResult && _autoSend && _input.text.trim().isNotEmpty)
          _send(_input.text);
      },
    );
  }

  String _plain(String t) => cleanText(t)
      .replaceAll(RegExp(r'\*\*|#+\s*'), '')
      .replaceAll('•', ',')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _speak(_Msg m) async {
    try {
      if (_speaking == m) {
        await _stopSpeaking();
        return;
      }
      await _tts.stop();
      await _tts.setLanguage(_locale == 'ur_PK' ? 'ur-PK' : 'en-US');
      setState(() {
        _speaking = m;
      });
      await _tts.speak(_plain(m.text));
    } catch (_) {
      if (mounted) {
        setState(() {
          _speaking = null;
        });
        snack(
          context,
          'Could not read the answer aloud on this phone.',
          error: true,
        );
      }
    }
  }

  Future<void> _stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _speaking = null;
      });
    }
  }

  // ------------------------------------------------------------------ chat
  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (_streaming || text.isEmpty) return;
    await _stopSpeaking();
    _input.clear();
    final reply = _Msg('assistant', '');
    setState(() {
      _msgs.add(_Msg('user', text));
      _msgs.add(reply);
      _streaming = true;
    });
    _scrollDown();

    final history = _msgs
        .where((m) => !m.isEmergency && m != reply && m.text.trim().isNotEmpty)
        .map((m) => {'role': m.role, 'content': m.text})
        .toList();
    final trimmed = history.length > 20
        ? history.sublist(history.length - 20)
        : history;

    try {
      await for (final ev in Api.I.postStream('/ai/chat', {
        'messages': trimmed,
      })) {
        if (!mounted) return;
        final type = ev['type'];
        if (type == 'token') {
          setState(() => reply.text += '${ev['text'] ?? ''}');
        } else if (type == 'emergency') {
          final alertMsg = _Msg(
            'assistant',
            '${ev['message'] ?? ''}',
            alert: ev,
          );
          setState(() {
            _msgs.remove(reply);
            _msgs.add(alertMsg);
          });
          _speak(alertMsg); // an emergency is always read aloud
        } else if (type == 'error' && reply.text.isEmpty) {
          setState(
            () => reply.text =
                '${ev['message'] ?? 'The assistant is unavailable right now.'}',
          );
        }
        _scrollDown();
      }
    } catch (e) {
      if (mounted && reply.text.isEmpty)
        setState(() => reply.text = errText(e));
    } finally {
      if (mounted) {
        setState(() {
          _streaming = false;
          _msgs.removeWhere(
            (m) => m.role == 'assistant' && !m.isEmergency && m.text.isEmpty,
          );
        });
        _scrollDown();
        if (_autoRead && reply.text.isNotEmpty && _msgs.contains(reply))
          _speak(reply);
      }
    }
  }

  Widget _bubble(_Msg m) {
    final cs = Theme.of(context).colorScheme;
    if (m.isEmergency) {
      final nums = asMapList(m.alert!['numbers']);
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.criticalSoft,
          border: Border.all(color: AppColors.critical),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.critical),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${m.alert!['title'] ?? 'Emergency'}',
                    style: TextStyle(
                      color: AppColors.critical,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(m.text, style: const TextStyle(color: AppColors.ink)),
            const SizedBox(height: 10),
            NationalNumbers(
              numbers: nums.isEmpty
                  ? List<Map<String, dynamic>>.from(defaultNumbers)
                  : nums,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.critical,
                ),
                onPressed: widget.onSos,
                icon: const Icon(Icons.sos),
                label: const Text('Open emergency help'),
              ),
            ),
          ],
        ),
      );
    }
    final mine = m.role == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: mine ? cs.primary : AppColors.surface,
          border: mine ? null : Border.all(color: AppColors.line),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: m.text.isEmpty
            ? const SizedBox(
                height: 18,
                width: 36,
                child: LinearProgressIndicator(),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  richMessage(
                    m.text,
                    style: TextStyle(
                      color: mine ? cs.onPrimary : cs.onSurface,
                      fontSize: 15,
                    ),
                  ),
                  if (!mine && !(_streaming && m == _msgs.last))
                    InkWell(
                      onTap: () => _speak(m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _speaking == m
                                  ? Icons.stop_circle_outlined
                                  : Icons.volume_up_outlined,
                              size: 18,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _speaking == m ? 'Stop' : 'Listen',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health assistant'),
        actions: [
          if (_msgs.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _streaming ? null : () => setState(_msgs.clear),
            ),
          PopupMenuButton<String>(
            tooltip: 'Voice settings',
            icon: const Icon(Icons.record_voice_over_outlined),
            onSelected: (v) {
              setState(() {
                if (v == 'en') _locale = 'en_US';
                if (v == 'ur') _locale = 'ur_PK';
                if (v == 'auto') _autoSend = !_autoSend;
                if (v == 'read') _autoRead = !_autoRead;
              });
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'en',
                checked: _locale == 'en_US',
                child: const Text('Speak in English'),
              ),
              CheckedPopupMenuItem(
                value: 'ur',
                checked: _locale == 'ur_PK',
                child: const Text('Speak in Urdu (اردو)'),
              ),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(
                value: 'auto',
                checked: _autoSend,
                child: const Text('Send when I stop speaking'),
              ),
              CheckedPopupMenuItem(
                value: 'read',
                checked: _autoRead,
                child: const Text('Read answers aloud'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: pagePadding(context, top: 0, bottom: 4),
            child: const Notice(
              'AI information, not a diagnosis. In an emergency call 1122.',
              tone: Tone.caution,
            ),
          ),
          Expanded(
            child: _msgs.isEmpty
                ? ListView(
                    padding: pagePadding(context, top: 24),
                    children: [
                      Text(
                        'What would you like to know?',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Type or speak your question. Answers take the allergies and conditions in your profile into account.',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: AppColors.muted),
                      ),
                      const SizedBox(height: 18),
                      RowGroup(
                        children: [
                          for (final s in _suggestions)
                            NavRow(
                              icon: Icons.chat_bubble_outline,
                              title: s,
                              onTap: () => _send(s),
                            ),
                        ],
                      ),
                    ],
                  )
                : ListView(
                    controller: _scroll,
                    padding: pagePadding(context, bottom: 12),
                    children: [for (final m in _msgs) _bubble(m)],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: _listening
                            ? 'Listening… speak now'
                            : 'Describe your symptoms or ask a question',
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: _listening ? 'Stop listening' : 'Speak',
                    style: _listening
                        ? IconButton.styleFrom(
                            backgroundColor: AppColors.critical,
                            foregroundColor: Colors.white,
                          )
                        : null,
                    onPressed: _streaming ? null : _toggleMic,
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _streaming ? null : () => _send(_input.text),
                    icon: _streaming
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
