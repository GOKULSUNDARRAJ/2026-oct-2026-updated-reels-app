l,
      this._profileUrl, this._custom, this._updated, this._eTag);

  factory UuidMetadataDetails.fromJson(dynamic json) => UuidMetadataDetails._(
      json['id'] as String,
      json['name'] as String?,
      json['externalId'] as String?,
      json['email'] as String?,
      json['profileUrl'] as String?,
      json['custom'] as Map<String, dynamic>?,
      json['updated'] as String?,
      json['eTag'] as String?);
}

/// Result of get all UUID metadata endpoint call.
///
/// {@category Results}
/// {@category Objects}
class GetAllUuidMetadataResult extends Result {
  final List<UuidMetadataDetails>? _metadataList;
  final int? _totalCount;
  final String? _next;
  final String? _prev;

  /// List of UUIDs.
  List<UuidMetadataDetails>? get metadataList => _metadataList;

  /// Total count of UUIDs.
  int? get totalCount => _totalCount;

  String? get next => _next;
  String? get prev => _prev;

  GetAllUuidMetadataResult._(
      this._metadataList, this._totalCount, this._next, this._prev);

  factory GetAllUuidMetadataResult.fromJson(dynamic object) =>
      GetAllUuidMetadataResult._(
          (object['data'] as List)
              .map((e) => UuidMetadataDetails.fromJson(e))
              .toList(),
          object['totalCount'] as int?,
          object['next'] as String?,
          object['prev'] as String?);
}

class GetUuidMetadataParams extends Parameters {
  Keyset keyset;

  String? uuid;
  Set<String>? include;

  GetUuidMetadataParams(this.keyset, {this.include, this.uuid});

  Map<String, dynamic> toJson() {
    return {
      'uuid': uuid,
      'include': include?.toList(),
    };
  }

  @override
  Request toRequest() {
    var pathSegments = [
      'v2',
      'objects',
      keyset.subscribeKey,
      'uuids',
      uuid ?? '${keyset.uuid}'
    ];
    var queryParameters = {
      if (include != null && include!.isNotEmpty) 'include': include!.join(','),
      if (keyset.authKey != null) 'auth': '${keyset.authKey}'
    };
    return Request.get(
        uri: Uri(pathSegments: pathSegments, queryParameters: queryParameters));
  }
}

/// Result of get UUID metadata endpoint call.
///
/// {@category Results}
/// {@category Objects}
class GetUuidMetadataResult extends Result {
  final UuidMetadataDetails? _metadata;

  /// UUID metadata.
  UuidMetadataDetails? get metadata => _metadata;

  GetUuidMetadataResult._(this._metadata);

  factory GetUuidMetadataResult.fromJson(dynamic object) =>
      GetUuidMetadataRes