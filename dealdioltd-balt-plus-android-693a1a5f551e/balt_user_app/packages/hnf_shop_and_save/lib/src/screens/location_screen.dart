import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../models/location_models.dart';
import '../state/hnf_rewards_controller.dart';
import '../theme/hnf_rewards_theme.dart';
import '../widgets/common_widgets.dart';

/// Screens 27 (Location permission / GPS) & 28 (Postcode / town autocomplete & manual selection).
class HnfLocationScreen extends StatefulWidget {
  const HnfLocationScreen({super.key, required this.controller});

  final HnfRewardsController controller;

  @override
  State<HnfLocationScreen> createState() => _HnfLocationScreenState();
}

class _HnfLocationScreenState extends State<HnfLocationScreen> {
  late final TextEditingController _locCtrl;
  late double _radiusKm;
  late final String _sessionToken;

  Timer? _debounce;
  int _searchSeq = 0;
  bool _hasTyped = false;
  bool _searching = false;
  bool _locating = false;
  String? _resolvingPlaceId;
  bool _resultsFromGoogle = false;
  List<HnfPlaceSuggestion> _suggestions = const [];
  String? _statusMessage;
  bool _deniedForever = false;

  @override
  void initState() {
    super.initState();
    _locCtrl = TextEditingController(text: widget.controller.locationName);
    _radiusKm = widget.controller.radiusKm.clamp(1.0, 50.0);
    _sessionToken = 'hnf_${DateTime.now().microsecondsSinceEpoch}';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _locCtrl.dispose();
    super.dispose();
  }

  void _save(
    String location, {
    double? lat,
    double? lng,
    String? source,
  }) {
    widget.controller.setLocation(
      location,
      radiusKm: _radiusKm.roundToDouble(),
      lat: lat,
      lng: lng,
      source: source,
    );
    if (mounted) Navigator.of(context).pop();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    setState(() {
      _hasTyped = trimmed.isNotEmpty;
      _statusMessage = null;
      if (trimmed.isEmpty) {
        _searching = false;
        _suggestions = const [];
      }
    });
    if (trimmed.isEmpty) return;

    _debounce = Timer(const Duration(milliseconds: 280), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    final seq = ++_searchSeq;
    if (mounted) setState(() => _searching = true);
    final res = await widget.controller.searchLocations(
      query,
      sessionToken: _sessionToken,
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searching = false;
      _resultsFromGoogle = res.source == 'google';
      _suggestions = res.suggestions;
    });
  }

