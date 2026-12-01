import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../shared/widgets/carfixzi_button.dart';
import '../../../../app/routes/app_routes.dart';

/// D10: Workshop Locator & Discovery Map Screen
/// Uses OpenStreetMap via flutter_map + latlong2 with visible attribution,
/// search filters, verified workshop pins, and fallback card list.
class WorkshopLocatorView extends StatefulWidget {
  const WorkshopLocatorView({super.key});

  @override
  State<WorkshopLocatorView> createState() => _WorkshopLocatorViewState();
}

class _WorkshopLocatorViewState extends State<WorkshopLocatorView> {
  final MapController _mapController = MapController();
  String _selectedFilter = 'All Centers';

  final List<String> _filters = [
    'All Centers',
    'Certified Workshops',
    'Mobile Wash',
    'Brake & Suspension',
    'Open Now',
  ];

  // Verified workshop seed pins for pilot city (Sahiwal)
  final List<Map<String, dynamic>> _workshops = [
    {
      'id': 'ws_01',
      'name': 'Apex GT Motorwerks',
      'category': 'Engine & Transmission Specialist',
      'address': 'High Street Commercial Zone, Sahiwal',
      'point': const LatLng(30.6682, 73.1114),
      'rating': '4.9',
      'distance': '1.2 km',
      'isOpen': true,
      'badge': 'Tier-1 Verified',
      'tags': ['Certified Workshops', 'Brake & Suspension'],
    },
    {
      'id': 'ws_02',
      'name': 'Precision Auto Detailing & Wash',
      'category': 'Mobile Detailing & Ceramic Wash',
      'address': 'Civil Lines Road, Sahiwal',
      'point': const LatLng(30.6720, 73.1180),
      'rating': '4.8',
      'distance': '2.1 km',
      'isOpen': true,
      'badge': 'Mobile Wash Partner',
      'tags': ['Mobile Wash'],
    },
    {
      'id': 'ws_03',
      'name': 'Bayside Mechanics Hub',
      'category': 'General Auto Care & Suspension',
      'address': 'GT Road Bypass, Sahiwal',
      'point': const LatLng(30.6610, 73.1050),
      'rating': '4.7',
      'distance': '3.4 km',
      'isOpen': false,
      'badge': 'Verified Partner',
      'tags': ['Certified Workshops', 'Brake & Suspension'],
    },
  ];

