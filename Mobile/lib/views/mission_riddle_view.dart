import 'package:flutter/material.dart';

import '../controllers/mission_controller.dart';
import '../models/tourist_mission.dart';
import 'widgets/mission_ui.dart';
import 'widgets/viex_ui.dart';

/// Figma 127:9428. La ruta y el controlador autorizan el acceso al acertijo.
class MissionRiddleView extends StatefulWidget {
  const MissionRiddleView({super.key, required this.controller});
  final MissionController controller;
  @override
  State<MissionRiddleView> createState() => _MissionRiddleViewState();
}

class _MissionRiddleViewState extends State<MissionRiddleView> {
  final _answer = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _submit() {
    if (!missionViewIsActive(context)) return;
    final controller = widget.controller;
    final mission = controller.selectedMission;
    if (mission == null) return;
    final result = controller.submitAnswer(_answer.text);
    // submitAnswer puede reiniciar, cambiar de misión o abandonar la vista.
    if (!missionViewIsActive(context) ||
        controller.selectedMission?.id != mission.id) {
      return;
    }
    if (result == MissionAnswerResult.completed ||
        result == MissionAnswerResult.alreadyCompleted) {
      if (controller.stage != MissionStage.completed) return;
      replaceMissionStage(context, missionCompletedPath(mission.id));
    } else {
      if (controller.stage != MissionStage.riddleUnlocked) return;
      setState(
        () => _error = result == MissionAnswerResult.incorrect
            ? 'Respuesta incorrecta. Inténtalo de nuevo.'
            : 'Primero debes validar la ubicación de esta misión.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: MissionGradient(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final mission = widget.controller.selectedMission;
            final riddle = widget.controller.unlockedRiddle;
            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 30),
              child: Column(
                children: [
                  MissionBack(
                    onPressed: () => returnFromMission(context),
                    white: true,
                  ),
                  const SizedBox(height: 102),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 25),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: missionBlue.withValues(alpha: 0.13),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: 0,
                            right: 0,
                            child: missionAsset('accent', 100, 110),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(30),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    missionAsset('riddle_help', 18),
                                    const SizedBox(width: 7),
                                    const Expanded(
                                      child: Text(
                                        'ACERTIJO DESBLOQUEADO',
                                        style: TextStyle(
                                          color: missionBlue,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 17,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 15),
                                Text(
                                  mission?.title ?? 'Misión',
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    color: missionInk,
                                  ),
                                ),
                                const SizedBox(height: 32),
                                Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 218,
                                  ),
                                  padding: const EdgeInsets.all(26),
                                  decoration: BoxDecoration(
                                    color: ViexPalette.ivory,
                                    border: Border.all(
                                      color: ViexPalette.lightGrey,
                                    ),
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    riddle?.question ?? 'Acertijo bloqueado.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontStyle: FontStyle.italic,
                                      height: 1.52,
                                      fontWeight: FontWeight.w500,
                                      color: missionMuted,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 32),
                                const Text(
                                  'Tu Respuesta:',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: missionMuted,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                TextField(
                                  key: const Key('mission-answer'),
                                  controller: _answer,
                                  enabled: widget.controller.canAnswer,
                                  onSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    hintText: 'Escribe tu respuesta aquí...',
                                    contentPadding: const EdgeInsets.all(20),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(15),
                                      borderSide: const BorderSide(
                                        color: missionBlue,
                                        width: 2.5,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(15),
                                      borderSide: const BorderSide(
                                        color: missionBlue,
                                        width: 2.5,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _error!,
                                    key: const Key('mission-answer-error'),
                                    style: const TextStyle(
                                      color: ViexPalette.error,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 24),
                                MissionAction(
                                  label: 'Resolver Acertijo',
                                  rounded: false,
                                  onPressed: widget.controller.canAnswer
                                      ? _submit
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
