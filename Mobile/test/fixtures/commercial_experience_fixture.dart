import 'package:viex/models/commercial_experience.dart';
import 'package:viex/services/commercial_experience_service.dart';

import 'commercial_catalog_fixture.dart';

String experienceId(int n) =>
    '11111111-1111-4111-8111-${n.toString().padLeft(12, '0')}';

Map<String, Object?> experienceRow(
  int n, {
  required int comercio,
  String title = 'Experiencia de prueba',
  String description = 'Recorrido guiado por el establecimiento.',
  Object? cost = 150.0,
}) => {
  'id': experienceId(n),
  'comercio_id': commercialId(comercio),
  'titulo': title,
  'descripcion': description,
  'costo_estimado': cost,
};

CommercialExperience experienceFixture(
  int n, {
  required int comercio,
  String title = 'Experiencia de prueba',
  String description = 'Recorrido guiado por el establecimiento.',
  Object? cost = 150.0,
}) => CommercialExperience.fromRow(
  experienceRow(
    n,
    comercio: comercio,
    title: title,
    description: description,
    cost: cost,
  ),
)!;

class FakeCommercialExperienceService implements CommercialExperienceService {
  FakeCommercialExperienceService([this.experiences = const []]);

  List<CommercialExperience> experiences;
  int requests = 0;
  final tokens = <String>[];
  final requestedComercioIds = <String?>[];
  Future<List<CommercialExperience>> Function(String? comercioId)? handler;
  Future<List<CommercialExperience>> Function(String token, String? comercioId)?
  tokenHandler;

  @override
  Future<List<CommercialExperience>> load(
    String token, {
    String? comercioId,
    required bool Function() isCurrent,
  }) async {
    requests++;
    tokens.add(token);
    requestedComercioIds.add(comercioId);
    if (tokenHandler != null) return tokenHandler!(token, comercioId);
    if (handler != null) return handler!(comercioId);
    if (comercioId == null) return List.unmodifiable(experiences);
    return List.unmodifiable(
      experiences.where((item) => item.comercioId == comercioId),
    );
  }
}
