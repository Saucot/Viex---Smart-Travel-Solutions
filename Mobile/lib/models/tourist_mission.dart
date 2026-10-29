import 'mission_location_requirement.dart';

/// Etapas locales: solo el controlador puede avanzar el progreso que administra.
enum MissionStage { awaitingLocation, riddleUnlocked, completed }

/// Acertijo local. Estas respuestas no constituyen un mecanismo antifraude.
class MissionRiddle {
  MissionRiddle({required String question, required String expectedAnswer})
    : question = _requiredText(question, 'question'),
      _answer = _requiredText(expectedAnswer, 'expectedAnswer').toLowerCase();

  final String question;
  final String _answer;

  /// Igualdad ignorando mayúsculas y espacios exteriores; sin respuestas difusas.
  bool accepts(String answer) => answer.trim().toLowerCase() == _answer;
}

/// Definición local, independiente de contratos Backend y de objetivos GPS.
/// Solo acepta configuración geográfica explícita; no asume datos de Supabase.
class TouristMission {
  TouristMission({
    required String id,
    required String title,
    required String description,
    required this.isDemo,
    required this.riddle,
    this.locationRequirement,
  }) : id = _requiredText(id, 'id'),
       title = _requiredText(title, 'title'),
       description = _requiredText(description, 'description') {
    if (!isDemo && locationRequirement?.isSynthetic == true) {
      throw ArgumentError(
        'Un objetivo sintético no representa una misión real.',
      );
    }
  }

  final String id;
  final String title;
  final String description;
  final bool isDemo;
  final MissionRiddle riddle;
  final MissionLocationRequirement? locationRequirement;
}

String _requiredText(String value, String name) {
  final text = value.trim();
  if (text.isEmpty) {
    throw ArgumentError.value(value, name, 'No puede estar vacío.');
  }
  return text;
}

/// Contenido ficticio para desarrollar el flujo; no representa visitas verificadas.
final demoTouristMissions = List<TouristMission>.unmodifiable([
  TouristMission(
    id: 'demo-mission-01',
    title: 'Misión de demostración: orientación',
    description: 'Ejemplo local sin un objetivo geográfico configurado.',
    isDemo: true,
    riddle: MissionRiddle(
      question: '¿Qué usamos para representar lugares y orientarnos?',
      expectedAnswer: 'mapa',
    ),
  ),
  TouristMission(
    id: 'demo-mission-02',
    title: 'Misión de demostración: planificación',
    description: 'Ejemplo local sin validación de una visita real.',
    isDemo: true,
    riddle: MissionRiddle(
      question: '¿Cómo se llama el recorrido planificado de un viaje?',
      expectedAnswer: 'itinerario',
    ),
  ),
]);
