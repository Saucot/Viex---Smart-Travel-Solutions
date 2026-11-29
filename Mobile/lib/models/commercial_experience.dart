import 'commercial_place.dart';

class CommercialExperience {
  const CommercialExperience._({
    required this.id,
    required this.comercioId,
    required this.title,
    required this.description,
    required this.estimatedCost,
  });

  final String id;
  final String comercioId;
  final String title;
  final String description;
  final double estimatedCost;

  static const double maxEstimatedCost = 99999999.99;
  static final _decimalPattern = RegExp(r'^\d+(?:\.\d+)?$');

  bool get isFree => estimatedCost == 0;

  String get costLabel =>
      isFree ? 'Gratuito' : '\$${estimatedCost.toStringAsFixed(2)} MXN';

  static CommercialExperience? fromRow(Map row) {
    final id = row['id'];
    final comercioId = row['comercio_id'];
    final title = _text(row['titulo']);
    final rawDescription = row['descripcion'];
    if (!CommercialPlace.isValidUuid(id) ||
        !CommercialPlace.isValidUuid(comercioId) ||
        title == null) {
      return null;
    }
    if (rawDescription != null && rawDescription is! String) {
      return null;
    }
    final cost = _parseCost(row['costo_estimado']);
    if (cost == null) return null;

    return CommercialExperience._(
      id: id as String,
      comercioId: comercioId as String,
      title: title,
      description: rawDescription is String ? rawDescription.trim() : '',
      estimatedCost: cost,
    );
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static double? _parseCost(Object? value) {
    double? parsed;
    if (value is num) {
      parsed = value.toDouble();
    } else if (value is String) {
      final trimmed = value.trim();
      if (!_decimalPattern.hasMatch(trimmed)) return null;
      parsed = double.tryParse(trimmed);
    } else {
      return null;
    }
    if (parsed == null ||
        !parsed.isFinite ||
        parsed < 0 ||
        parsed > maxEstimatedCost) {
      return null;
    }
    final cents = (parsed * 100).round();
    return cents == 0 ? 0.0 : cents / 100.0;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommercialExperience &&
          id == other.id &&
          comercioId == other.comercioId &&
          title == other.title &&
          description == other.description &&
          estimatedCost == other.estimatedCost;

  @override
  int get hashCode =>
      Object.hash(id, comercioId, title, description, estimatedCost);
}
