import 'package:flutter/material.dart';

// The top of the login and sign up screens (1b): the logo and the two
// buttons to switch between logging in and signing up
class AuthHeader extends StatelessWidget {
  final bool isSignUp;
  final VoidCallback onSwitch;

  const AuthHeader({super.key, required this.isSignUp, required this.onSwitch});

  @override
  Widget build(BuildContext context) {
    final selected = FilledButton.styleFrom(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
    );
    final other = OutlinedButton.styleFrom(
      foregroundColor: Colors.black,
      side: const BorderSide(color: Colors.black),
    );

    Widget tab(String text, bool isSelected) {
      return Expanded(
        child: isSelected
            ? FilledButton(style: selected, onPressed: () {}, child: Text(text))
            : OutlinedButton(
                style: other, onPressed: onSwitch, child: Text(text)),
      );
    }

    return Column(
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
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 24),
        Row(
          children: [
            tab('Log in', !isSignUp),
            const SizedBox(width: 12),
            tab('Sign up', isSignUp),
          ],
        ),
      ],
    );
  }
}

// A red box with the reason logging in or signing up didn't work
class AuthError extends StatelessWidget {
  final String message;

  const AuthError({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
