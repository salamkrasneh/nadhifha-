import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../shared/sign_in_prompt.dart';
import '../shared/photo_flow.dart';

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.api, required this.onOpenSpot});

  final ApiClient api;
  final ValueChanged<Spot> onOpenSpot;

  @override
  Widget build(BuildContext context) =>
      Supabase.instance.client.auth.currentSession != null
          ? _ReportForm(api: api, onOpenSpot: onOpenSpot)
          : const SignInPrompt(
              title: 'وثّق نفايات',
              message: 'سجّل الدخول لتوثيق الموقع وحفظ البلاغ باسمك.',
            );
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.api, required this.onOpenSpot});

  final ApiClient api;
  final ValueChanged<Spot> onOpenSpot;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  LocatedPhoto? _photo;
  AnalyzedPhoto? _result;
  Spot? _duplicate;
  bool _busy = false;
  String _progress = '';
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _captureAndAnalyze() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = 'افتح الكاميرا وصوّر الموقع.';
      _result = null;
      _duplicate = null;
      _photo = null;
    });
    try {
      final photo = await PhotoFlow.captureWithLocation();
      if (photo == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }

      setState(() {
        _photo = photo;
        _progress = 'نتحقق من عدم وجود بلاغ قريب.';
      });
      final nearby = await widget.api.checkNearby(
        latitude: photo.latitude,
        longitude: photo.longitude,
      );
      final existing = nearby['existingSpot'];
      if (existing is Map<String, dynamic>) {
        if (mounted) {
          setState(() {
            _duplicate = Spot.fromJson(existing);
            _busy = false;
            _progress = '';
          });
        }
        return;
      }
      await _analyze(photo);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error);
        _busy = false;
        _progress = '';
      });
    }
  }

  Future<void> _analyze(LocatedPhoto photo) async {
    setState(() {
      _busy = true;
      _error = null;
      _progress = 'نحلل الصورة للتأكد من ظهور نفايات.';
    });
    try {
      final result = await PhotoFlow.analyze(api: widget.api, photo: photo);
      if (mounted) {
        setState(() {
          _result = result;
          _busy = false;
          _progress = '';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _message(error);
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Future<void> _publish() async {
    final result = _result;
    if (result == null || result.analysis.status != 'dirty' || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = 'نحفظ البلاغ على الخريطة.';
    });
    try {
      final title = _titleController.text.trim();
      final spot = await widget.api.createSpot(
        title: title.isEmpty
            ? 'موقع يحتاج تنظيف'
            : title.length < 3
            ? 'موقع: $title'
            : title,
        description: _descriptionController.text.trim(),
        latitude: result.photo.latitude,
        longitude: result.photo.longitude,
        photoUrl: result.photoUrl,
      );
      if (mounted) Navigator.of(context).pop(spot);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _message(error);
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  String _message(Object error) {
    if (error is ApiException && error.code == 'PHONE_REQUIRED') {
      return 'أضف رقم هاتفك الخاص لإكمال الحساب قبل نشر البلاغ.';
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final dirty = result?.analysis.status == 'dirty';
    final clean = result?.analysis.status == 'clean';
    final uncertain = result?.analysis.status == 'uncertain';
    return Scaffold(
      appBar: AppBar(title: const Text('وثّق نفايات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.memory(
                _photo!.bytes,
                height: 250,
                fit: BoxFit.cover,
                width: double.infinity,
              ),
            )
          else
            Container(
              height: 185,
              decoration: BoxDecoration(
                color: AppTheme.secondary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.camera_alt_outlined,
                size: 48,
                color: AppTheme.primary,
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _captureAndAnalyze,
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(_photo == null ? 'صوّر المكان' : 'أعد التصوير'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'الصورة ستكون عامة للجميع',
              style: TextStyle(color: AppTheme.mutedForeground, fontSize: 12),
            ),
          ),
          if (_duplicate != null) ...[
            Card(
              color: AppTheme.inProgressSoft,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'هذا الموقع موجود بالفعل وتم الإبلاغ عنه.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'يوجد بلاغ ضمن خمسة أمتار، حتى لو كانت الصورة من زاوية ثانية. استخدم البلاغ الموجود لتوثيق التنظيف.',
                    ),
                    TextButton(
                      onPressed: () => widget.onOpenSpot(_duplicate!),
                      child: const Text('عرض البلاغ الموجود'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (result != null) ...[
            const SizedBox(height: 8),
            _AnalysisNotice(dirty: dirty, clean: clean, uncertain: uncertain),
          ],
          if (dirty) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'اسم الموقع (اختياري)',
                hintText: 'مثال: أكياس قرب درج الحديقة',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _descriptionController,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'وصف قصير (اختياري)',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _publish,
              icon: const Icon(Icons.publish),
              label: const Text('انشر البلاغ بالأحمر'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.dirty,
                foregroundColor: Colors.white,
              ),
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(),
            const SizedBox(height: 7),
            Text(_progress, textAlign: TextAlign.center),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppTheme.destructive)),
            if (_photo != null && _result == null)
              TextButton(
                onPressed: _busy ? null : () => _analyze(_photo!),
                child: const Text('أعد تحليل الصورة'),
              ),
          ],
          if (clean)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'الصورة لا تظهر فيها نفايات واضحة؛ لن يُنشر البلاغ بالأحمر.',
                style: TextStyle(
                  color: AppTheme.clean,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (uncertain)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'لم نتمكن من التأكد من الصورة. أعد التصوير لتظهر النفايات والمكان بوضوح.',
                style: TextStyle(
                  color: AppTheme.inProgress,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AnalysisNotice extends StatelessWidget {
  const _AnalysisNotice({
    required this.dirty,
    required this.clean,
    required this.uncertain,
  });

  final bool? dirty;
  final bool? clean;
  final bool? uncertain;

  @override
  Widget build(BuildContext context) {
    final color = dirty == true
        ? AppTheme.dirty
        : clean == true
        ? AppTheme.clean
        : AppTheme.inProgress;
    final text = dirty == true
        ? 'تم التأكد من ظهور نفايات.'
        : clean == true
        ? 'لا تظهر نفايات واضحة.'
        : 'الصورة غير واضحة بما يكفي.';
    return Card(
      color: color.withValues(alpha: .12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              dirty == true
                  ? Icons.delete_outline
                  : uncertain == true
                  ? Icons.help_outline
                  : Icons.check_circle_outline,
              color: color,
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
