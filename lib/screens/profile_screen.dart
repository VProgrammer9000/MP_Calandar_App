import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../services/account_service.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import 'chat_screen.dart';
import 'import_export_screen.dart';
import 'labels_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

// Layout follows wireframe 1l. The name and working hours come from the
// settings and the email from the account, the stats are placeholders for now.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACCOUNT',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.grey,
                      letterSpacing: 0.8,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Profile',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _buildUserCard(),
            _buildStats(),
            const SizedBox(height: 4),
            _buildWorkingHours(),
            const Divider(height: 1),
            _buildMenuRow(
              title: 'Labels & categories',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const LabelsScreen()),
                );
              },
            ),
            const Divider(height: 1),
            _buildMenuRow(
              title: 'Import & export',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ImportExportScreen(),
                  ),
                );
              },
            ),
            const Divider(height: 1),
            _buildMenuRow(
              title: 'Settings',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(20),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red,
                ),
                onPressed: () => _logOut(context),
                child: const Text('Log out', style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
            'Your tasks and settings stay saved for when you log in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (sure != true) return;

    await logOut();
    clearChat();
    if (!context.mounted) return;
    // the root navigator, so the tabs and anything on top of them are gone
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  Widget _buildUserCard() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.field,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person, size: 30, color: AppColors.grey),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<AppSettings>(
                  valueListenable: mySettings,
                  builder: (context, settings, _) => Text(
                    settings.name.isEmpty
                        ? 'Add your name in Settings'
                        : settings.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                // no email when login was skipped, then the name is centered
                if ((currentUser.value?.email ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    currentUser.value!.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.grey),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStat('87%', 'on time'),
            const SizedBox(width: 8),
            _buildStat('14h', 'planned this week'),
            const SizedBox(width: 8),
            _buildStat('23', 'tasks done'),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(String value, String caption) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              caption,
              style: const TextStyle(fontSize: 12, color: AppColors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkingHours() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ValueListenableBuilder<AppSettings>(
        valueListenable: mySettings,
        builder: (context, settings, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'WORKING HOURS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.grey,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Every day, ${formatMinutes(settings.workStartMinutes)} - '
              '${formatMinutes(settings.workEndMinutes)}',
            ),
            const SizedBox(height: 2),
            const Text(
              'New tasks are only planned in these hours',
              style: TextStyle(color: AppColors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuRow({
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right, color: AppColors.grey),
      onTap: onTap,
    );
  }
}
