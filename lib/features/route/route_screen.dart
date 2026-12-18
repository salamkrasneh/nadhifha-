import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/reservation_notifications.dart';
import '../../models/spot.dart';
import '../shared/photo_flow.dart';
import '../shared/sign_in_prompt.dart';
import '../spots/arrival_screen.dart';
import 'route_reservation_expiry.dart';

class RouteScreen extends StatefulWidget {
  const RouteScreen({
    super.key,
    required this.api,
    required this.isSignedIn,
    required this.onOpenSpot,
    this.initialSpot,
    this.onSeedConsumed,
  });

  final ApiClient api;
  final bool isSignedIn;
  final ValueChanged<Spot> onOpenSpot;
  final Spot? initialSpot;
  final VoidCallback? onSeedConsumed;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final TextEditingController _search = TextEditingController();
  List<Spot> _spots = const [];
  List<int> _routeIds = const [];
  Map<int, DateTime> _routeExpiries = const {};
  List<LatLng> _routePoints = const [];
  bool _loading = true;
  bool _calculating = false;
  bool _pruningExpiredRoutes = false;
  String _travelMode = 'walking';
  String? _error;
  String? _routeSummary;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _expiryTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_pruneExpiredRoutes()),
    );
    unawaited(_load().then((_) => _consumeSeed(widget.initialSpot)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant RouteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSpot?.id != oldWidget.initialSpot?.id &&
        widget.initialSpot != null) {
      _consumeSeed(widget.initialSpot);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiryTimer?.cancel();
    _mapController.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _consumeSeed(Spot? spot) async {
    if (spot == null) return;
    final ids = [..._routeIds];
    final expiries = {..._routeExpiries};
    DateTime? addedExpiry;
    if (!ids.contains(spot.id) && ids.length < 20) {
      ids.add(spot.id);
      addedExpiry = DateTime.now().add(RouteReservationExpiry.duration);
      expiries[spot.id] = addedExpiry;
    }
    await _saveRouteState(ids, expiries);
    if (addedExpiry != null) {
      final scheduled = await _scheduleExpiry(
        spot,
        addedExpiry,
        requestPermission: true,
      );
      if (!scheduled && mounted) {
        _showMessage('اسمح بإشعارات التطبيق حتى يصلك تنبيه انتهاء الساعة.');
      }
    }
    if (mounted) {
      setState(() {
        _routeIds = ids;
        _routeExpiries = expiries;
        _routeSummary = null;
      });
      widget.onSeedConsumed?.call();
    }
  }

  void _syncMap() {
    if (!mounted) return;
    final pts = _routeIds
        .map((id) => _firstOrNull(_spots.where((s) => s.id == id)))
        .whereType<Spot>()
        .map((s) => LatLng(s.latitude, s.longitude))
        .toList();
    setState(() => _routePoints = pts);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait<dynamic>([
        widget.api.listSpots(),
        SharedPreferences.getInstance(),
      ]);
      final spots = values[0] as List<Spot>;
      final prefs = values[1] as SharedPreferences;
      final saved = prefs.getStringList('nadhif_route_ids') ?? const [];
      final savedIds = saved
          .map(int.tryParse)
          .whereType<int>()
          .toSet()
          .toList();
      final storedExpiries = RouteReservationExpiry.decode(
        prefs.getString('nadhif_route_expirations'),
      );
      final now = DateTime.now();
      final validIds = <int>[];
      final expiries = <int, DateTime>{};
      final expiredIds = <int>{};
      final staleIds = <int>{};
      for (final id in savedIds) {
        final spot = _firstOrNull(spots.where((item) => item.id == id));
        if (spot == null || spot.status != 'dirty') {
          staleIds.add(id);
          continue;
        }
        final expiry =
            storedExpiries[id] ?? now.add(RouteReservationExpiry.duration);
        if (RouteReservationExpiry.hasExpired(expiry, now)) {
          expiredIds.add(id);
          continue;
        }
        validIds.add(id);
        expiries[id] = expiry;
        if (validIds.length == 20) break;
      }
      await _saveRouteState(validIds, expiries);
      for (final id in {...expiredIds, ...staleIds}) {
        await ReservationNotifications.cancel(id);
      }
      for (final id in validIds) {
        final spot = _firstOrNull(spots.where((item) => item.id == id));
        if (spot != null) {
          await _scheduleExpiry(spot, expiries[id]!);
        }
      }
      if (!mounted) return;
      setState(() {
        _spots = spots;
        _routeIds = validIds;
        _routeExpiries = expiries;
        _loading = false;
      });
      _syncMap();
      if (expiredIds.isNotEmpty) {
        _showMessage('انتهى وقت حجز بعض المواقع وأُزيلت من مسارك.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveRouteState(
    List<int> ids,
    Map<int, DateTime> expiries,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'nadhif_route_ids',
      ids.map((id) => id.toString()).toList(),
    );
    await prefs.setString(
      'nadhif_route_expirations',
      RouteReservationExpiry.encode(expiries),
    );
  }

  Future<bool> _scheduleExpiry(
    Spot spot,
    DateTime expiresAt, {
    bool requestPermission = false,
  }) => ReservationNotifications.scheduleExpiry(
    spotId: spot.id,
    title: spot.title,
    expiresAt: expiresAt,
    requestPermission: requestPermission,
  );

  Future<void> _pruneExpiredRoutes() async {
    if (_pruningExpiredRoutes || _routeIds.isEmpty) return;
    _pruningExpiredRoutes = true;
    try {
      final now = DateTime.now();
      final expiredIds = _routeIds
          .where(
            (id) =>
                _routeExpiries[id] != null &&
                RouteReservationExpiry.hasExpired(_routeExpiries[id]!, now),
          )
          .toSet();
      if (expiredIds.isEmpty) return;
      final ids = _routeIds.where((id) => !expiredIds.contains(id)).toList();
      final expiries = Map<int, DateTime>.from(_routeExpiries)
        ..removeWhere((id, _) => expiredIds.contains(id));
      await _saveRouteState(ids, expiries);
      for (final id in expiredIds) {
        await ReservationNotifications.cancel(id);
      }
      if (!mounted) return;
      setState(() {
        _routeIds = ids;
        _routeExpiries = expiries;
        _routeSummary = null;
      });
      _syncMap();
      _showMessage('انتهت ساعة الحجز وأُزيل الموقع من مسارك.');
    } finally {
      _pruningExpiredRoutes = false;
    }
  }

  String _distanceLabel(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(1)} كم'
      : '${meters.round()} م';

  String _durationLabel(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes دقيقة تقريباً';
    return '${minutes ~/ 60} س و${minutes % 60} د';
  }

  Future<void> _toggleSpot(Spot spot) async {
    if (_calculating) return;
    final ids = [..._routeIds];
    final expiries = Map<int, DateTime>.from(_routeExpiries);
    DateTime? addedExpiry;
    if (ids.contains(spot.id)) {
      ids.remove(spot.id);
      expiries.remove(spot.id);
      await ReservationNotifications.cancel(spot.id);
    } else if (ids.length >= 20) {
      _showMessage('يمكن إضافة عشرين موقعًا كحد أقصى.');
      return;
    } else {
      ids.add(spot.id);
      addedExpiry = DateTime.now().add(RouteReservationExpiry.duration);
      expiries[spot.id] = addedExpiry;
    }
    await _saveRouteState(ids, expiries);
    final notificationScheduled = addedExpiry == null
        ? null
        : await _scheduleExpiry(spot, addedExpiry, requestPermission: true);
    if (mounted) {
      setState(() {
        _routeIds = ids;
        _routeExpiries = expiries;
        _routeSummary = null;
      });
      _syncMap();
      if (notificationScheduled == false) {
        _showMessage(
          'أُضيف الموقع، لكن اسمح بإشعارات التطبيق لتذكيرك بعد ساعة.',
        );
      }
    }
  }

  Future<void> _calculateRoute() async {
    if (_routeIds.isEmpty || _calculating) return;
    setState(() {
      _calculating = true;
      _error = null;
      _routeSummary = null;
    });
    try {
      final latest = await widget.api.listSpots();
      final now = DateTime.now();
      final availableIds = _routeIds
          .where(
            (id) =>
                (_routeExpiries[id]?.isAfter(now) ?? true) &&
                latest.any((spot) => spot.id == id && spot.status == 'dirty'),
          )
          .toList();
      if (!mounted) return;
      final removedIds = _routeIds.toSet().difference(availableIds.toSet());
      for (final id in removedIds) {
        await ReservationNotifications.cancel(id);
      }
      setState(() {
        _spots = latest;
        _routeIds = availableIds;
        _routeExpiries = Map<int, DateTime>.from(_routeExpiries)
          ..removeWhere((id, _) => !availableIds.contains(id));
      });
      await _saveRouteState(availableIds, _routeExpiries);
      final position = await PhotoFlow.currentPosition();
      final remaining = _routeIds
          .map((id) => _firstOrNull(_spots.where((spot) => spot.id == id)))
          .whereType<Spot>()
          .toList();
      if (remaining.isEmpty) {
        throw const ApiException('أضف موقعاً أحمر إلى مسارك.');
      }
      final ordered = <Spot>[];
      var curLat = position.latitude;
      var curLng = position.longitude;
      double totalMeters = 0;
      while (remaining.isNotEmpty) {
        remaining.sort((a, b) {
          final da = Geolocator.distanceBetween(curLat, curLng, a.latitude, a.longitude);
          final db = Geolocator.distanceBetween(curLat, curLng, b.latitude, b.longitude);
          return da.compareTo(db);
        });
        final next = remaining.removeAt(0);
        totalMeters += Geolocator.distanceBetween(curLat, curLng, next.latitude, next.longitude);
        ordered.add(next);
        curLat = next.latitude;
        curLng = next.longitude;
      }
      final orderedIds = ordered.map((s) => s.id).toList();
      final speedMps = _travelMode == 'walking' ? 1.35 : 9.5;
      final seconds = totalMeters / speedMps;
      final pts = [
        LatLng(position.latitude, position.longitude),
        ...ordered.map((s) => LatLng(s.latitude, s.longitude)),
      ];
      await _saveRouteState(orderedIds, _routeExpiries);
      if (!mounted) return;
      setState(() {
        _routeIds = orderedIds;
        _routePoints = pts;
        _routeSummary =
            '${_distanceLabel(totalMeters)} · ${_durationLabel(seconds)}';
        _calculating = false;
      });
      _mapController.move(pts.first, 13.5);
    } catch (error) {
      if (mounted) {
        setState(() {
          _calculating = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _beginFirstSite(ApiClient api) async {
    final id = _routeIds.isEmpty ? null : _routeIds.first;
    final spot = _firstOrNull(_spots.where((item) => item.id == id));
    if (spot == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ArrivalScreen(api: api, spot: spot),
      ),
    );
    if (changed == true) {
      await _load();
      _showMessage('تم تأكيد الوصول. تحولت النقطة إلى قيد التنظيف.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isSignedIn || Supabase.instance.client.auth.currentSession == null) {
      return const SignInPrompt(
        title: 'مسارات التنظيف',
        message: 'سجّل الدخول لحفظ المواقع التي تريد تنظيفها.',
      );
    }
    final api = widget.api;
    final query = _search.text.trim().toLowerCase();
    final available = _spots
        .where((spot) => spot.status == 'dirty')
        .where(
          (spot) =>
              query.isEmpty || spot.title.toLowerCase().contains(query),
        )
        .toList();
    return Scaffold(
          appBar: AppBar(
            title: const Text('مسار التنظيف'),
            actions: [
              IconButton(
                tooltip: 'تحديث',
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                  children: [
                    Card(
                      color: AppTheme.primarySoft,
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'هذه خطة شخصية لمدة ساعة وليست حجزًا حصريًا؛ تبقى النقطة حمراء ومتاحة للجميع حتى تؤكد وصولك بصورة جديدة. لا يوجد حد 5 أمتار للوصول، لكن صورة النظافة تحتاج GPS ضمن 50 مترًا بعد تحليلها. اسمح بالإشعارات ليصلك تنبيه انتهاء الساعة.',
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 230,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: FlutterMap(
                          mapController: _mapController,
                          options: const MapOptions(
                            initialCenter: LatLng(32.545, 35.920),
                            initialZoom: 12.0,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.emanoosteam.nadefha',
                            ),
                            if (_routePoints.length >= 2)
                              PolylineLayer(
                                polylines: [
                                  Polyline(
                                    points: _routePoints,
                                    color: AppTheme.primary,
                                    strokeWidth: 4,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: _spots
                                  .where((s) => s.status == 'dirty')
                                  .map(
                                    (s) => Marker(
                                      point: LatLng(s.latitude, s.longitude),
                                      width: 34,
                                      height: 34,
                                      child: GestureDetector(
                                        onTap: () => widget.onOpenSpot(s),
                                        child: Icon(
                                          Icons.location_on,
                                          color: _routeIds.contains(s.id)
                                              ? AppTheme.primary
                                              : AppTheme.dirty,
                                          size: 30,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'ابحث عن موقع أحمر',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'walking',
                          icon: Icon(Icons.directions_walk),
                          label: Text('مشي'),
                        ),
                        ButtonSegment(
                          value: 'driving',
                          icon: Icon(Icons.directions_car),
                          label: Text('سيارة'),
                        ),
                      ],
                      selected: {_travelMode},
                      onSelectionChanged: (value) {
                        setState(() {
                          _travelMode = value.first;
                          _routeSummary = null;
                        });
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(color: AppTheme.destructive),
                      ),
                    ],
                    if (_routeSummary != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'الطريق المقترح: $_routeSummary',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'مواقع مساري (${_routeIds.length}/20)',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    ..._routeIds.map((id) {
                      final spot = _firstOrNull(
                        _spots.where((item) => item.id == id),
                      );
                      if (spot == null) return const SizedBox.shrink();
                      return _RouteSpotTile(
                        spot: spot,
                        selected: true,
                        onTap: () => widget.onOpenSpot(spot),
                        onToggle: () => _toggleSpot(spot),
                      );
                    }),
                    const SizedBox(height: 8),
                    const Text(
                      'أضف إلى المسار',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (available.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('لا توجد مواقع حمراء تطابق البحث.'),
                      )
                    else
                      ...available.map(
                        (spot) => _RouteSpotTile(
                          spot: spot,
                          selected: _routeIds.contains(spot.id),
                          onTap: () => widget.onOpenSpot(spot),
                          onToggle: () => _toggleSpot(spot),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _calculating || _routeIds.isEmpty
                          ? null
                          : _calculateRoute,
                      icon: _calculating
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.alt_route),
                      label: Text(
                        _calculating
                            ? 'نحسب الطريق...'
                            : _routeIds.length == 1
                            ? 'احسب الطريق إلى الموقع'
                            : 'احسب أفضل ترتيب للطريق',
                      ),
                    ),
                    if (_routeIds.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _beginFirstSite(api),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('وصلت إلى أول موقع'),
                      ),
                    ],
                  ],
                ),
        );
  }
}

class _RouteSpotTile extends StatelessWidget {
  const _RouteSpotTile({
    required this.spot,
    required this.selected,
    required this.onTap,
    required this.onToggle,
  });

  final Spot spot;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: onTap,
      leading: const CircleAvatar(backgroundColor: AppTheme.dirty, radius: 8),
      title: Text(spot.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        spot.description.isEmpty ? 'موقع يحتاج تنظيف' : spot.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        tooltip: selected ? 'إزالة من المسار' : 'إضافة إلى المسار',
        onPressed: onToggle,
        icon: Icon(
          selected ? Icons.remove_circle_outline : Icons.add_circle_outline,
        ),
      ),
    ),
  );
}

T? _firstOrNull<T>(Iterable<T> values) {
  final iterator = values.iterator;
  return iterator.moveNext() ? iterator.current : null;
}
