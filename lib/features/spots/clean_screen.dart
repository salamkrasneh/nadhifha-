import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../shared/photo_flow.dart';
import '../shared/sign_in_prompt.dart';
import 'cleanup_location_policy.dart';

class CleanScreen extends StatelessWidget {
  const CleanScreen({super.key, required this.api, required this.spot});

  final ApiClient api;
  final Spot spot;

  @override
  Widget build(BuildContext context) =>
      Supabase.instance.client.auth.currentSession != null
          ? _CleanForm(api: api, spot: spot)
          : const SignInPrompt(
              title: 'توثيق التنظيف',
              message: 'سجّل الدخول لحفظ صورة التنظيف والنقاط.',
            );
}

class _CleanForm extends StatefulWidget {
  const _CleanForm({required this.api, required this.spot});

  final ApiClient api;
  final Spot spot;

  @override
  State<_CleanForm> createState() => _CleanFormState();
}

class _CleanFormState extends State<_CleanForm> {
  LocatedPhoto? _photo;
  AnalyzedPhoto? _analysis;
  bool _busy = false;
  String _step = '';
  String? _error;
  double? _distance;

  Future<void> _captureAndFinish() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _step = 'التقط صورة للمكان بعد التنظيف.';
      _error = null;
      _analysis = null;
      _distance = null;
    });
    try {
      final photo = await PhotoFlow.captureWithLocation();
      if (photo == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final distance = PhotoFlow.distanceMeters(
        fromLatitude: photo.latitude,
        fromLongitude: photo.longitude,
        toLatitude: widget.spot.latitude,
        toLongitude: widget.spot.longitude,
      );
      if (distance > cleanupPhotoRadiusMeters) {
        setState(() {
          _photo = photo;
          _distance = distance;
          _busy = false;
          _step = '';
          _error =
              'صورة النظافة يجب أن تكون ضمن ${cleanupPhotoRadiusMeters.toStringAsFixed(0)} مترًا من الموقع.';
        });
        return;
      }
      setState(() {
        _photo = photo;
        _distance = distance;
        _step = 'نحلل الصورة تلقائيًا للتأكد من أن الموقع أصبح نظيفًا.';
      });
      final analyzed = await PhotoFlow.analyze(api: widget.api, photo: photo);
      setState(() => _analysis = analyzed);
      if (analyzed.analysis.status != 'clean') {
        setState(() {
          _busy = false;
          _step = '';
          _error = analyzed.analysis.status == 'dirty'
              ? 'ما زالت الصورة تظهر نفايات؛ لن تتحول النقطة إلى أخضر.'
              : 'لم نتمكن من التأكد أن المكان أصبح نظيفًا. أعد التصوير بوضوح.';
        });
        return;
      }
      _step = 'نحفظ صورة التنظيف ونحدّث حالة الموقع.';
      final result = await widget.api.cleanSpot(
        id: widget.spot.id,
        photoUrl: analyzed.photoUrl,
        latitude: photo.latitude,
        longitude: photo.longitude,
      );
      if (mounted) {
        Navigator.of(
          context,
        ).pop((spot: result.spot, awardedPoints: result.awardedPoints));
      }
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
    appBar: AppBar(title: const Text('وثّق التنظيف')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: AppTheme.inProgressSoft,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'صوّر الموقع بعد التنظيف. لا تُقبل الصورة إلا إذا كان موقع التصوير ضمن ${cleanupPhotoRadiusMeters.toStringAsFixed(0)} مترًا من النقطة، ولا تتحول إلى أخضر إلا بعد ثبوت النظافة.',
            ),
          ),
        ),
        if (_photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(_photo!.bytes, height: 240, fit: BoxFit.cover),
          ),
        if (_distance != null && _distance! <= cleanupPhotoRadiusMeters)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'المسافة المحسوبة: ${_distance!.toStringAsFixed(1)} متر',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.clean),
            ),
          ),
        if (_analysis != null)
          Card(
            color: _analysis!.analysis.status == 'clean'
                ? AppTheme.cleanSoft
                : AppTheme.dirtySoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _analysis!.analysis.status == 'clean'
                    ? 'تم التأكد من أن الصورة لا تظهر نفايات.'
                    : _analysis!.analysis.status == 'dirty'
                    ? 'ما زالت نفايات ظاهرة في الصورة.'
                    : 'الصورة غير واضحة بما يكفي.',
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _captureAndFinish,
          icon: const Icon(Icons.camera_alt_outlined),
          label: Text(_busy ? 'جارٍ التحقق...' : 'صوّر الموقع بعد التنظيف'),
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.clean,
            foregroundColor: Colors.white,
          ),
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
