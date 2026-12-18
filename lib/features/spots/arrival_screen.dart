import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../shared/photo_flow.dart';
import '../shared/sign_in_prompt.dart';

class ArrivalScreen extends StatelessWidget {
  const ArrivalScreen({super.key, required this.api, required this.spot});

  final ApiClient api;
  final Spot spot;

  @override
  Widget build(BuildContext context) =>
      Supabase.instance.client.auth.currentSession != null
          ? _ArrivalForm(api: api, spot: spot)
          : const SignInPrompt(
              title: 'تأكيد الوصول',
              message: 'سجّل الدخول لتأكيد وصولك إلى موقع التنظيف.',
            );
}

class _ArrivalForm extends StatefulWidget {
  const _ArrivalForm({required this.api, required this.spot});

  final ApiClient api;
  final Spot spot;

  @override
  State<_ArrivalForm> createState() => _ArrivalFormState();
}

class _ArrivalFormState extends State<_ArrivalForm> {
  LocatedPhoto? _photo;
  AnalyzedPhoto? _analysis;
  bool _busy = false;
  String _step = '';
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _analysis = null;
      _step = 'نبدأ التحقق من الوصول.';
    });
    try {
      final ticket = await widget.api.beginArrival(widget.spot.id);
      final ticketId = ticket['ticket'] as String?;
      if (ticketId == null) {
        throw const ApiException('لم يصل رمز تأكيد الوصول.');
      }
      setState(() => _step = 'التقط صورة جديدة للموقع من الكاميرا.');
      final photo = await PhotoFlow.captureWithLocation();
      if (photo == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      setState(() {
        _photo = photo;
        _step = 'نحلل الصورة تلقائيًا ثم نرسل تأكيد الوصول.';
      });
      final analyzed = await PhotoFlow.analyze(api: widget.api, photo: photo);
      if (analyzed.analysis.status == 'uncertain') {
        setState(() {
          _analysis = analyzed;
          _busy = false;
          _step = '';
          _error = 'الصورة غير واضحة بما يكفي لتأكيد الموقع. أعد التصوير.';
        });
        return;
      }
      await widget.api.confirmArrival(
        id: widget.spot.id,
        ticket: ticketId,
        photoUrl: analyzed.photoUrl,
        latitude: photo.latitude,
        longitude: photo.longitude,
        accuracy: photo.accuracy,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _busy = false;
          _step = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تأكيد الوصول')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: AppTheme.dirtySoft,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'الموقع: ${widget.spot.title}\nالتقط صورة جديدة لتأكيد وصولك. يُحفظ موقع التصوير، لكن الوصول لا يُرفض بسبب حد الخمسة أمتار. اختيار الموقع وحده لا يبدأ التنظيف.',
            ),
          ),
        ),
        if (_photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(_photo!.bytes, height: 240, fit: BoxFit.cover),
          ),
        if (_analysis != null)
          Card(
            color: _analysis!.analysis.status == 'uncertain'
                ? AppTheme.inProgressSoft
                : AppTheme.cleanSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _analysis!.analysis.status == 'uncertain'
                    ? 'الصورة غير واضحة؛ أعد تصوير المكان.'
                    : 'تم تحليل الصورة.',
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _confirm,
          icon: const Icon(Icons.camera_alt_outlined),
          label: Text(_busy ? 'جارٍ التحقق...' : 'صوّر لتأكيد وصولك'),
        ),
        if (_busy) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text(_step, textAlign: TextAlign.center),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: AppTheme.destructive)),
        ],
      ],
    ),
  );
}
