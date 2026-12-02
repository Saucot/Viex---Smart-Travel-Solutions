typedef CommercialPoint = ({double latitude, double longitude});

enum CommercialLocationSource { registered, legacy, ambiguous, unavailable }

String commercialSearchKey(String text) {
  var value = text.toLowerCase().trim();
  const accented = 'áéíóúüñ';
  const plain = 'aeiouun';
  for (var i = 0; i < accented.length; i++) {
    value = value.replaceAll(accented[i], plain[i]);
  }
  return value.replaceAll(RegExp(r'\s+'), ' ');
}

class CommercialPlace {
  const CommercialPlace._({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.address,
    required this.municipality,
    required this.point,
    required this.source,
    required this.addressId,
  });

  final String id;
  final String name;
  final String? category;
  final String? description;
  final String? address;
  final String? municipality;
  final CommercialPoint? point;
  final CommercialLocationSource source;
  final String? addressId;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static bool isValidUuid(Object? value) =>
      value is String && _uuid.hasMatch(value);

  static CommercialPlace? fromRows(Map row, Iterable<Map> addresses) {
    final id = row['id'];
    final name = _text(row['nombre']);
    if (!isValidUuid(id) || name == null || row['activo'] != true) {
      return null;
    }
    final validId = id as String;
    final registered = <CommercialPoint, List<Map>>{};
    for (final address in addresses) {
      final addressId = address['id'];
      final point = _point(address);
      if (address['comercio_id'] == validId &&
          isValidUuid(addressId) &&
          address['ubicacion_confirmada'] == true &&
          point != null) {
        registered.putIfAbsent(point, () => []).add(address);
      }
    }
    final point = registered.length > 1
        ? null
        : registered.keys.singleOrNull ?? _point(row);
    final matches = registered.length == 1
        ? registered.values.single
        : const <Map>[];
    final labels = matches.map(_address).toSet();
    final municipalities = matches
        .map((entry) => _text(entry['municipio']))
        .whereType<String>()
        .toSet();
    return CommercialPlace._(
      id: validId,
      name: name,
      category: _text(row['categoria']),
      description: _text(row['descripcion']),
      address: labels.length == 1 ? labels.single : null,
      municipality: municipalities.length == 1 ? municipalities.single : null,
      addressId: matches.length == 1 ? matches.single['id'] as String : null,
      point: point,
      source: registered.length > 1
          ? CommercialLocationSource.ambiguous
          : registered.isNotEmpty
          ? CommercialLocationSource.registered
          : point != null
          ? CommercialLocationSource.legacy
          : CommercialLocationSource.unavailable,
    );
  }

  /// Texto público para distinguir registros distintos que comparten nombre.
  String? get publicLocationHint => address ?? municipality;

  /// Punto confirmado y no ambiguo registrado en `public.domicilios`.
  /// Nunca usa coordenadas heredadas (`legacy`).
  CommercialPoint? get confirmedPoint =>
      source == CommercialLocationSource.registered ? point : null;

  bool get hasConfirmedLocation => confirmedPoint != null;

  String get locationLabel => switch (source) {
    CommercialLocationSource.registered => 'Punto registrado por el comercio',
    CommercialLocationSource.legacy => 'Coordenadas del registro comercial',
    CommercialLocationSource.ambiguous =>
      'Ubicación pendiente: hay domicilios confirmados distintos.',
    CommercialLocationSource.unavailable => 'Ubicación no disponible',
  };

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static String? _address(Map row) {
    final line = [
      ?_text(row['calle']),
      if (_text(row['numero_exterior']) case final number?) '#$number',
    ].join(' ');
    final result = [
      if (line.isNotEmpty) line,
      ?_text(row['colonia']),
      ?_text(row['municipio']),
      ?_text(row['estado']),
      if (_text(row['codigo_postal']) case final postal?) 'C.P. $postal',
    ].join(', ');
    return result.isEmpty ? null : result;
  }

  static CommercialPoint? _point(Map row) {
    final lat = row['latitud'];
    final lon = row['longitud'];
    if (lat is! num ||
        lon is! num ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return null;
    }
    return (latitude: lat.toDouble(), longitude: lon.toDouble());
  }
}
