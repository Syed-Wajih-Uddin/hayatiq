import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../services/video_call.dart';
import '../../widgets/common.dart';

/// Text consultation between a patient and a doctor for one appointment.
/// Refreshes every 3 seconds. Opens only after the doctor accepts; read-only once the visit is complete.
class ChatScreen extends StatefulWidget {
  final String appointmentId;
  final String title; // the other person's name
  final String? videoUrl;
  const ChatScreen({
    super.key,
    required this.appointmentId,
    required this.title,
    this.videoUrl,
  });
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<Map<String, dynamic>> _msgs = [];
  bool _canSend = false;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _timer;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final r = await Api.I.get(
        '/appointments/${widget.appointmentId}/messages',
      );
      final list = (r['messages'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      final grew = list.length > _msgs.length;
      setState(() {
        _msgs = list;
        _canSend = r['canSend'] == true;
        _loading = false;
        _error = null;
      });
      if (grew || !silent) _toBottom();
    } catch (e) {
      if (mounted && (!silent || _msgs.isEmpty)) {
        setState(() {
          _loading = false;
          _error = errText(e);
        });
      }
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
    });
    _input.clear();
    try {
      await Api.I.post('/appointments/${widget.appointmentId}/messages', {
        'text': text,
      });
      await _load(silent: true);
      _toBottom();
    } catch (e) {
      if (mounted) {
        _input.text = text;
        snack(context, errText(e), error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.videoUrl != null)
            IconButton(
              tooltip: 'Start video call',
              icon: const Icon(Icons.videocam),
              onPressed: () => startVideoCall(
                context,
                appointmentId: widget.appointmentId,
                url: widget.videoUrl,
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _msgs.isEmpty
          ? ErrorRetry(message: _error!, onRetry: _load)
          : Column(
              children: [
                Padding(
                  padding: pagePadding(context, top: 0, bottom: 4),
                  child: const Notice(
                    'For urgent problems call 1122. Do not rely on chat for emergencies.',
                    tone: Tone.caution,
                  ),
                ),
                Expanded(
                  child: _msgs.isEmpty
                      ? const EmptyState(
                          icon: Icons.forum_outlined,
                          title: 'No messages yet',
                          message: 'Write your first message below.',
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: pagePadding(context, bottom: 12),
                          itemCount: _msgs.length,
                          itemBuilder: (context, i) {
                            final m = _msgs[i];
                            final mine = m['mine'] == true;
                            final time = DateTime.tryParse('${m['createdAt']}')
                                ?.toLocal();
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  6,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.78,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? cs.primary
                                      : AppColors.surface,
                                  border: mine
                                      ? null
                                      : Border.all(color: AppColors.line),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(16),
                                    topRight: const Radius.circular(16),
                                    bottomLeft: Radius.circular(mine ? 16 : 4),
                                    bottomRight: Radius.circular(mine ? 4 : 16),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${m['text']}',
                                        style: TextStyle(
                                          color: mine
                                              ? cs.onPrimary
                                              : cs.onSurface,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          time == null ? '' : fmtTime(time),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color:
                                                (mine
                                                        ? cs.onPrimary
                                                        : cs.onSurface)
                                                    .withAlpha(200),
                                          ),
                                        ),
                                        if (mine) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            m['readAt'] != null
                                                ? Icons.done_all
                                                : Icons.done,
                                            size: 14,
                                            color: m['readAt'] != null
                                                ? Colors.white
                                                : cs.onPrimary.withAlpha(170),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (!_canSend)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    color: cs.surfaceContainerHighest,
                    child: const Text(
                      'This visit is complete. The chat is read-only.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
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
                              maxLength: 2000,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              decoration: const InputDecoration(
                                hintText: 'Type a message',
                                counterText: '',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'Send',
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send),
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