  Future<void> _pickSuggestion(HnfPlaceSuggestion suggestion) async {
    if (_resolvingPlaceId != null) return;
    setState(() {
      _resolvingPlaceId = suggestion.placeId;
      _statusMessage = null;
    });
    final resolved = await widget.controller.selectPlaceSuggestion(
      suggestion,
      sessionToken: _sessionToken,
    );
    if (!mounted) return;
    setState(() => _resolvingPlaceId = null);
    if (resolved != null) {
      _save(
        resolved.label,
        lat: resolved.lat,
        lng: resolved.lng,
        source: resolved.source,
      );
    } else {
      _save(
        suggestion.label,
        lat: suggestion.lat,
        lng: suggestion.lng,
        source: 'manual',
      );
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _statusMessage = null;
      _deniedForever = false;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _statusMessage =
              'Location services are turned off. Enable GPS or enter a UK postcode/town below.';
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _statusMessage =
              'Location permission was denied. You can allow it anytime or type your postcode below.';
        });
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _deniedForever = true;
          _statusMessage =
              'Location permission is permanently denied in device settings.';
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final resolved = await widget.controller.reverseGeocode(
        pos.latitude,
        pos.longitude,
      );
      if (!mounted) return;
      setState(() => _locating = false);
      _save(
        resolved.label,
        lat: resolved.lat,
        lng: resolved.lng,
        source: resolved.source,
      );
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _statusMessage =
            'Device GPS is unavailable in this environment. Choose a town or postcode below.';
      });
    } on UnsupportedError {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _statusMessage =
            'Device GPS is not supported on this platform. Choose a town or postcode below.';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _statusMessage =
            'GPS fix timed out. Please try again or enter your postcode/town manually.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _statusMessage =
            'Could not read current location. Please allow browser/device GPS or pick a town below.';
      });
    }
  }

  Future<void> _submitManual() async {
    final text = _locCtrl.text.trim();
    if (text.isEmpty) return;
    if (_suggestions.isNotEmpty) {
      final exact = _suggestions.firstWhere(
        (s) => s.label.toLowerCase() == text.toLowerCase(),
        orElse: () => _suggestions.first,
      );
      if (exact.label.toLowerCase() == text.toLowerCase() ||
          _resultsFromGoogle) {
        await _pickSuggestion(exact);
        return;
      }
    }
    if (text == widget.controller.locationName) {
      _save(text);
      return;
    }
    _save(text, source: 'manual');
  }

  @override
  Widget build(BuildContext context) {
    final c = HnfRewardsColors.of(context);
    final isLive = widget.controller.isLiveConnected;

    return Scaffold(
      appBar: AppBar(title: const Text('Your location')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HnfSurfaceCard(
            backgroundColor: c.primaryTint,
            borderColor: c.primaryBorderTint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                      ),
                      child: _locating
                          ? const Padding(
                              padding: EdgeInsets.all(11),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.my_location_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Use current location',
                            style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            isLive
                                ? 'Detects your GPS position and resolves the nearest UK town or postcode via the backend.'
                                : 'Uses device GPS. Enable live backend API for Google Places reverse geocoding.',
                            style: TextStyle(color: c.inkMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _locating ? null : _useCurrentLocation,
                      child: Text(_locating ? 'Locating…' : 'Allow'),
                    ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusMessage!,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (_deniedForever)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => Geolocator.openAppSettings(),
                        child: const Text('Open app settings'),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Or enter postcode / town',
            style: TextStyle(
              color: c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _locCtrl,
            onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'e.g. UB8 1JY or Uxbridge, London',
              prefixIcon: const Icon(Icons.location_on_outlined),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_locCtrl.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _locCtrl.clear();
                            _onQueryChanged('');
                          },
                        )
                      : null),
            ),
            onSubmitted: (_) => _submitManual(),
          ),
          if (_hasTyped && (_suggestions.isNotEmpty || _searching)) ...[
            const SizedBox(height: 8),
            HnfSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final s in _suggestions)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.place_outlined,
                        color: c.primary,
                        size: 20,
                      ),
                      title: Text(
                        s.mainText,
                        style: TextStyle(
                          color: c.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: s.secondaryText.isNotEmpty
                          ? Text(
                              s.secondaryText,
                              style: TextStyle(
                                color: c.inkMuted,
                                fontSize: 11.5,
                              ),
                            )
                          : null,
                      trailing: _resolvingPlaceId == s.placeId
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.north_west_rounded, size: 16),
                      onTap: () => _pickSuggestion(s),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                    child: Text(
                      _resultsFromGoogle
                          ? 'Powered by Google Places (via backend proxy)'
                          : (isLive
                              ? 'Preset UK areas · set GOOGLE_MAPS_API_KEY in backend/.env for full UK search'
                              : 'Preset UK areas · connect live backend for Google Places autocomplete'),
                      style: TextStyle(color: c.inkMuted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Search radius',
                style: TextStyle(
                  color: c.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              Text(
                'Within ${_radiusKm.round()} km',
                style: TextStyle(
                  color: c.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          Slider(
            value: _radiusKm,
            min: 1,
            max: 50,
            divisions: 49,
            label: '${_radiusKm.round()} km',
            activeColor: c.primary,
            onChanged: (v) => setState(() => _radiusKm = v.roundToDouble()),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _submitManual,
            child: const Text('Save location'),
          ),
          const SizedBox(height: 22),
          Text(
            'Popular areas',
            style: TextStyle(
              color: c.inkMuted,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final area in HnfRewardsController.presetLocations)
                ActionChip(
                  label: Text(area.label),
                  onPressed: () => _save(
                    area.label,
                    lat: area.lat,
                    lng: area.lng,
                    source: 'preset',
                  ),
                  backgroundColor: c.surfaceMuted,
                  side: BorderSide(color: c.border),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
