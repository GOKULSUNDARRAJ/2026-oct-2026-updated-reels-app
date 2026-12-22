import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/brand_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/brand_cards.dart';
import '../widgets/brand_logo_view.dart';
import '../widgets/common_widgets.dart';
import 'location_screen.dart';

/// Screen 06 — Nearby stores: interactive OpenStreetMap view with live cashback pins.
/// Plots ONLY verified branch coordinates returned by `/api/v1/locations/nearby-branches`
/// (Google Places proxy). Never drops synthetic or estimated offset pins on the map.
class HnfNearbyMapScreen extends StatefulWidget {
  const HnfNearbyMapScreen({
    super.key,
    required this.controller,
    required this.onOpenBrand,
  });

  final HnfRewardsController controller;
  final ValueChanged<HnfBrand> onOpenBrand;

  @override
  State<HnfNearbyMapScreen> createState() => _HnfNearbyMapScreenState();
}

class _HnfNearbyMapScreenState extends State<HnfNearbyMapScreen> {
  final MapController _mapController = MapController();
  String? _selectedId;
  double _zoom = 14.0;
  bool _mapReady = false;
  bool _loadingPins = false;
  bool _pinsRequested = false;

  @override
  void initState() {
    super.initState();
    _zoom = _zoomForRadiusKm(widget.controller.radiusKm);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadBranchPins());
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  double _zoomForRadiusKm(double km) {
    if (km <= 1) return 14.6;
    if (km <= 2) return 13.7;
    if (km <= 5) return 12.6;
    if (km <= 10) return 11.6;
    if (km <= 25) return 10.4;
    return 9.4;
  }

  LatLng _centerForLocation() {
    final lat = widget.controller.locationLat;
    final lng = widget.controller.locationLng;
    if (lat != null && lng != null) return LatLng(lat, lng);
    final preset = HnfRewardsController.coordsForLocality(
      widget.controller.locationName,
    );
    if (preset != null) return LatLng(preset.lat, preset.lng);
    return const LatLng(51.5465, -0.4785);
  }

  Future<void> _maybeLoadBranchPins({bool force = false}) async {
    if ((_pinsRequested && !force) ||
        !widget.controller.isLiveConnected ||
        !mounted) {
      return;
    }
    _pinsRequested = true;
    await widget.controller.refreshCatalogue();
    if (!mounted) return;
    if (!force && widget.controller.hasLiveBranchPins) {
      return;
    }
    final stores = widget.controller
        .queryBrands(featuredFirst: true, ignoreRadius: true)
        .where((b) => b.isFeatured && !b.isOnlineOnly && !b.hasCoordinates)
        .toList();
    if (stores.isEmpty) return;
    setState(() => _loadingPins = true);
    final center = _centerForLocation();
    await widget.controller.loadNearbyBranchPins(
      lat: center.latitude,
      lng: center.longitude,
      brands: stores,
    );
    if (mounted) setState(() => _loadingPins = false);
  }