  /// Published workshops loaded from Firestore (partners collection).
  List<Map<String, dynamic>> _dbWorkshops = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  @override
  void initState() {
    super.initState();
    try {
      _subscription = FirebaseFirestore.instance
          .collection(FirestorePaths.partners)
          .where('published', isEqualTo: true)
          .snapshots()
          .listen((snap) {
        final center = LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude);
        const distance = Distance();
        final list = <Map<String, dynamic>>[];
        for (final doc in snap.docs) {
          final d = doc.data();
          final geo = d['location'];
          if (geo is! GeoPoint) continue; // Needs a map position to be shown
          final point = LatLng(geo.latitude, geo.longitude);
          final km = distance.as(LengthUnit.Meter, center, point) / 1000;
          list.add({
            'id': doc.id,
            'name': (d['name'] ?? 'Workshop').toString(),
            'category': (d['category'] ?? 'Verified Workshop').toString(),
            'address': (d['address'] ?? '').toString(),
            'point': point,
            'rating': '${d['rating'] ?? '4.5'}',
            'distance': '${km.toStringAsFixed(1)} km',
            'isOpen': d['isOpen'] ?? true,
            'badge': (d['badge'] ?? 'Verified Partner').toString(),
            'tags': List<String>.from((d['tags'] as List?) ?? const ['Certified Workshops']),
          });
        }
        if (mounted) setState(() => _dbWorkshops = list);
      }, onError: (e) => debugPrint('[WorkshopLocator] Could not load workshops: $e'));
    } catch (e) {
      debugPrint('[WorkshopLocator] Firestore unavailable: $e');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  /// Database workshops when available, otherwise the built-in pilot list.
  List<Map<String, dynamic>> get _allWorkshops => _dbWorkshops.isNotEmpty ? _dbWorkshops : _workshops;

  /// Workshops matching the selected filter chip (drives both map pins and list).
  List<Map<String, dynamic>> get _filteredWorkshops {
    switch (_selectedFilter) {
      case 'All Centers':
        return _allWorkshops;
      case 'Open Now':
        return _allWorkshops.where((ws) => ws['isOpen'] == true).toList();
      default:
        return _allWorkshops
            .where((ws) => (ws['tags'] as List).contains(_selectedFilter))
            .toList();
    }
  }

  void _selectFilter(String filter) {
    setState(() => _selectedFilter = filter);
    final matches = _filteredWorkshops;
    if (matches.isEmpty) return;
    if (matches.length == 1) {
      _mapController.move(matches.first['point'] as LatLng, 15.0);
    } else {
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: matches.map((ws) => ws['point'] as LatLng).toList(),
          padding: const EdgeInsets.all(48),
          maxZoom: 15.0,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Find Workshops', style: AppTypography.headlineSmall),
        actions: [
          IconButton(
            tooltip: 'Pilot City Info',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () {
              Get.defaultDialog(
                title: 'Pilot Geography',
                middleText:
                    'CARFIXZI is currently active in Sahiwal, Pakistan for the verified pilot evaluation.',
                textConfirm: 'Got it',
                confirmTextColor: AppColors.darkSlate,
                buttonColor: AppColors.accentGold,
                onConfirm: () => Get.back(),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Filter Pills Row
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filters.length,
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final isSelected = filter == _selectedFilter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter),
                    selected: isSelected,
                    labelStyle: AppTypography.labelSmall.copyWith(
                      color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    backgroundColor: AppColors.surfaceContainerLowest,
                    selectedColor: AppColors.primaryContainer,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                    side: BorderSide(
                      color: isSelected ? Colors.transparent : const Color.fromRGBO(45, 49, 66, 0.12),
                    ),
                    showCheckmark: false,
                    onSelected: (_) => _selectFilter(filter),
                  ),
                );
              },
            ),
          ),

          // Interactive OpenStreetMap (flutter_map)
          Expanded(
            flex: 5,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude),
                    initialZoom: 14.0,
                  ),
                  children: [
                    // OpenStreetMap Raster Tiles
                    TileLayer(
                      urlTemplate: AppConstants.osmTileUrl,
                      userAgentPackageName: AppConstants.osmUserAgent,
                    ),

                    // Verified Workshop Markers
                    MarkerLayer(
                      markers: _filteredWorkshops.map((ws) {
                        return Marker(
                          point: ws['point'] as LatLng,
                          width: 44,
                          height: 44,
                          child: GestureDetector(
                            onTap: () {
                              _showWorkshopBottomSheet(context, ws);
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.accentGold, width: 2.5),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.build_circle_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),

                // OSM Mandatory Attribution Bar
                Positioned(
                  bottom: 6,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      AppConstants.osmAttribution,
                      style: AppTypography.labelSmall.copyWith(
                        fontSize: 10,
                        color: AppColors.darkSlate,
                      ),
                    ),
                  ),
                ),

                // Map Recenter Button
                Positioned(
                  top: 12,
                  right: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'recenter_map',
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                    onPressed: () {
                      _mapController.move(
                        LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude),
                        14.0,
                      );
                    },
                    child: const Icon(Icons.my_location_rounded),
                  ),
                ),
              ],
            ),
          ),

          // Workshop List Cards
          Expanded(
            flex: 4,
            child: _filteredWorkshops.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No verified centers match "$_selectedFilter" right now.',
                        style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _filteredWorkshops.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final ws = _filteredWorkshops[index];
                return _WorkshopListTile(
                  workshop: ws,
                  onTap: () => _showWorkshopBottomSheet(context, ws),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showWorkshopBottomSheet(BuildContext context, Map<String, dynamic> ws) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatusBadge(
                    label: ws['badge'] as String,
                    variant: StatusBadgeVariant.accent,
                  ),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(ws['rating'] as String, style: AppTypography.labelMedium),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                ws['name'] as String,
                style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                ws['category'] as String,
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 16, color: AppColors.outline),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      ws['address'] as String,
                      style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              CarfixziButton(
                text: 'Book Workshop Service',
                onPressed: () {
                  Get.back();
                  Get.toNamed(AppRoutes.serviceBooking, arguments: {'partnerId': ws['id']});
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkshopListTile extends StatelessWidget {
  final Map<String, dynamic> workshop;
  final VoidCallback onTap;

  const _WorkshopListTile({
    required this.workshop,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isOpen = workshop['isOpen'] as bool;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color.fromRGBO(45, 49, 66, 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.car_repair_rounded, color: AppColors.primaryContainer, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    workshop['name'] as String,
                    style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    workshop['category'] as String,
                    style: AppTypography.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      StatusBadge(
                        label: isOpen ? 'OPEN' : 'CLOSED',
                        variant: isOpen ? StatusBadgeVariant.success : StatusBadgeVariant.neutral,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        workshop['distance'] as String,
                        style: AppTypography.labelSmall.copyWith(color: AppColors.outline),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.outline),
          ],
        ),
      ),
    );
  }
}
