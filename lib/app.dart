import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/api_client.dart';
import 'features/account/account_screen.dart';
import 'features/home/home_screen.dart';

class NadhifAuthRouter extends StatelessWidget {
  const NadhifAuthRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? auth.currentSession;
        final api = ApiClient();
        if (session == null) {
          return HomeScreen(api: api, isSignedIn: false);
        }
        return _SignedInProfileGate(
          key: ValueKey(session.user.id),
          api: api,
        );
      },
    );
  }
}

class _SignedInProfileGate extends StatefulWidget {
  const _SignedInProfileGate({super.key, required this.api});

  final ApiClient api;

  @override
  State<_SignedInProfileGate> createState() => _SignedInProfileGateState();
}

class _SignedInProfileGateState extends State<_SignedInProfileGate> {
  late Future<bool> _phoneCheck;

  @override
  void initState() {
    super.initState();
    _phoneCheck = widget.api.hasPhone();
  }

  void _retry() {
    setState(() => _phoneCheck = widget.api.hasPhone());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _phoneCheck,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تعذّر التحقق من بيانات الحساب: ${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _retry,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (snapshot.data != true) {
        return PhoneSetupScreen(api: widget.api, onSaved: _retry);
      }
      return HomeScreen(api: widget.api, isSignedIn: true);
    },
  );
}
