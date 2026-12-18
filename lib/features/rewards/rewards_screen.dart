import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../shared/sign_in_prompt.dart';

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({
    super.key,
    required this.api,
    required this.isSignedIn,
    this.isActive = false,
  });

  final ApiClient api;
  final bool isSignedIn;
  final bool isActive;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  late Future<({MyImpact impact, CommunityTotals community})> _data;

  @override
  void initState() {
    super.initState();
    if (widget.isSignedIn) _data = _load(widget.api);
  }

  @override
  void didUpdateWidget(covariant RewardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSignedIn && widget.isActive && !oldWidget.isActive) {
      _data = _load(widget.api);
    }
  }

  Future<({MyImpact impact, CommunityTotals community})> _load(
    ApiClient api,
  ) async {
    final values = await Future.wait<dynamic>([
      api.getMyImpact(),
      api.getCommunity(),
    ]);
    return (
      impact: values[0] as MyImpact,
      community: values[1] as CommunityTotals,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isSignedIn || Supabase.instance.client.auth.currentSession == null) {
      return const SignInPrompt(
        title: 'النقاط',
        message: 'سجّل الدخول لمشاهدة نقاطك وطريقة احتسابها.',
      );
    }
    final api = widget.api;
    return Scaffold(
          appBar: AppBar(
            title: const Text('النقاط'),
            actions: [
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => setState(() => _data = _load(api)),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: FutureBuilder<({MyImpact impact, CommunityTotals community})>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          snapshot.error.toString(),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: () => setState(() => _data = _load(api)),
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final data = snapshot.data!;
              return RefreshIndicator(
                onRefresh: () async => setState(() => _data = _load(api)),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      color: AppTheme.primarySoft,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.stars,
                              size: 44,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(height: 8),
                            const Text('رصيد نقاطك'),
                            Text(
                              '${data.impact.points}',
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'كيف تحصل على النقاط؟',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'يحصل قائد التنظيف وكل مشارك وافق القائد على طلبه وأكّد وصوله بصورة جديدة، على ٥٠ نقطة بعد قبول صورة التنظيف النهائية.',
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'لا تُمنح النقاط عند تخطيط المسار أو طلب الانضمام فقط.',
                              style: TextStyle(color: AppTheme.mutedForeground),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'أثر المجتمع',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 10),
                            _CommunityLine(
                              label: 'بلاغات تحتاج تنظيفًا',
                              value: data.community.dirty,
                              color: AppTheme.dirty,
                            ),
                            _CommunityLine(
                              label: 'تنظيف جارٍ',
                              value: data.community.inProgress,
                              color: AppTheme.inProgress,
                            ),
                            _CommunityLine(
                              label: 'مواقع نظيفة',
                              value: data.community.clean,
                              color: AppTheme.clean,
                            ),
                            _CommunityLine(
                              label: 'متطوعون',
                              value: data.community.volunteers,
                              color: AppTheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Card(
                      color: AppTheme.cleanSoft,
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'النقاط للمتابعة والتحفيز فقط حاليًا. لا يوجد استبدال أو عروض تجارية مفعّلة.',
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
  }
}

class _CommunityLine extends StatelessWidget {
  const _CommunityLine({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(Icons.circle, size: 9, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
