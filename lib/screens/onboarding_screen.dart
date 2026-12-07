import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  // the three steps, the first one has the picture
  final titles = [
    'Tell it what you need to do.',
    'It finds the time for you.',
    'Change plans by chatting.',
  ];
  final texts = [
    'Organize your workflow, track your tasks, and stay on top '
        'of your daily schedule effortlessly.',
    'Chrono looks at your calendar and working hours and puts each task '
        'in a free slot before its deadline.',
    'Ask the assistant to add, move or remove things. You see every '
        'change before it goes into your calendar.',
  ];
  final icons = [null, Icons.event_available, Icons.chat_bubble_outline];
  int step = 0;

  void goToLogin(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  void onNextPressed(BuildContext context) {
    if (step < titles.length - 1) {
      setState(() => step++);
    } else {
      goToLogin(context);
    }
  }

  void onSkipPressed(BuildContext context) {
    goToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        // scrolls when the screen is too low, like in landscape
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.asset(
                              'assets/chrono_logo.jpeg',
                              width: 36,
                              height: 36,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'chrono.ai',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 28),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          // smaller in landscape, so the text is still in view
                          height: MediaQuery.of(context).size.height < 500
                              ? 110
                              : 220,
                          width: double.infinity,
                          color: AppColors.field,
                          child: icons[step] == null
                              ? Image.asset(
                                  'assets/onboarding_illustration.jpeg',
                                  fit: BoxFit.cover,
                                )
                              : Icon(icons[step],
                                  size: 72, color: AppColors.ink),
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        titles[step],
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        texts[step],
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.grey,
                              height: 1.4,
                            ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (int i = 0; i < titles.length; i++)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _StepIndicator(isActive: i == step),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => onNextPressed(context),
                        child: Text(
                            step == titles.length - 1 ? 'Get started' : 'Next'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                            foregroundColor: AppColors.grey),
                        onPressed: () => onSkipPressed(context),
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isActive ? 24 : 10,
      height: 6,
      decoration: BoxDecoration(
        color: isActive ? AppColors.ink : AppColors.lightGrey,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}
