import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/budget_controller.dart';
import '../controllers/gps_lifecycle_binding.dart';
import '../controllers/itinerary_controller.dart';
import '../models/itinerary_draft.dart';
import '../services/itinerary_service.dart';
import 'gps_view.dart';
import 'widgets/demo_experience.dart';
import 'widgets/natural_travel.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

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

class _ItineraryDraftViewState extends State<ItineraryDraftView> with RouteAware {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _budget = TextEditingController();
  final _interests = <String>{};
  DateTime? _start;
  DateTime? _end;
  int _radiusKm = ItineraryDraft.defaultExplorationRadiusKm;
  late int _retryRadiusKm = widget.controller.explorationRadiusKm;
  bool _review = false;
  ModalRoute<dynamic>? _route;
  GpsLifecycleBinding? _lifecycle;

  @override
  void initState() {
    super.initState();
    final gps = widget.controller.gpsController;
    if (gps != null) {
      _lifecycle = GpsLifecycleBinding(
        gps,
        isCurrent: () => _route?.isCurrent ?? true,
        onDeactivate: widget.controller.cancelLocationReading,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      gpsRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) gpsRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() => widget.controller.cancelLocationReading();

  @override
  void didPop() => widget.controller.cancelLocationReading();

  @override
  void didPopNext() => widget.controller.activateLocation();

  @override
  void dispose() {
    gpsRouteObserver.unsubscribe(this);
    _lifecycle?.dispose();
    widget.controller.cancelLocationReading(notify: false);
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool start, FormFieldState<DateTime> field) async {
    final today = widget.controller.localToday;
    final lastDate = DateTime(today.year + 6, today.month, today.day);
    final minDate = start
        ? today
        : (_start != null && !_start!.isBefore(today) ? _start! : today);
    final candidate = (start ? _start : _end) ?? minDate;
    final initialDate = candidate.isBefore(minDate)
        ? minDate
        : candidate.isAfter(lastDate)
        ? lastDate
        : candidate;
    final result = await showDatePicker(
      context: context,
      currentDate: today,
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: lastDate,
      helpText: start ? 'Fecha de inicio' : 'Fecha de finalización',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (!mounted || !field.mounted || result == null) return;
    final picked = DateTime(result.year, result.month, result.day);
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      field.didChange(picked);
    });
  }

  Widget _dateField(bool start) => FormField<DateTime>(
    initialValue: start ? _start : _end,
    validator: (_) {
      final today = widget.controller.localToday;
      if (start) {
        if (_start == null) return 'Elige la fecha de inicio';
        final first = DateTime(_start!.year, _start!.month, _start!.day);
        if (first.isBefore(today)) {
          return 'La fecha de inicio debe ser hoy o posterior';
        }
        return null;
      }
      if (_end == null) return 'Elige la fecha de finalización';
      final last = DateTime(_end!.year, _end!.month, _end!.day);
      if (_start != null) {
        final first = DateTime(_start!.year, _start!.month, _start!.day);
        if (last.isBefore(first)) {
          return 'La fecha final debe ser igual o posterior al inicio';
        }
      } else if (last.isBefore(today)) {
        return 'La fecha final debe ser hoy o posterior';
      }
      return null;
    },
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
    final today = widget.controller.localToday;
    if (_start == null ||
        _end == null ||
        !ItineraryDraft.validDateRange(_start!, _end!, minStartDate: today)) {
      setState(() => _review = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _form.currentState?.validate();
      });
      return;
    }
    final draft = ItineraryDraft(
      name: _name.text,
      start: _start!,
      end: _end!,
      budgetCents: BudgetController.parseBudgetCents(_budget.text)!,
      interests: _interests,
      radiusKm: _radiusKm,
      minStartDate: today,
    );
    _retryRadiusKm = _radiusKm;
    widget.controller.submitDraft(draft);
  }

  bool get _hasDraftInput =>
      ItineraryDraft.validTitle(_name.text) &&
      _start != null &&
      _end != null &&
      ItineraryDraft.validDateRange(
        _start!,
        _end!,
        minStartDate: widget.controller.localToday,
      ) &&
      _interests.isNotEmpty &&
      ItineraryDraft.validBudget(
        BudgetController.parseBudgetCents(_budget.text),
      );

  void _retryAfterLocationError() {
    if (!_hasDraftInput) {
      widget.controller.startAnotherDraft();
      setState(() => _review = false);
      return;
    }
    widget.controller.startAnotherDraft();
    _submit();
  }

