import 'package:flutter/material.dart';

import 'widgets/demo_experience.dart';
import 'widgets/natural_travel.dart';
import 'widgets/natural_ui.dart';

/// Reúne preferencias locales. La creación remota necesita un flujo autorizado de borrador.
class ItineraryDraftView extends StatefulWidget {
  const ItineraryDraftView({super.key, required this.isDemo});
  final bool isDemo;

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
    validator: (value) =>
        value == null || value.trim().isEmpty ? 'Completa este campo' : null,
  );

  void _reviewPreferences() {
    if (_review || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _review = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Crear itinerario')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: _review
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
                              : 'Revisa tus preferencias. La generación desde la app aún no está disponible.',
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
                          validator: (text) =>
                              RegExp(r'^\d+(?:[.,]\d{1,2})?$')
                                  .hasMatch(text?.trim() ?? '')
                              ? null
                              : 'Escribe un importe válido, con hasta dos decimales',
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
          const Text(
            'La generación se habilitará cuando esté disponible la creación segura de borradores.',
          ),
          const FilledButton(
            onPressed: null,
            child: Text('Generar itinerario'),
          ),
        ],
        OutlinedButton(
          onPressed: () => setState(() => _review = false),
          child: const Text('Editar preferencias'),
        ),
      ],
    );
  }
}
