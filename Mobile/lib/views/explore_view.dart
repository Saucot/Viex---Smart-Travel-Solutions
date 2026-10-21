import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'widgets/demo_experience.dart';
import 'widgets/viex_ui.dart';

/// Figma 39:57. Búsqueda y categorías sobre datos locales de demostración.
class ExploreView extends StatefulWidget {
  const ExploreView({super.key});

  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> {
  final _search = TextEditingController();
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = demoExperiences.where((experience) {
      final textMatch = experience.title.toLowerCase().contains(query) ||
          experience.description.toLowerCase().contains(query);
      return textMatch && (_category == null || experience.category == _category);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: const ViexBottomNav(active: 1),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Text('VIEX',
                  style: TextStyle(fontSize: 37, fontWeight: FontWeight.w900,
                    letterSpacing: 4, color: Color(0xFF005BAF))),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Buscar experiencias',
                        hintStyle: const TextStyle(color: Color(0xFFB4B4B4)),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  ElevatedButton(
                    onPressed: () => _showFilters(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ViexPalette.blue,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Filtros'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                children: [
                  for (final category in const ['Aventura', 'Culinario', 'Cultura', 'Naturaleza'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (selected) => setState(() {
                          _category = selected ? category : null;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('No hay experiencias de demostración para este filtro.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
                      itemCount: matches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) => _ExploreCard(experience: matches[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFilters(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (bottomContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Filtrar por categoría',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              for (final category in const ['Todas', 'Aventura', 'Culinario', 'Cultura', 'Naturaleza'])
                ListTile(
                  title: Text(category),
                  onTap: () {
                    setState(() => _category = category == 'Todas' ? null : category);
                    Navigator.of(bottomContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExploreCard extends StatelessWidget {
  const _ExploreCard({required this.experience});
  final DemoExperience experience;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFDFDFDF),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/experiencia/${experience.id}'),
        child: SizedBox(
          height: 168,
          child: Row(
            children: [
              SizedBox(
                width: 145,
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: ViexExperienceImage(
                        asset: experience.imageAsset, height: 127),
                    ),
                    Expanded(child: Center(
                      child: Text(experience.priceLabel,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    )),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(experience.title, maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Expanded(child: Text(experience.description,
                        maxLines: 3, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, height: 1.3))),
                      const Row(
                        children: [
                          Text('★★★★★', style: TextStyle(color: Colors.orange, fontSize: 19)),
                          Spacer(),
                          Text('5.0', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