  Future<void> _openLocationSettings() async {
    final opened = await widget.controller.openLocationSettings();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudieron abrir los ajustes.')),
      );
    }
  }

  Widget _radiusSelector({
    required int selectedRadius,
    required ValueChanged<int> onChanged,
    String keyPrefix = 'radius-option',
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Radio de exploración',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final radius in ItineraryDraft.explorationRadiiKm)
            ChoiceChip(
              key: ValueKey('$keyPrefix-$radius'),
              label: Text('$radius km'),
              selected: selectedRadius == radius,
              onSelected: (_) => onChanged(radius),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'Radio aproximado en línea recta desde tu ubicación actual. '
        'No representa distancia por carretera.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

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
                        NaturalCard(
                          color: ViexPalette.sand,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.place_outlined,
                                    color: ViexPalette.blueDeep,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Destino',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelLarge,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ItineraryDraft.fixedDestination,
                                key: const Key('fixed-destination'),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Los nuevos itinerarios exploran experiencias '
                                'afiliadas alrededor de tu ubicación actual.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _textField(
                          'Nombre del viaje',
                          _name,
                          Icons.edit_outlined,
                        ),
                        const SizedBox(height: 8),
                        _radiusSelector(
                          selectedRadius: _radiusKm,
                          onChanged: (radius) =>
                              setState(() => _radiusKm = radius),
                        ),
                        const SizedBox(height: 16),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                const Text(ItineraryDraft.fixedDestination),
                Text(
                  'Radio de exploración: $_radiusKm km (línea recta aproximada)',
                ),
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
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Al generar solicitaremos tu ubicación actual en primer plano '
                'para buscar experiencias cercanas sin guardar tus coordenadas.',
              ),
            ),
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
      ),
    );
  }

  Widget _creationPanel(BuildContext context) {
    final controller = widget.controller;
    final trip = controller.generated;
    final stage = controller.creation;
    final title = switch (stage) {
      ItineraryCreationStatus.locating => 'Obteniendo tu ubicación actual…',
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
      ItineraryCreationStatus.retryable =>
        controller.generationFailure == ItineraryFailure.emptyCatalog
            ? 'Sin experiencias cercanas'
            : 'Borrador guardado',
      _ =>
        controller.locationIssue != null
            ? 'Ubicación requerida'
            : controller.generationFailure ==
                  ItineraryFailure.insufficientBudget
            ? 'Presupuesto insuficiente'
            : 'No pudimos completar la solicitud',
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
              if (stage == ItineraryCreationStatus.locating)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Consultamos tu GPS en primer plano para buscar experiencias '
                    'en Comarca Lagunera sin guardar tu ubicación.',
                  ),
                ),
              if (stage == ItineraryCreationStatus.requesting)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Tu borrador está guardado. Estamos preparando propuestas '
                    'en un radio de ${controller.explorationRadiusKm} km según '
                    'tus intereses, fechas y presupuesto. Puedes volver a Mis '
                    'viajes y consultar el estado después.',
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
          if (controller.canOpenLocationSettings) ...[
            OutlinedButton.icon(
              onPressed: _openLocationSettings,
              icon: const Icon(Icons.settings_outlined),
              label: Text(
                controller.locationIssue == ItineraryOriginIssue.deniedForever
                    ? 'Abrir ajustes de la app'
                    : 'Abrir ajustes de ubicación',
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (stage == ItineraryCreationStatus.failed &&
              controller.locationIssue != null &&
              controller.canEditRequest)
            FilledButton(
              onPressed: _retryAfterLocationError,
              child: const Text('Reintentar ubicación y generar'),
            )
          else if (stage == ItineraryCreationStatus.failed &&
              controller.generationFailure ==
                  ItineraryFailure.insufficientBudget &&
              controller.canStartAnother)
            FilledButton(
              onPressed: () => _startAnother(keepPreferences: true),
              child: const Text('Ajustar presupuesto en un nuevo viaje'),
            )
          else if (stage == ItineraryCreationStatus.retryable) ...[
            if (controller.generationFailure ==
                ItineraryFailure.emptyCatalog) ...[
              if (controller.canExpandRadius) ...[
                Text(
                  'Ampliar radio de exploración',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Elige un radio mayor en línea recta aproximada para volver '
                  'a buscar experiencias con este mismo borrador.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final radius in controller.expandableRadiiKm)
                      FilledButton(
                        key: ValueKey('expand-radius-$radius'),
                        onPressed: () {
                          setState(() => _retryRadiusKm = radius);
                          controller.retryGeneration(radiusKm: radius);
                        },
                        child: Text('Ampliar a $radius km'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              FilledButton.tonal(
                onPressed: () => controller.retryGeneration(
                  radiusKm: controller.explorationRadiusKm,
                ),
                child: Text(
                  'Reintentar con ${controller.explorationRadiusKm} km',
                ),
              ),
            ] else ...[
              _radiusSelector(
                selectedRadius: _retryRadiusKm,
                onChanged: (radius) => setState(() => _retryRadiusKm = radius),
                keyPrefix: 'retry-radius-option',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () =>
                    controller.retryGeneration(radiusKm: _retryRadiusKm),
                child: const Text('Generar desde este borrador'),
              ),
            ],
          ] else if (controller.canConsult)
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

  Future<void> _startAnother({bool keepPreferences = false}) async {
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
    if (!keepPreferences) {
      _form.currentState?.reset();
    }
    setState(() {
      _review = false;
      if (!keepPreferences) {
        _name.clear();
        _budget.clear();
        _interests.clear();
        _start = null;
        _end = null;
        _radiusKm = ItineraryDraft.defaultExplorationRadiusKm;
      }
      _retryRadiusKm = _radiusKm;
    });
  }
}
