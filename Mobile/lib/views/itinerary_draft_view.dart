import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/budget_controller.dart';
import '../controllers/itinerary_controller.dart';
import '../models/itinerary_draft.dart';

import 'widgets/demo_experience.dart';
import 'widgets/natural_travel.dart';
import 'widgets/natural_ui.dart';

class ItineraryDraftView extends StatefulWidget {
  const ItineraryDraftView({
    super.key,
    required this.isDemo,
    required this.controller,
  });
  final bool isDemo;
  final ItineraryController controller;

  @override
  State<ItineraryDraftView> createState() => _ItineraryDraftViewState();
}

class _ItineraryDraftViewState extends State<ItineraryDraftView> {
  final _form = GlobalKey<FormState>();
  final _destination = TextEditingController();
  final _name = TextEditingController();
  final _budget = TextEditingController();
  final _interests = <String>{};
  DateTime? _start;
  DateTime? _end;
  bool _review = false;

  @override
  void dispose() {
    _destination.dispose();
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool start, FormFieldState<DateTime> field) async {
    final now = DateTime.now();
    final result = await showDatePicker(
      context: context,
      initialDate: (start ? _start : _end) ?? _start ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 6),
      helpText: start ? 'Fecha de inicio' : 'Fecha de finalización',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (!mounted || !field.mounted || result == null) return;
    setState(() {
      if (start) {
        _start = result;
      } else {
        _end = result;
      }
      field.didChange(result);
    });
  }

  Widget _dateField(bool start) => FormField<DateTime>(
    initialValue: start ? _start : _end,
    validator: (_) => start
        ? _start == null
              ? 'Elige la fecha de inicio'
              : null
        : _end == null
        ? 'Elige la fecha de finalización'
        : _start != null && _end!.isBefore(_start!)
        ? 'La fecha final debe ser igual o posterior al inicio'
        : null,
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () => _pickDate(start, field),
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(
            [
              start ? 'Inicio' : 'Finalización',
              if (field.value != null) travelDate(field.value!),
            ].join(' · '),
          ),
        ),
        if (field.hasError)
          Text(
            field.errorText!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );

  Widget _textField(
    String title,
    TextEditingController controller,
    IconData icon,
  ) => TextFormField(
    controller: controller,
    maxLength: 150,
    decoration: InputDecoration(labelText: title, prefixIcon: Icon(icon)),
    textCapitalization: TextCapitalization.sentences,
    validator: (value) => ItineraryDraft.validTitle(value)
        ? null
        : 'Escribe entre 1 y 150 caracteres.',
  );

  void _reviewPreferences() {
    if (_review || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _review = true);
  }

  void _submit() {
    final draft = ItineraryDraft(
      name: _name.text,
      destination: _destination.text,
      start: _start!,
      end: _end!,
      budgetCents: BudgetController.parseBudgetCents(_budget.text)!,
      interests: _interests,
    );
    widget.controller.submitDraft(draft);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _buildForm(context),
  );

