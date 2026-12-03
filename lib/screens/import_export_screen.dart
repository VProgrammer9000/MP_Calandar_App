import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// Layout follows wireframe 1n. All calendars are placeholders for now.
class ImportExportScreen extends StatelessWidget {
  const ImportExportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CALENDAR DATA',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Import & export',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _buildSectionTitle('CONNECTED'),
            _buildCalendarRow(
              'University timetable',
              'Synced 5 min ago',
              'live',
              AppColors.ink,
            ),
            const Divider(height: 1),
            _buildCalendarRow(
              'Work shifts (.ics)',
              'Imported Sep 28',
              'manual',
              AppColors.grey,
            ),
            const Divider(height: 1),
            _buildCalendarRow(
              'Google Calendar',
              'Not connected',
              'connect',
              AppColors.lightGrey,
            ),
            const Divider(height: 1),
            _buildSectionTitle('IMPORT'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.field,
                  borderRadius: BorderRadius.circular(radius),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Drop an .ics / .csv file',
                        style: TextStyle(fontSize: 16)),
                    SizedBox(height: 4),
                    Text(
                      'Events are added to your calendar',
                      style: TextStyle(color: AppColors.grey),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: OutlinedButton(
                style: _buttonStyle(),
                onPressed: () {
                  // TODO: pick a file and import it
                },
                child:
                    const Text('Choose a file', style: TextStyle(fontSize: 16)),
              ),
            ),
            _buildSectionTitle('EXPORT'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _buildExportButton('.ics'),
                  const SizedBox(width: 8),
                  _buildExportButton('.csv'),
                  const SizedBox(width: 8),
                  _buildExportButton('json'),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Exports the visible range',
                style: TextStyle(fontSize: 12, color: AppColors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }

  ButtonStyle _buttonStyle() {
    // color, border and corners come from the theme
    return OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      alignment: Alignment.centerLeft,
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.grey,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildCalendarRow(
    String name,
    String status,
    String action,
    Color color,
  ) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Container(
        width: 4,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: Text(status, style: const TextStyle(color: AppColors.grey)),
      trailing: Text(action, style: const TextStyle(color: AppColors.grey)),
      onTap: () {
        // TODO: manage this calendar
      },
    );
  }

  Widget _buildExportButton(String format) {
    return Expanded(
      child: OutlinedButton(
        style: _buttonStyle().copyWith(
          alignment: Alignment.center,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 16),
          ),
        ),
        onPressed: () {
          // TODO: export the calendar as this format
        },
        child: Text(format),
      ),
    );
  }
}
