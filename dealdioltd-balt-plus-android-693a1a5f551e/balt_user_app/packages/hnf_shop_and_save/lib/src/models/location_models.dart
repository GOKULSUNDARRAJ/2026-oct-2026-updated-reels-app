/// A location autocomplete suggestion returned by `/api/v1/locations/autocomplete`
/// (Google Places API (New) when configured on the backend, or curated UK presets).
class HnfPlaceSuggestion {
  const HnfPlaceSuggestion({
    required this.placeId,
    required this.label,
    required this.mainText,
    required this.secondaryText,
    this.lat,
    this.lng,
  });

  final String placeId;
  final String label;
  final String mainText;
  final String secondaryText;
  final double? lat;
  final double? lng;
}

/// A resolved locality/postcode with exact latitude & longitude.
class HnfResolvedLocation {
  const HnfResolvedLocation({
    required this.label,
    required this.lat,
    required this.lng,
    this.address = '',
    this.source = 'fallback',
  });

  final String label;
  final double lat;
  final double lng;
  final String address;
  final String source;
}

/// A resolved real-world branch pin for a brand returned by `/api/v1/locations/nearby-branches`.
class HnfBranchPin {
  const HnfBranchPin({
    required this.brandId,
    required this.placeId,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.distanceMiles,
    required this.distanceLabel,
  });

  final String brandId;
  final String placeId;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final double distanceMiles;
  final String distanceLabel;
}