  Widget _buildForm(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Crear itinerario')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: !widget.isDemo && widget.controller.hasFlow
              ? _creationPanel(context)
              : _review
              ? _summary(context)
              : Form(
                  key: _form,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Planifica tu viaje',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.isDemo
                              ? 'Demostración · las preferencias se usan solo en esta vista.'
                              : 'Las preferencias se guardan al solicitar la generación.',
                        ),
                        const SizedBox(height: 20),
                        _textField(
                          'Destino',
                          _destination,
                          Icons.place_outlined,
                        ),
                        _textField(
                          'Nombre del viaje',
                          _name,
                          Icons.edit_outlined,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Fechas del viaje',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [_dateField(true), _dateField(false)],
                        ),
                        const SizedBox(height: 16),
                        FormField<Set<String>>(
                          initialValue: _interests,
                          validator: (_) => _interests.isEmpty
                              ? 'Elige al menos un interés'
                              : null,
                          builder: (field) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Intereses',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final category in {
                                    'Cultura',
                                    'Naturaleza',
                                    'Gastronomía',
                                    'Aventura',
                                  })
                                    FilterChip(
                                      label: Text(category),
                                      selected: _interests.contains(category),
                                      onSelected: (selected) {
                                        setState(() {
                                          if (selected) {
                                            _interests.add(category);
                                          } else {
                                            _interests.remove(category);
                                          }
                                          field.didChange(_interests);
                                        });
                                      },
                                    ),
                                ],
                              ),
                              if (field.hasError)
                                Text(
                                  field.errorText!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _budget,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          maxLength: 16,
                          decoration: const InputDecoration(
                            labelText: 'Presupuesto (MXN)',
                            prefixIcon: Icon(
                              Icons.account_balance_wallet_outlined,
                            ),
                          ),
                          validator: (text) {
                            final error = BudgetController.validateBudget(text);
                            if (error != null) return error;
                            return ItineraryDraft.validBudget(
                                  BudgetController.parseBudgetCents(text),
                                )
                                ? null
                                : 'El máximo es 99,999,999.99 MXN.';
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _reviewPreferences,
                          child: const Text('Revisar preferencias'),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    ),
  );

  Widget _summary(BuildContext context) {
    final samples = demoExperiences
        .where((item) => _interests.contains(item.category))
        .toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Resumen del viaje',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        NaturalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _name.text.trim(),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(_destination.text.trim()),
              Text('${travelDate(_start!)} – ${travelDate(_end!)}'),
              Text(_interests.join(' · ')),
              Text('Presupuesto: ${_budget.text.trim()} MXN'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (widget.isDemo) ...[
          Text(
            'Vista previa de demostración',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Muestras del catálogo local. Aún no se generó ni guardó un itinerario.',
          ),
          for (final item in samples)
            ListTile(
              leading: const Icon(Icons.explore_outlined),
              title: Text(item.title),
            ),
          if (samples.isEmpty)
            const Text(
              'El catálogo de demostración no tiene muestras para estos intereses.',
            ),
        ] else ...[
          if (!widget.controller.canCreate)
            const Text(
              'La generación requiere una sesión y un perfil propio disponibles.',
            ),
          FilledButton(
            onPressed: widget.controller.canSubmit ? _submit : null,
            child: const Text('Generar itinerario'),
          ),
        ],
        OutlinedButton(
          onPressed: () => setState(() => _review = false),
          child: const Text('Editar preferencias'),
        ),
      ],
    );
  }

  Widget _creationPanel(BuildContext context) {
    final controller = widget.controller;
    final trip = controller.generated;
    final stage = controller.creation;
    final title = switch (stage) {
      ItineraryCreationStatus.saving =>
        'Guardando las preferencias de tu viaje…',
      ItineraryCreationStatus.draftSaved => 'Borrador guardado',
      ItineraryCreationStatus.requesting => 'Preparando tu próxima aventura',
      ItineraryCreationStatus.checking =>
        controller.draftId == null
            ? 'Consultando tus viajes…'
            : 'Comprobando el borrador guardado…',
      ItineraryCreationStatus.ready => '¡Tu aventura está lista!',
      ItineraryCreationStatus.pending => 'Confirmación pendiente',
      ItineraryCreationStatus.unknown => 'Resultado pendiente de confirmar',
      ItineraryCreationStatus.sessionInvalid => 'Comprueba tu sesión',
      ItineraryCreationStatus.retryable => 'Borrador guardado',
      _ => 'No pudimos completar la solicitud',
    };
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        NaturalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (controller.flowBusy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (stage == ItineraryCreationStatus.requesting)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Tu borrador está guardado. Estamos preparando propuestas '
                    'según tus intereses, fechas y presupuesto. Puedes volver a Mis viajes y consultar el estado después.',
                  ),
                ),
              if (controller.creationMessage case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(message),
                ),
              if (trip != null) ...[
                const SizedBox(height: 8),
                Text(trip.name),
                Text(trip.destination),
                if (trip.startDate != null && trip.endDate != null)
                  Text(
                    '${travelDate(trip.startDate!)} – ${travelDate(trip.endDate!)}',
                  ),
                Text(
                  'Días con actividades: ${trip.originalActivities.map((a) => a.day).toSet().length}',
                ),
                if (trip.budget case final budget?)
                  Text('Presupuesto: ${budget.toStringAsFixed(2)} MXN'),
                if (trip.estimatedCost case final estimate?)
                  Text('Costo estimado: ${estimate.toStringAsFixed(2)} MXN')
                else
                  const Text('Estimación pendiente'),
              ],
            ],
          ),
        ),
        if (controller.recoveryCandidates case final candidates?) ...[
          const SizedBox(height: 12),
          Text(
            candidates.isEmpty
                ? 'No se encontraron coincidencias en la consulta actual.'
                : 'Encontramos posibles coincidencias. Comprueba el UUID antes de elegir.',
          ),
          for (final candidate in candidates)
            Card(
              child: ListTile(
                title: Text(candidate.name),
                subtitle: Text(
                  '${candidate.destination}\nEstado: ${candidate.state ?? 'Sin indicar'}\n${candidate.id}',
                ),
                onTap: () => controller.useCandidate(candidate.id),
              ),
            ),
        ],
        const SizedBox(height: 12),
        if (trip != null)
          FilledButton(
            onPressed: () {
              if (controller.selectItinerary(trip.id)) {
                context.go(
                  Uri(
                    path: '/itinerarios',
                    queryParameters: {'ver': trip.id},
                  ).toString(),
                );
              }
            },
            child: const Text('Ver mi itinerario'),
          )
        else ...[
          if (stage == ItineraryCreationStatus.retryable)
            FilledButton(
              onPressed: controller.retryGeneration,
              child: const Text('Generar desde este borrador'),
            )
          else if (controller.canConsult)
            FilledButton.tonal(
              onPressed: controller.consultCreation,
              child: const Text('Consultar estado'),
            ),
          OutlinedButton(
            onPressed: () => context.go('/itinerarios'),
            child: const Text('Volver a mis itinerarios'),
          ),
          if (stage == ItineraryCreationStatus.failed &&
              controller.canEditRequest)
            TextButton(
              onPressed: () {
                controller.startAnotherDraft();
                setState(() => _review = false);
              },
              child: const Text('Editar preferencias'),
            )
          else if (controller.canStartAnother)
            TextButton(
              onPressed: _startAnother,
              child: const Text('Iniciar otro viaje'),
            ),
        ],
      ],
    );
  }

  Future<void> _startAnother() async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Iniciar otro viaje?'),
        content: const Text(
          'Se abrirá un formulario nuevo. La solicitud anterior puede seguir '
          'en Supabase. Vuelve a Mis itinerarios para recuperarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abrir formulario'),
          ),
        ],
      ),
    );
    if (!mounted || proceed != true) return;
    widget.controller.startAnotherDraft();
    _form.currentState?.reset();
    setState(() {
      _review = false;
      _name.clear();
      _destination.clear();
      _budget.clear();
      _interests.clear();
      _start = null;
      _end = null;
    });
  }
}
