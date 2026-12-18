import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../models/spot.dart';
import '../account/account_screen.dart';
import '../auth/auth_screen.dart';
import '../impact/impact_screen.dart';
import '../report/report_screen.dart';
import '../rewards/rewards_screen.dart';
import '../route/route_screen.dart';
import '../spots/spot_details_screen.dart';
import 'map_home_layout.dart';

enum _Filter { all, dirty, inProgress, clean }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api, required this.isSignedIn});

  final ApiClient api;
  final bool isSignedIn;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MapController _mapController = MapController();
  Timer? _refreshTimer;
  List<Spot> _spots = const [];
  CommunityTotals? _community;
  _Filter _filter = _Filter.all;
  bool _cleaningMode = false;
  bool _loading = true;
  int _tabIndex = 0;
  Spot? _routeSeed;
  String _search = '';
  bool _showList = false;
  String? _dataError;
  LatLng? _userLocation;

  static const _regions = <String, ({LatLng center, double zoom})>{
    'area': (center: LatLng(32.545, 35.920), zoom: 11.8),
    'irbid': (center: LatLng(32.5568, 35.8469), zoom: 13.5),
    'hawwara': (center: LatLng(32.5315, 35.9108), zoom: 14.2),
    'ramtha': (center: LatLng(32.5592, 36.0069), zoom: 13.5),
  };

  @override
  void initState() {
    super.initState();
    _loadData();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadData(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _dataError = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        widget.api.listSpots(),
        widget.api.getCommunity(),
      ]);
      if (!mounted) return;
      setState(() {
        _spots = results[0] as List<Spot>;
        _community = results[1] as CommunityTotals;
        _loading = false;
        _dataError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _dataError = error.toString();
      });
    }
  }

  List<Spot> get _filtered {
    final status = switch (_filter) {
      _Filter.all => null,
      _Filter.dirty => 'dirty',
      _Filter.inProgress => 'in_progress',
      _Filter.clean => 'clean',
    };
    final byStatus = status == null
        ? _spots
        : _spots.where((spot) => spot.status == status).toList();
    final query = _search.trim().toLowerCase();
    return query.isEmpty
        ? byStatus
        : byStatus
              .where(
                (spot) => '${spot.title} ${spot.description}'
                    .toLowerCase()
                    .contains(query),
              )
              .toList();
  }

  Future<void> _openSpot(int id) async {
    final matches = _spots.where((item) => item.id == id);
    if (!mounted || matches.isEmpty) return;
    await _openSpotDetails(matches.first);
  }

  Future<void> _openSpotDetails(Spot spot) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SpotDetailsScreen(
          api: widget.api,
          initialSpot: spot,
          isSignedIn: widget.isSignedIn,
          onAddToRoute: (selected) {
            Navigator.of(context).popUntil((route) => route.isFirst);
            _addToRoute(selected);
          },
        ),
      ),
    );
    if (mounted) _loadData(silent: true);
  }

  Future<void> _openReport() async {
    final created = await Navigator.of(context).push<Spot>(
      MaterialPageRoute<Spot>(
        builder: (_) => ReportScreen(
          api: widget.api,
          onOpenSpot: (spot) => _openSpotDetails(spot),
        ),
      ),
    );
    if (created != null) await _loadData();
  }

  void _startCleaningSelection() {
    setState(() {
      _filter = _Filter.dirty;
      _cleaningMode = true;
    });
  }

  void _addToRoute(Spot spot) {
    setState(() {
      _routeSeed = spot;
      _tabIndex = 1;
    });
  }

  Future<void> _locateMe() async {
    try {
      final position = await _currentPosition();
      final target = LatLng(position.latitude, position.longitude);
      if (!mounted) return;
      setState(() => _userLocation = target);
      if (!_showList) {
        _mapController.move(target, 15.5);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<Position> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ApiException('فعّل خدمة الموقع (GPS) ثم حاول مرة أخرى.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const ApiException('نحتاج إذن الموقع لتحديد مكانك.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ApiException(
        'إذن الموقع مرفوض نهائياً. اسمح به من إعدادات الهاتف.',
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  void _openAccountOrAuth() {
    final user = Supabase.instance.client.auth.currentUser;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => user == null
            ? const AuthScreen()
            : AccountScreen(api: widget.api, email: user.email),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _mapTab(),
          RouteScreen(
            api: widget.api,
            isSignedIn: widget.isSignedIn,
            onOpenSpot: _openSpotDetails,
            initialSpot: _routeSeed,
            onSeedConsumed: () {
              if (mounted) setState(() => _routeSeed = null);
            },
          ),
          ImpactScreen(
            api: widget.api,
            isSignedIn: widget.isSignedIn,
            onOpenSpot: _openSpotDetails,
            isActive: _tabIndex == 2,
          ),
          RewardsScreen(
            api: widget.api,
            isSignedIn: widget.isSignedIn,
            isActive: _tabIndex == 3,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'الخريطة',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'مساراتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.volunteer_activism_outlined),
            selectedIcon: Icon(Icons.volunteer_activism),
            label: 'إنجازي',
          ),
          NavigationDestination(
            icon: Icon(Icons.stars_outlined),
            selectedIcon: Icon(Icons.stars),
            label: 'النقاط',
          ),
        ],
      ),
    );
  }

  Widget _mapTab() =>
      MapHomeLayout(header: _header(), map: _mapBody(), actions: _actionBar());

  Widget _mapBody() {
    if (_showList) {
      return RefreshIndicator(
        onRefresh: _loadData,
        child: _filtered.isEmpty
            ? ListView(
                children: const [
                  Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(
                      'لا توجد مواقع تطابق البحث.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _filtered.length,
                itemBuilder: (_, index) => _SpotListTile(
                  spot: _filtered[index],
                  onTap: () => _openSpot(_filtered[index].id),
                ),
              ),
      );
    }

    if (_dataError != null && _spots.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                size: 42,
                color: AppTheme.destructive,
              ),
              const SizedBox(height: 12),
              Text(_dataError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _loadData(),
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    final initialRegion = _regions['area']!;
    final markers = _filtered.map((spot) {
      final color = switch (spot.status) {
        'clean' => AppTheme.clean,
        'in_progress' => AppTheme.inProgress,
        _ => AppTheme.dirty,
      };
      return Marker(
        point: LatLng(spot.latitude, spot.longitude),
        width: 40,
        height: 40,
        child: GestureDetector(
          onTap: () => _openSpot(spot.id),
          child: Icon(
            Icons.location_on,
            color: color,
            size: 36,
            shadows: const [
              Shadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2)),
            ],
          ),
        ),
      );
    }).toList();

    if (_userLocation != null) {
      markers.add(
        Marker(
          point: _userLocation!,
          width: 24,
          height: 24,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blueAccent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: initialRegion.center,
        initialZoom: initialRegion.zoom,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.emanoosteam.nadefha',
        ),
        MarkerLayer(markers: markers),
      ],
    );
  }

  Widget _header() => Card(
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.location_on, color: AppTheme.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'نظفها',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _community == null
                          ? 'خريطة حيّك المشتركة'
                          : '${_community!.dirty} متسخ · ${_community!.inProgress} قيد التنظيف · ${_community!.clean} نظيف',
                      style: const TextStyle(
                        color: AppTheme.mutedForeground,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: widget.isSignedIn ? 'حسابي' : 'تسجيل الدخول',
                onPressed: _openAccountOrAuth,
                icon: Icon(
                  widget.isSignedIn
                      ? Icons.account_circle
                      : Icons.login,
                  color: AppTheme.primary,
                ),
              ),
              IconButton(
                tooltip: 'موقعي الحالي',
                onPressed: _locateMe,
                icon: const Icon(Icons.my_location, color: AppTheme.primary),
              ),
              IconButton(
                tooltip: 'تحديث الخريطة',
                onPressed: () => _loadData(),
                icon: _loading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'ابحث عن موقع',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              IconButton(
                tooltip: _showList ? 'عرض الخريطة' : 'عرض القائمة',
                onPressed: () => setState(() => _showList = !_showList),
                icon: Icon(_showList ? Icons.map_outlined : Icons.list),
              ),
              PopupMenuButton<String>(
                tooltip: 'اختيار المنطقة',
                icon: const Icon(Icons.location_city),
                onSelected: (key) {
                  final region = _regions[key];
                  if (region != null && !_showList) {
                    _mapController.move(region.center, region.zoom);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'area', child: Text('كل المنطقة')),
                  PopupMenuItem(value: 'irbid', child: Text('إربد')),
                  PopupMenuItem(value: 'hawwara', child: Text('حوارة')),
                  PopupMenuItem(value: 'ramtha', child: Text('الرمثا')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                _filterChip('الكل', _Filter.all, AppTheme.primary),
                _filterChip('بحاجة لتنظيف', _Filter.dirty, AppTheme.dirty),
                _filterChip(
                  'قيد التنظيف',
                  _Filter.inProgress,
                  AppTheme.inProgress,
                ),
                _filterChip('نظيف', _Filter.clean, AppTheme.clean),
              ],
            ),
          ),
          if (_cleaningMode)
            Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.dirtySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _spots.where((spot) => spot.status == 'dirty').isEmpty
                    ? 'ما في نقاط حمراء حالياً. وثّق موقع نفايات أولاً.'
                    : 'اختر نقطة حمراء من الخريطة لعرض تفاصيلها وخطوات التنظيف.',
                style: const TextStyle(
                  color: AppTheme.dirty,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (_dataError != null && _spots.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _dataError!,
                style: const TextStyle(
                  color: AppTheme.destructive,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _filterChip(String label, _Filter filter, Color color) {
    final selected = _filter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() {
          _filter = filter;
          _cleaningMode = false;
        });
      },
      selectedColor: color,
      backgroundColor: AppTheme.card,
      labelStyle: TextStyle(
        color: selected ? AppTheme.primaryForeground : AppTheme.foreground,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(color: selected ? color : AppTheme.border),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _actionBar() =>
      HomeMapActions(onDocument: _openReport, onClean: _startCleaningSelection);
}

class _SpotListTile extends StatelessWidget {
  const _SpotListTile({required this.spot, required this.onTap});

  final Spot spot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = switch (spot.status) {
      'clean' => AppTheme.clean,
      'in_progress' => AppTheme.inProgress,
      _ => AppTheme.dirty,
    };
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(backgroundColor: tone, radius: 7),
        title: Text(spot.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          spot.description,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_left),
      ),
    );
  }
}
