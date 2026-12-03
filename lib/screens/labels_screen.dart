import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// Layout follows wireframe 1k. All labels are placeholders for now.
class LabelsScreen extends StatelessWidget {
  const LabelsScreen({super.key});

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
                          '4 LABELS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Labels',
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
            _buildLabelRow(
                'University', 'Weekdays 08:00 - 18:00', AppColors.ink),
            const Divider(height: 1),
            _buildLabelRow('Work', 'Min 30 min gap', AppColors.grey),
            const Divider(height: 1),
            _buildLabelRow('Health', 'Mornings only', AppColors.lightGrey),
            const Divider(height: 1),
            _buildLabelRow('Personal', 'Never move', AppColors.red),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: OutlinedButton(
                onPressed: () {
                  // TODO: open a form for a new label
                },
                child:
                    const Text('+ New label', style: TextStyle(fontSize: 16)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Each label carries a scheduling rule (time window, min gap, never-move)',
                style: TextStyle(fontSize: 12, color: AppColors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelRow(String name, String rule, Color color) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(smallRadius),
        ),
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: Text(rule, style: const TextStyle(color: AppColors.grey)),
      trailing: const Text('edit', style: TextStyle(color: AppColors.grey)),
      onTap: () {
        // TODO: edit the label and its rule
      },
    );
  }
}
