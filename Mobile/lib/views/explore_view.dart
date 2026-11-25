import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import 'widgets/demo_experience.dart';
import 'widgets/natural_experiences.dart';
import 'widgets/natural_ui.dart';
import 'widgets/viex_ui.dart';

/// Conserva la búsqueda mientras se navega entre pestañas de la misma sesión.
class ExploreSearchState {
  int? _sessionRevision;
  String _query = '';
  String? _category;

  void _resetFor(int revision) {
    if (_sessionRevision == revision) return;
    _sessionRevision = revision;
    _query = '';
    _category = null;
  }
}

class ExploreView extends StatefulWidget {
  const ExploreView({
    super.key,
    required this.authController,
    required this.search,
  });
  final AuthController authController;
  final ExploreSearchState search;
  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> {
  late final TextEditingController _search;
  ExploreSearchState get _state => widget.search;
  AuthController get _auth => widget.authController;
  bool get _demo =>
      _auth.status == AuthStatus.unauthenticated && !_auth.isLoading;

  @override
  void initState() {
    super.initState();
    _state._resetFor(_auth.sessionRevision);
    _search = TextEditingController(text: _state._query);
    _auth.addListener(_updateSession);
  }

  void _updateSession() {
    if (_state._sessionRevision == _auth.sessionRevision) return;
    setState(() {
      _state._resetFor(_auth.sessionRevision);
      _search.clear();
    });
  }

  @override
  void dispose() {
    _auth.removeListener(_updateSession);
    _search.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    final revision = _auth.sessionRevision;
    final selected = await showModalBottomSheet<({String? category})>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => ListenableBuilder(
        listenable: _auth,
        builder: (_, _) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Filtrar catálogo de demostración',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (!_demo || _auth.sessionRevision != revision)
                  const Text(
                    'La búsqueda de demostración ya no está disponible en esta sesión.',
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category in <String?>{
                        null,
                        ...demoExperiences.map((item) => item.category),
                      })
                        ChoiceChip(
                          label: Text(category ?? 'Todas'),
                          selected: _state._category == category,
                          onSelected: (_) =>
                              Navigator.of(sheet).pop((category: category)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        selected == null ||
        !_demo ||
        _auth.sessionRevision != revision) {
      return;
    }
    setState(() => _state._category = selected.category);
  }

  void _clearSearch() {
    _search.clear();
    _state._query = '';
  }

  @override
  Widget build(BuildContext context) => NaturalScaffold(
    title: 'Explorar',
    active: 1,
    auth: widget.authController,
    body: ListenableBuilder(
      listenable: widget.authController,
      builder: (context, _) {
        final demo = _demo;
        final query = _search.text
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ')
            .toLowerCase();
        final matches = demoExperiences
            .where(
              (item) =>
                  (_state._category == null ||
                      item.category == _state._category) &&
                  '${item.title} ${item.description}'.toLowerCase().contains(
                    query,
                  ),
            )
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            TextField(
              controller: _search,
              enabled: demo,
              onChanged: (text) => setState(() => _state._query = text),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar lugares, experiencias…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_search.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: demo ? () => setState(_clearSearch) : null,
                        icon: const Icon(Icons.close),
                      ),
                    IconButton(
                      tooltip: 'Filtros',
                      onPressed: demo ? _filters : null,
                      icon: const Icon(Icons.filter_list),
                    ),
                  ],
                ),
              ),
            ),
            if (!demo)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text(
                  _auth.isLoading ? 'Comprobando sesión…' : 'La búsqueda y los filtros estarán disponibles con el catálogo.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: ViexPalette.muted),
                ),
              ),
            if (demo && _state._category != null)
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(_state._category!),
                  onDeleted: () => setState(() => _state._category = null),
                ),
              ),
            const SizedBox(height: 14),
            NaturalCard(
              color: ViexPalette.sky,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Escanear cupón',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        const Text('Consulta la vigencia de un cupón VIEX.'),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: () => context.push('/cupones/consultar'),
                          child: const Text('Abrir cámara'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.qr_code_scanner,
                      size: 56,
                      color: ViexPalette.blueDeep,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            NaturalMapCard(
              title: 'Mapa general',
              actionLabel: 'Expandir mapa',
              tooltip: 'Abrir mapa Mapbox',
              onOpen: () => context.push('/mapa?vista=general'),
            ),
            const SizedBox(height: 24),
            const NaturalSection(
              title: 'Lugares turísticos',
              child: NaturalCard(
                child: Text('El catálogo de lugares aún no está disponible.'),
              ),
            ),
            const NaturalSection(
              title: 'Lugares cercanos',
              child: NaturalCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.near_me_outlined),
                  title: Text('Sin ubicaciones verificadas'),
                  subtitle: Text(
                    'Las distancias estarán disponibles con un catálogo de lugares georreferenciados.',
                  ),
                ),
              ),
            ),
            NaturalSection(
              title: 'Experiencias',
              child: !demo
                  ? const NaturalCard(
                      child: Text(
                        'El catálogo de experiencias aún no está disponible.',
                      ),
                    )
                  : matches.isEmpty
                  ? NaturalCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('No hay experiencias que coincidan.'),
                          TextButton(
                            onPressed: () => setState(() {
                              _clearSearch();
                              _state._category = null;
                            }),
                            child: const Text('Restaurar catálogo'),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Catálogo de demostración'),
                        const SizedBox(height: 8),
                        ExperienceStrip(experiences: matches, wide: true),
                      ],
                    ),
            ),
          ],
        );
      },
    ),
  );
}
