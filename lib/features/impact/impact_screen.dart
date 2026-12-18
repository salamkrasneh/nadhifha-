import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../account/account_screen.dart';
import '../shared/sign_in_prompt.dart';

class ImpactScreen extends StatefulWidget {
  const ImpactScreen({
    super.key,
    required this.api,
    required this.isSignedIn,
    required this.onOpenSpot,
    this.isActive = false,
  });

  final ApiClient api;
  final bool isSignedIn;
  final ValueChanged<Spot> onOpenSpot;
  final bool isActive;

  @override
  State<ImpactScreen> createState() => _ImpactScreenState();
}

class _ImpactScreenState extends State<ImpactScreen> {
  late Future<MyImpact> _impact;

  @override
  void initState() {
    super.initState();
    if (widget.isSignedIn) _impact = widget.api.getMyImpact();
  }

  @override
  void didUpdateWidget(covariant ImpactScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSignedIn && widget.isActive && !oldWidget.isActive) {
      _impact = widget.api.getMyImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (!widget.isSignedIn || user == null) {
      return const SignInPrompt(
        title: 'أثري',
        message: 'سجّل الدخول لمشاهدة نقاطك وبلاغاتك وصور التنظيف.',
      );
    }
    final api = widget.api;
    return Scaffold(
          appBar: AppBar(
            title: const Text('أثري'),
            actions: [
              IconButton(
                tooltip: 'حسابي',
                onPressed: () => _openAccount(api, user.email),
                icon: const Icon(Icons.person_outline),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => setState(() => _impact = api.getMyImpact()),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: FutureBuilder<MyImpact>(
            future: _impact,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ErrorPanel(
                  error: snapshot.error.toString(),
                  retry: () => setState(() => _impact = api.getMyImpact()),
                );
              }
              final impact = snapshot.data!;
              return RefreshIndicator(
                onRefresh: () async =>
                    setState(() => _impact = api.getMyImpact()),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                  children: [
                    Card(
                      color: AppTheme.primarySoft,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.stars,
                              size: 42,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('نقاطك'),
                                Text(
                                  '${impact.points}',
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _CountCard(
                            value: impact.reportedCount,
                            label: 'بلاغات',
                            color: AppTheme.dirty,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CountCard(
                            value: impact.cleanedCount,
                            label: 'تنظيفات',
                            color: AppTheme.clean,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SectionTitle(
                      title: 'الصور التي وثّقتها',
                      count: impact.reports.length,
                    ),
                    if (impact.reports.isEmpty)
                      const _EmptyMessage(
                        message:
                            'لم تضف بلاغات بعد. صور موقعًا تظهر فيه نفايات.',
                      )
                    else
                      ...impact.reports.map(
                        (spot) => _ImpactSpotCard(
                          api: api,
                          spot: spot,
                          label: 'الصورة الأصلية',
                          imageUrl: spot.beforePhotoUrl,
                          color: AppTheme.dirty,
                          onTap: () => widget.onOpenSpot(spot),
                        ),
                      ),
                    const SizedBox(height: 16),
                    _SectionTitle(
                      title: 'المواقع التي نظّفتها',
                      count: impact.cleanups.length,
                    ),
                    if (impact.cleanups.isEmpty)
                      const _EmptyMessage(
                        message: 'عند توثيق تنظيف موقع، ستظهر صورته هنا.',
                      )
                    else
                      ...impact.cleanups.map(
                        (spot) => _ImpactSpotCard(
                          api: api,
                          spot: spot,
                          label: 'قبل التنظيف وبعده',
                          imageUrl: spot.afterPhotoUrl ?? spot.beforePhotoUrl,
                          color: AppTheme.clean,
                          onTap: () => widget.onOpenSpot(spot),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
  }

  Future<void> _openAccount(ApiClient api, String? email) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(api: api, email: email),
      ),
    );
    if (mounted) setState(() => _impact = api.getMyImpact());
  }
}

class _ImpactSpotCard extends StatelessWidget {
  const _ImpactSpotCard({
    required this.api,
    required this.spot,
    required this.label,
    required this.imageUrl,
    required this.color,
    required this.onTap,
  });

  final ApiClient api;
  final Spot spot;
  final String label;
  final String imageUrl;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Image.network(
            api.publicUrl(imageUrl),
            height: 190,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              height: 190,
              color: AppTheme.muted,
              child: const Icon(Icons.broken_image_outlined, size: 42),
            ),
          ),
          ListTile(
            leading: Icon(Icons.image_outlined, color: color),
            title: Text(
              spot.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(label),
            trailing: const Icon(Icons.chevron_left),
          ),
        ],
      ),
    ),
  );
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.value,
    required this.label,
    required this.color,
  });

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(Icons.circle, size: 11, color: color),
          const SizedBox(width: 7),
          Expanded(child: Text(label)),
          Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Text('$count'),
      ],
    ),
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error, required this.retry});
  final String error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(error, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          FilledButton(onPressed: retry, child: const Text('إعادة المحاولة')),
        ],
      ),
    ),
  );
}
