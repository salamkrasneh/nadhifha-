import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _isSignUp = false;
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    final email = _email.text.trim();
    final password = _password.text;
    final phone = _phone.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'كلمة المرور يجب أن تكون ٦ أحرف على الأقل.');
      return;
    }
    if (_isSignUp && !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      setState(
        () => _error = 'اكتب رقم الهاتف مع رمز الدولة، مثل +96279XXXXXXX.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (_isSignUp) {
        final name = _name.text.trim();
        final resp = await auth.signUp(
          email: email,
          password: password,
          data: name.isEmpty ? null : {'full_name': name},
        );
        if (resp.session == null) {
          await auth.signInWithPassword(email: email, password: password);
        }
        if (auth.currentUser != null) {
          await ApiClient().savePhone(phone);
        }
      } else {
        await auth.signInWithPassword(email: email, password: password);
      }
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _error = _translateAuthError(e.message);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException
              ? e.message
              : 'تعذّر إتمام تسجيل الدخول. تحقق من الاتصال.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'nadhif://auth-callback',
      );
      if (mounted) {
        setState(() => _loading = false);
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _error = _translateAuthError(e.message);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'تعذّر فتح تسجيل الدخول عبر Google.';
          _loading = false;
        });
      }
    }
  }

  String _translateAuthError(String msg) {
    final lower = msg.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
    }
    if (lower.contains('already registered')) {
      return 'هذا البريد مسجّل مسبقاً. جرّب تسجيل الدخول.';
    }
    if (lower.contains('email not confirmed')) {
      return 'يرجى تأكيد البريد الإلكتروني أولاً من الرسالة المرسلة إليك.';
    }
    return msg;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_isSignUp ? 'إنشاء حساب' : 'تسجيل الدخول')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.eco_outlined, size: 48, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(
            _isSignUp ? 'انضم إلى مبادرة نظفها' : 'مرحباً بك في نظفها',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'سجّل الدخول لتوثيق المواقع، قيادة فرق التنظيف، وجمع نقاط أثرك.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mutedForeground),
          ),
          const SizedBox(height: 20),
          if (_isSignUp) ...[
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'الاسم (اختياري)',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            decoration: const InputDecoration(
              labelText: 'البريد الإلكتروني',
              hintText: 'name@example.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
          if (_isSignUp) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              decoration: const InputDecoration(
                labelText: 'رقم الهاتف مع رمز الدولة',
                hintText: '+96279XXXXXXX',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppTheme.destructive)),
          ],
          if (_info != null) ...[
            const SizedBox(height: 12),
            Text(_info!, style: const TextStyle(color: AppTheme.clean)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _submitEmail,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.primaryForeground,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_isSignUp ? 'إنشاء حساب' : 'تسجيل الدخول'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _loading ? null : _signInWithGoogle,
            icon: const Icon(Icons.g_mobiledata, size: 26),
            label: const Text('المتابعة باستخدام Google'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _loading
                ? null
                : () => setState(() {
                      _isSignUp = !_isSignUp;
                      _error = null;
                      _info = null;
                    }),
            child: Text(
              _isSignUp
                  ? 'لديك حساب بالفعل؟ سجّل الدخول'
                  : 'مستخدم جديد؟ أنشئ حساباً الآن',
            ),
          ),
        ],
      ),
    ),
  );
}