  Future<void> _openLocationPicker() async {
    final prevLat = widget.controller.locationLat;
    final prevLng = widget.controller.locationLng;
    final prevRadius = widget.controller.radiusKm;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HnfLocationScreen(controller: widget.controller),
      ),
    );
    if (!mounted) return;
    final center = _centerForLocation();
    final targetZoom = _zoomForRadiusKm(widget.controller.radiusKm);
    setState(() {
      _zoom = targetZoom;
      _selectedId = null;
    });
    if (_mapReady) {
      _mapController.move(center, targetZoom);
    }
    if (prevLat != widget.controller.locationLat ||
        prevLng != widget.controller.locationLng ||
        widget.controller.radiusKm > prevRadius) {
      await _maybeLoadBranchPins(force: true);
    }
  }

  LatLng? _verifiedPoint(HnfBrand store) {
    final pin = widget.controller.branchPinFor(store.id);
    if (pin != null) return LatLng(pin.lat, pin.lng);
    if (store.latitude != null && store.longitude != null) {
      return LatLng(store.latitude!, store.longitude!);
    }
    return null;
  }

  double _kmBetween(LatLng a, LatLng b) {
    return const Distance().as(LengthUnit.Kilometer, a, b);
  }

  void _stepZoom(double delta) {
    if (!_mapReady) return;
    final next = (_zoom + delta).clamp(3.0, 18.0);
    _mapController.move(_mapController.camera.center, next);
  }

  void _recenter(LatLng center) {
    if (!_mapReady) return;
    final targetZoom = _zoomForRadiusKm(widget.controller.radiusKm);
    _zoom = targetZoom;
    _mapController.move(center, targetZoom);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildMap(context),
    );
  }

  Widget _buildMap(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final center = _centerForLocation();
    final radiusKm = widget.controller.radiusKm;
    final candidateStores = widget.controller
        .queryBrands(featuredFirst: true, ignoreRadius: true)
        .where((b) => (b.isLocal || b.isFeatured) && !b.isOnlineOnly)
        .toList();
    // Strictly plot ONLY verified store coordinates within the chosen km radius.
    final pinnedEntries = <({HnfBrand store, LatLng point, double km})>[];
    var outsideRadiusCount = 0;
    for (final s in candidateStores) {
      final pt = _verifiedPoint(s);
      if (pt != null) {
        final km = _kmBetween(center, pt);
        if (km <= radiusKm) {
          pinnedEntries.add((store: s, point: pt, km: km));
        } else {
          outsideRadiusCount++;
        }
      }
    }
    pinnedEntries.sort((a, b) => a.km.compareTo(b.km));
    final selectedEntry = pinnedEntries.isEmpty
        ? null
        : pinnedEntries.firstWhere(
            (e) => e.store.id == _selectedId,
            orElse: () => pinnedEntries.first,
          );
    final HnfBrand? selected = selectedEntry?.store;
    final selectedPin =
        selected == null ? null : widget.controller.branchPinFor(selected.id);
    final selectedAddress = (selectedPin != null && selectedPin.address.isNotEmpty)
        ? selectedPin.address
        : (selected?.address ?? '');
    final selectedDistanceText = selectedEntry == null
        ? ''
        : HnfRewardsController.formatDistanceKm(selectedEntry.km);
    final locLabel = widget.controller.locationName;
    final radiusInt = radiusKm.round();
    final bannerText = _loadingPins
        ? 'OpenStreetMap · Locating stores within $radiusInt km of $locLabel…'
        : pinnedEntries.isNotEmpty
            ? 'OpenStreetMap · $locLabel · Within $radiusInt km · ${pinnedEntries.length} store${pinnedEntries.length == 1 ? '' : 's'}'
            : outsideRadiusCount > 0
                ? 'OpenStreetMap · $locLabel · 0 stores within $radiusInt km ($outsideRadiusCount further away)'
                : 'OpenStreetMap · $locLabel · Within $radiusInt km · No verified store pins yet';

    return Scaffold(
      appBar: AppBar(
        title: Text('Nearby · ${widget.controller.locationName}'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.view_list_rounded, size: 18),
            label: const Text('List view'),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: _zoom,
                minZoom: 3,
                maxZoom: 18,
                backgroundColor: const Color(0xFFE8EDF2),
                onMapReady: () => _mapReady = true,
                onPositionChanged: (camera, _) {
                  _zoom = camera.zoom;
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.hnf.rewards.shop_and_save',
                  errorTileCallback: (_, _, _) {},
                ),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: center,
                      radius: radiusKm * 1000,
                      useRadiusInMeter: true,
                      color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                      borderColor:
                          const Color(0xFF2563EB).withValues(alpha: 0.45),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: center,
                      width: 28,
                      height: 28,
                      child: Center(
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF2563EB)
                                    .withValues(alpha: 0.35),
                                blurRadius: 10,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    ...pinnedEntries.map((entry) {
                      final store = entry.store;
                      final point = entry.point;
                      final isSelected = selected?.id == store.id;
                      return Marker(
                        point: point,
                        width: 148,
                        height: 36,
                        child: Center(
                          child: GestureDetector(
                            onTap: () {
                              setState(() => _selectedId = store.id);
                              if (_mapReady) {
                                _mapController.move(point, _zoom);
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected ? c.primary : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? c.primary
                                      : c.cashbackGreen,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.16),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Text(
                                '${store.shortCashbackPct} ${store.name.split(' ').first}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : c.ink,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            top: 12,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      bannerText,
                      style: TextStyle(color: c.inkMuted, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: c.primaryTint,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: _openLocationPicker,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 13,
                              color: c.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$radiusInt km',
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Zoom and recenter controls
          Positioned(
            right: 14,
            bottom: selected == null ? 148 : 212,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapControlButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Zoom in',
                  onTap: () => _stepZoom(1),
                ),
                const SizedBox(height: 8),
                _MapControlButton(
                  icon: Icons.remove_rounded,
                  tooltip: 'Zoom out',
                  onTap: () => _stepZoom(-1),
                ),
                const SizedBox(height: 8),
                _MapControlButton(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Recenter map',
                  onTap: () => _recenter(center),
                ),
              ],
            ),
          ),
          // Attribution chip
          Positioned(
            left: 14,
            bottom: selected == null ? 148 : 206,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border),
              ),
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(
                  color: c.inkMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          // Selected store bottom preview card
          Positioned(
            left: 14,
            right: 14,
            bottom: 24,
            child: selected == null
                ? HnfSurfaceCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _loadingPins
                              ? 'Checking live branch locations…'
                              : outsideRadiusCount > 0
                                  ? 'No stores within $radiusInt km'
                                  : 'No verified nearby store pins available.',
                          style: TextStyle(
                            color: c.ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          outsideRadiusCount > 0
                              ? '$outsideRadiusCount verified store${outsideRadiusCount == 1 ? '' : 's'} found further away. Increase your search radius to see them on the map.'
                              : 'Estimated pins are disabled. Pin a local business location in Admin or configure GOOGLE_MAPS_API_KEY for branch coordinates.',
                          style: TextStyle(color: c.inkMuted, fontSize: 12),
                        ),
                        if (outsideRadiusCount > 0) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _openLocationPicker,
                              icon: const Icon(Icons.tune_rounded, size: 17),
                              label: const Text('Change search radius'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : HnfSurfaceCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            if (selected.isLocal)
                              HnfMerchantCircleBadge(brand: selected, size: 48)
                            else
                              Container(
                                width: 64,
                                height: 44,
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: c.surfaceMuted,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: HnfBrandLogoView(
                                  name: selected.name,
                                  logoKey: selected.logoKey,
                                  imageUrl: selected.networkLogoUrl,
                                  scale: 0.72,
                                ),
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    selected.name,
                                    style: TextStyle(
                                      color: c.ink,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${selected.categorySubtitle} · ${selectedDistanceText.isNotEmpty ? selectedDistanceText : selected.distanceLabel}',
                                    style: TextStyle(
                                      color: c.inkMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  if (selectedAddress.isNotEmpty)
                                    Text(
                                      selectedAddress,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: c.inkMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            HnfMintPill(
                              label: selected.cashbackRateText,
                              fontSize: 11,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (selectedEntry != null && selectedEntry.km > 15) ...[
                              OutlinedButton.icon(
                                onPressed: () {
                                  if (_mapReady) {
                                    _mapController.move(selectedEntry.point, 14.5);
                                  }
                                },
                                icon: const Icon(Icons.place_rounded, size: 16),
                                label: const Text('Show pin'),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: FilledButton(
                                onPressed: () => widget.onOpenBrand(selected),
                                child: const Text('View offer'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.95),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 20, color: c.ink),
          ),
        ),
      ),
    );
  }
}
