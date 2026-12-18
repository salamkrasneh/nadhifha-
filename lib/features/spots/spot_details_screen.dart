import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../auth/auth_screen.dart';
import 'arrival_screen.dart';
import 'clean_screen.dart';

class SpotDetailsScreen extends StatefulWidget {
  const SpotDetailsScreen({
    super.key,
    required this.api,
    required this.initialSpot,
    required this.isSignedIn,
    required this.onAddToRoute,
  });

  final ApiClient api;
  final Spot initialSpot;
  final bool isSignedIn;
  final ValueChanged<Spot> onAddToRoute;

  @override
  State<SpotDetailsScreen> createState() => _SpotDetailsScreenState();
}

class _SpotDetailsScreenState extends State<SpotDetailsScreen> {
  late Spot _spot = widget.initialSpot;
  Future<CleanupTeam>? _teamFuture;
  bool _busy = false;
  bool _showAfterPhoto = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if ((_spot.status == 'in_progress' || _spot.status == 'clean') &&
        widget.isSignedIn) {
      _teamFuture = widget.api.getCleanupTeam(_spot.id);
    }
  }

  Future<void> _refresh(ApiClient api) async {
    try {
      final spot = await api.getSpot(_spot.id);
      Future<CleanupTeam>? team;
      if (spot.status == 'in_progress' || spot.status == 'clean') {
        team = api.getCleanupTeam(spot.id);
      }
      if (!mounted) return;
      setState(() {
        _spot = spot;
        _teamFuture = team;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _requestJoin(ApiClient api) async {
    await _perform(() async {
      await api.requestJoin(_spot.id);
      _teamFuture = api.getCleanupTeam(_spot.id);
    }, successMessage: 'أُرسل طلبك إلى مسؤول الموقع.');
  }

  Future<void> _decideJoin(ApiClient api, String memberId, bool approve) async {
    await _perform(() async {
      _teamFuture = Future.value(
        await api.decideJoin(
          id: _spot.id,
          memberId: memberId,
          approve: approve,
        ),
      );
    }, successMessage: approve ? 'تمت الموافقة على المتطوع.' : 'تم رفض الطلب.');
  }

  Future<void> _perform(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _busy = false;
        });
      }
    }
  }

  Future<void> _startArrival(ApiClient api) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ArrivalScreen(api: api, spot: _spot),
      ),
    );
    if (changed == true) {
      await _refresh(api);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تأكد وصولك. أصبحت النقطة صفراء وقيد التنظيف.'),
          ),
        );
      }
    }
  }

  Future<void> _finishCleanup(ApiClient api) async {
    final result = await Navigator.of(context)
        .push<({Spot spot, int awardedPoints})>(
          MaterialPageRoute<({Spot spot, int awardedPoints})>(
            builder: (_) => CleanScreen(api: api, spot: _spot),
          ),
        );
    if (result != null && mounted) {
      setState(() {
        _spot = result.spot;
        _teamFuture = api.getCleanupTeam(_spot.id);
        _showAfterPhoto = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم اعتماد صورة التنظيف. النقاط التي حصلت عليها: ${result.awardedPoints}.',
          ),
        ),
      );
    }
  }

  Future<void> _release(ApiClient api) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء قيادة التنظيف؟'),
        content: const Text(
          'سيعود الموقع إلى اللون الأحمر، وستُحذف طلبات الانضمام الحالية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إبقاء الموقع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إلغاء التنظيف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _perform(() async {
      final updated = await api.releaseCleanup(_spot.id);
      setState(() {
        _spot = updated;
        _teamFuture = null;
      });
    }, successMessage: 'عاد الموقع إلى قائمة المواقع الحمراء.');
  }

  Widget _detailsBody(
    BuildContext context, {
    required ApiClient? api,
    required String? userId,
  }) {
    final tone = _tone(_spot.status);
    final imageUrl = _showAfterPhoto && _spot.afterPhotoUrl != null
        ? _spot.afterPhotoUrl!
        : _spot.beforePhotoUrl;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل المكان'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: api == null ? null : () => _refresh(api),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.network(
              widget.api.publicUrl(imageUrl),
              height: 250,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 250,
                color: AppTheme.muted,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined, size: 40),
              ),
            ),
          ),
          if (_spot.afterPhotoUrl != null) ...[
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('قبل التنظيف')),
                ButtonSegment(value: true, label: Text('بعد التنظيف')),
              ],
              selected: {_showAfterPhoto},
              onSelectionChanged: (value) =>
                  setState(() => _showAfterPhoto = value.first),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Chip(
              avatar: Icon(Icons.circle, size: 12, color: tone),
              label: Text(_statusLabel(_spot.status)),
              backgroundColor: tone.withValues(alpha: .12),
              labelStyle: TextStyle(color: tone, fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            _spot.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          if (_spot.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_spot.description),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.destructive)),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'الموقع على الخريطة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_spot.latitude.toStringAsFixed(5)}, ${_spot.longitude.toStringAsFixed(5)}',
                  ),
                ],
              ),
            ),
          ),
          if (_spot.status == 'dirty') ...[
            const Card(
              color: AppTheme.dirtySoft,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'النقطة حمراء ومتاحة للجميع. يبدأ التنظيف بعد تأكيد الوصول بصورة جديدة؛ لا يوجد حد 5 أمتار للوصول.',
                ),
              ),
            ),
            if (api != null) ...[
              OutlinedButton.icon(
                onPressed: () => widget.onAddToRoute(_spot),
                icon: const Icon(Icons.add_road),
                label: const Text('أضف إلى مسار التنظيف'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : () => _startArrival(api),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('ابدأ التنظيف وصوّر الوصول'),
              ),
            ],
          ],
          if ((_spot.status == 'in_progress' || _spot.status == 'clean') &&
              api != null &&
              userId != null)
            FutureBuilder<CleanupTeam>(
              future: _teamFuture ??= api.getCleanupTeam(_spot.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(18),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Card(
                    child: ListTile(
                      title: Text(snapshot.error.toString()),
                      trailing: IconButton(
                        onPressed: () => setState(
                          () => _teamFuture = api.getCleanupTeam(_spot.id),
                        ),
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  );
                }
                return _teamPanel(
                  api: api,
                  userId: userId,
                  team: snapshot.data!,
                );
              },
            ),
          if (_spot.status == 'clean')
            const Card(
              color: AppTheme.cleanSoft,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('تم توثيق المكان كموقع نظيف.'),
              ),
            ),
          if (!widget.isSignedIn) ...[
            const Text('يمكنك مشاهدة الصور دون حساب. سجّل الدخول للمساهمة.'),
            FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
              ),
              child: const Text('تسجيل الدخول'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _teamPanel({
    required ApiClient api,
    required String userId,
    required CleanupTeam team,
  }) {
    final isLeader = team.leaderId == userId;
    final self = _firstOrNull(
      team.members.where((member) => member.userId == userId),
    );
    final canArrive =
        _spot.status == 'in_progress' &&
        !isLeader &&
        self != null &&
        self.state == 'approved' &&
        self.arrivedAt == null;
    final canSubmitClean =
        self != null &&
        self.state == 'approved' &&
        self.arrivedAt != null &&
        self.awardedPoints == 0;
    final hasPending = self?.state == 'pending';
    final rejected = self?.state == 'rejected';
    final selfAwardedPoints = self?.awardedPoints ?? 0;
    final approvedMembers = team.members
        .where((member) => member.state == 'approved')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: _spot.status == 'clean'
              ? AppTheme.cleanSoft
              : AppTheme.inProgressSoft,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _spot.status == 'clean'
                      ? 'تم توثيق نظافة الموقع'
                      : isLeader
                      ? 'أنت مسؤول التنظيف'
                      : 'التنظيف جارٍ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  _spot.status == 'clean'
                      ? 'كل عضو وافق على انضمامه ووصل للموقع يرفع صورته النظيفة بنفسه ليحصل على ${team.pointsPerMember} نقطة. يجب أن يكون موقع التصوير ضمن ${team.cleanRadiusMeters.toStringAsFixed(0)} مترًا.'
                      : 'لا يوجد حد 5 أمتار لتأكيد الوصول. بعد التنظيف، يرفع كل عضو وصل صورته النظيفة بنفسه؛ تُقبل ضمن ${team.cleanRadiusMeters.toStringAsFixed(0)} مترًا ويأخذ ${team.pointsPerMember} نقطة.',
                ),
              ],
            ),
          ),
        ),
        if (_spot.status == 'in_progress' && isLeader) ...[
          const Text(
            'طلبات الانضمام',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (team.members.where((member) => member.state == 'pending').isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('لا توجد طلبات جديدة.'),
            ),
          ...team.members
              .where((member) => member.state == 'pending')
              .map(
                (member) => Card(
                  child: ListTile(
                    title: Text(member.displayName),
                    subtitle: const Text('بانتظار موافقة مسؤول الموقع'),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: 'موافقة',
                          onPressed: _busy
                              ? null
                              : () => _decideJoin(api, member.userId, true),
                          icon: const Icon(
                            Icons.check_circle,
                            color: AppTheme.clean,
                          ),
                        ),
                        IconButton(
                          tooltip: 'رفض',
                          onPressed: _busy
                              ? null
                              : () => _decideJoin(api, member.userId, false),
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: AppTheme.destructive,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
        if (approvedMembers.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'أعضاء فريق التنظيف',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          ...approvedMembers.map(
            (member) => ListTile(
              leading: Icon(
                member.arrivedAt == null
                    ? Icons.hourglass_empty
                    : Icons.check_circle,
                color: member.arrivedAt == null
                    ? AppTheme.inProgress
                    : AppTheme.clean,
              ),
              title: Text(member.displayName),
              subtitle: Text(
                member.arrivedAt == null
                    ? 'تمت الموافقة؛ بانتظار تأكيد الوصول'
                    : member.awardedPoints > 0
                    ? 'رفع صورته وحصل على ${member.awardedPoints} نقطة'
                    : 'وصل؛ عليه رفع صورته النظيفة للحصول على النقاط',
              ),
            ),
          ),
        ],
        if (canArrive) ...[
          FilledButton.icon(
            onPressed: _busy ? null : () => _startArrival(api),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('صوّر لتأكيد وصولك'),
          ),
        ] else if (hasPending) ...[
          const Card(
            child: ListTile(
              leading: Icon(Icons.hourglass_top),
              title: Text('طلبك بانتظار موافقة مسؤول الموقع.'),
            ),
          ),
        ] else if (rejected) ...[
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('لم يوافق مسؤول الموقع على طلبك.'),
            ),
          ),
        ] else if (canSubmitClean) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : () => _finishCleanup(api),
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(
              _spot.status == 'clean'
                  ? 'وثّق تنظيفك لتحصل على النقاط'
                  : 'صوّر الموقع بعد التنظيف',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.clean,
              foregroundColor: Colors.white,
            ),
          ),
        ] else if (selfAwardedPoints > 0) ...[
          Card(
            color: AppTheme.cleanSoft,
            child: ListTile(
              leading: const Icon(Icons.check_circle, color: AppTheme.clean),
              title: Text('حصلت على $selfAwardedPoints نقطة من صورة تنظيفك.'),
            ),
          ),
        ] else if (self?.arrivedAt != null) ...[
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('تم تأكيد وصولك.'),
            ),
          ),
        ] else if (self == null && _spot.status == 'in_progress') ...[
          FilledButton.icon(
            onPressed: _busy ? null : () => _requestJoin(api),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('اطلب الانضمام للتنظيف'),
          ),
        ],
        if (_spot.status == 'in_progress' && isLeader) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : () => _release(api),
            child: const Text('إلغاء قيادة التنظيف'),
          ),
        ],
      ],
    );
  }

  Color _tone(String status) => switch (status) {
    'clean' => AppTheme.clean,
    'in_progress' => AppTheme.inProgress,
    _ => AppTheme.dirty,
  };

  String _statusLabel(String status) => switch (status) {
    'clean' => 'نظيف',
    'in_progress' => 'قيد التنظيف',
    _ => 'بحاجة لتنظيف',
  };

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    return _detailsBody(
      context,
      api: user != null ? widget.api : null,
      userId: user?.id,
    );
  }
}

T? _firstOrNull<T>(Iterable<T> values) {
  final iterator = values.iterator;
  return iterator.moveNext() ? iterator.current : null;
}
