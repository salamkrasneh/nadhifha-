import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../auth/auth_screen.dart';

class SignInPrompt extends StatelessWidget {
  const SignInPrompt({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.account_circle_outlined,
              color: AppTheme.primary,
              size: 52,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
              ),
              child: const Text('تسجيل الدخول'),
            ),
          ],
        ),
      ),
    ),
  );
}
