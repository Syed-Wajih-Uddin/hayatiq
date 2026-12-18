import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/today_plan.dart';
import '../../widgets/ui.dart';
import 'blood_screen.dart';
import 'doctors_screen.dart';
import 'medications_screen.dart';
import 'my_appointments_screen.dart';
import 'records_screen.dart';

class HomeTab extends StatelessWidget {
  final void Function(int) onGo;
  const HomeTab({super.key, required this.onGo});

  static String _greeting(int hour) {
    if (hour < 5) return 'Hello';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final p = auth.patient;
    final first = auth.name.split(' ').first;
    final contacts = (p['emergencyContacts'] as List? ?? []);
    final incomplete = p['bloodGroup'] == null || contacts.isEmpty;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();

    void open(Widget w) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: pagePadding(context, top: 12),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${weekdayLong[now.weekday % 7]}, ${fmtDateTime(now.toIso8601String()).split(',').first}',
                          style: text.bodySmall,
                        ),
                        Text(
                          '${_greeting(now.hour)}, $first',
                          style: text.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                  const NotificationBell(),
                ],
              ),
              const SizedBox(height: 16),
              TodayPlan(
                onMedicines: () => open(const MedicationsScreen()),
                onAppointments: () => open(const MyAppointmentsScreen()),
              ),
              const SizedBox(height: 12),
              Panel(
                padding: EdgeInsets.zero,
                borderColor: const Color(0xFFE5B8B4),
                child: NavRow(
                  icon: Icons.emergency_outlined,
                  tone: Tone.critical,
                  title: 'Emergency help',
                  subtitle: 'SOS alert, nearest hospital and ambulance',
                  onTap: () => onGo(3),
                ),
              ),
              if (incomplete) ...[
                const SizedBox(height: 12),
                Notice(
                  'Add your blood group, allergies and emergency contacts so they are ready in an emergency.',
                  title: 'Finish your health profile',
                  tone: Tone.caution,
                  icon: Icons.assignment_ind_outlined,
                  onTap: () => onGo(4),
                ),
              ],
              const SectionTitle('Get care'),
              _Shortcuts(
                items: [
                  (
                    Icons.event_available_outlined,
                    'Book a doctor',
                    () => open(const DoctorsScreen()),
                  ),
                  (
                    Icons.event_note_outlined,
                    'Appointments',
                    () => open(const MyAppointmentsScreen()),
                  ),
                  (
                    Icons.medication_outlined,
                    'Medicines',
                    () => open(const MedicationsScreen()),
                  ),
                  (
                    Icons.bloodtype_outlined,
                    'Blood',
                    () => open(const BloodScreen()),
                  ),
                ],
              ),
              const SectionTitle('Understand your health'),
              RowGroup(
                children: [
                  NavRow(
                    icon: Icons.document_scanner_outlined,
                    title: 'AI screening',
                    subtitle: 'Skin, chest X-ray and eye images',
                    onTap: () => onGo(1),
                  ),
                  NavRow(
                    icon: Icons.description_outlined,
                    title: 'Lab report',
                    subtitle: 'Your results explained in plain words',
                    onTap: () => onGo(1),
                  ),
                  NavRow(
                    icon: Icons.forum_outlined,
                    title: 'Health assistant',
                    subtitle: 'Ask about symptoms and conditions',
                    onTap: () => onGo(2),
                  ),
                  NavRow(
                    icon: Icons.timeline,
                    title: 'Health timeline',
                    subtitle: 'Past visits, reports and screenings',
                    onTap: () => open(const RecordsScreen()),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'HayatIQ gives AI-generated health information, not a diagnosis. Always consult a doctor. In an emergency call 1122.',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two across on phones, four across on wider screens.
class _Shortcuts extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> items;
  const _Shortcuts({required this.items});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final perRow = box.maxWidth >= 560 ? 4 : 2;
      final width = (box.maxWidth - 10 * (perRow - 1)) / perRow;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (icon, label, onTap) in items)
            SizedBox(
              width: width,
              child: Panel(
                onTap: onTap,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconTile(icon),
                    const SizedBox(height: 14),
                    Text(label, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
