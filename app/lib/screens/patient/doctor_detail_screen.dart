import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'my_appointments_screen.dart';

class DoctorDetailScreen extends StatefulWidget {
  final Map<String, dynamic> doctor;
  const DoctorDetailScreen({super.key, required this.doctor});
  @override
  State<DoctorDetailScreen> createState() => _DoctorDetailScreenState();
}

class _DoctorDetailScreenState extends State<DoctorDetailScreen> {
  late final List<DateTime> _days;
  int _dayIndex = 0;
  String? _selectedSlot;
  String _mode = 'in_person';
  final _reason = TextEditingController();
  late Future<List<Map<String, dynamic>>> _slots;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _days = List.generate(
      10,
      (i) => DateTime(now.year, now.month, now.day).add(Duration(days: i)),
    );
    _slots = _loadSlots();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadSlots() async {
    final r = await Api.I.get(
      '/doctors/${widget.doctor['id']}/slots',
      query: {'date': dateKey(_days[_dayIndex])},
    );
    return (r['slots'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> _book() async {
    if (_selectedSlot == null) {
      snack(context, 'Choose a time slot first', error: true);
      return;
    }
    try {
      final body = <String, dynamic>{
        'doctorId': widget.doctor['id'],
        'startAt': _selectedSlot,
        'mode': _mode,
      };
      if (_reason.text.trim().isNotEmpty) body['reason'] = _reason.text.trim();
      await Api.I.post('/appointments', body);
      if (!mounted) return;
      snack(context, 'Request sent. The doctor will confirm shortly.');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MyAppointmentsScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      snack(context, errText(e), error: true);
      setState(() {
        _selectedSlot = null;
        _slots = _loadSlots();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doctor;
    final theme = Theme.of(context);
    final rating = (d['ratingAvg'] as num?)?.toDouble() ?? 0;
    final count = (d['ratingCount'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(drName('${d['name']}'))),
      body: ListView(
        padding: pagePadding(context),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PersonAvatar('${d['name']}', size: 60),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d['specialty'] ?? ''}',
                            style: theme.textTheme.titleLarge,
                          ),
                          if (d['qualification'] != null)
                            Text(
                              '${d['qualification']}',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (d['experienceYears'] != null)
                  DetailLine(
                    Icons.workspace_premium_outlined,
                    '${d['experienceYears']} years of experience',
                  ),
                if (d['clinicName'] != null || d['city'] != null)
                  DetailLine(
                    Icons.location_on_outlined,
                    [
                      d['clinicName'],
                      d['city'],
                    ].where((e) => e != null).join(', '),
                  ),
                if (d['fee'] != null)
                  DetailLine(
                    Icons.payments_outlined,
                    'Consultation fee: Rs ${d['fee']}',
                  ),
                DetailLine(
                  Icons.star_outline_rounded,
                  count == 0
                      ? 'No reviews yet'
                      : '${rating.toStringAsFixed(1)} out of 5 from $count visits',
                ),
                if (d['bio'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('${d['bio']}'),
                  ),
              ],
            ),
          ),
          const SectionTitle('Choose a day'),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(44) + 26,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, i) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final day = _days[i];
                final sel = i == _dayIndex;
                return ChoiceChip(
                  selected: sel,
                  showCheckmark: false,
                  label: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        weekdayShort[day.weekday % 7],
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        '${day.day}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  onSelected: (_) {
                    setState(() {
                      _dayIndex = i;
                      _selectedSlot = null;
                      _slots = _loadSlots();
                    });
                  },
                );
              },
            ),
          ),
          const SectionTitle('Available times'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _slots,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done)
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                );
              if (snap.hasError) {
                return ErrorRetry(
                  message: errText(snap.error!),
                  onRetry: () {
                    setState(() {
                      _slots = _loadSlots();
                    });
                  },
                );
              }
              final slots = snap.data!;
              if (slots.isEmpty)
                return const Notice(
                  'The doctor is not available on this day. Try another day.',
                  tone: Tone.neutral,
                  icon: Icons.event_busy_outlined,
                );
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in slots)
                    ChoiceChip(
                      label: Text(
                        fmtTime(DateTime.parse('${s['startAt']}').toLocal()),
                      ),
                      selected: _selectedSlot == s['startAt'],
                      onSelected: s['available'] == true
                          ? (_) {
                              setState(() {
                                _selectedSlot = '${s['startAt']}';
                              });
                            }
                          : null,
                    ),
                ],
              );
            },
          ),
          const SectionTitle('Visit type'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'in_person',
                label: Text('In person'),
                icon: Icon(Icons.local_hospital_outlined),
              ),
              ButtonSegment(
                value: 'chat',
                label: Text('Chat'),
                icon: Icon(Icons.chat_outlined),
              ),
              ButtonSegment(
                value: 'video',
                label: Text('Video'),
                icon: Icon(Icons.videocam_outlined),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (s) {
              setState(() {
                _mode = s.first;
              });
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _reason,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason for visit (optional)',
              hintText: 'e.g. skin rash for 5 days',
            ),
          ),
          const SizedBox(height: 8),
          BusyButton(
            label: _selectedSlot == null
                ? 'Select a time to continue'
                : 'Request appointment',
            icon: Icons.event_available,
            onPressed: _book,
          ),
          const SizedBox(height: 6),
          Text(
            'The doctor must accept your request. You will be notified.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
