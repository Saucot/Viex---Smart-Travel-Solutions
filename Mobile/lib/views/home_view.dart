import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';
import 'widgets/demo_experience.dart';
import 'widgets/viex_ui.dart';

/// Figma 2:32. Recomendaciones locales de ejemplo (sin conexión de datos).
class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.authController});

  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: const ViexBottomNav(active: 0),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: ListenableBuilder(
                      listenable: authController,
                      builder: (context, _) {
                        final profile = authController.profile;
                        final name = profile?.name.trim() ?? '';
                        final hasConfirmedProfile =
                            authController.status == AuthStatus.authenticated &&
                            profile?.authId == authController.user?.id &&
                            name.isNotEmpty;

                        return Text(
                          hasConfirmedProfile ? 'Hola, $name' : 'Hola 👋',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                          ),
                        );
                      },
                    ),
                  ),
                  const CircleAvatar(
                    radius: 25,
                    backgroundColor: Color(0xFFE9EEF3),
                    child: Icon(Icons.person),
                  ),
                  IconButton(
                    tooltip: 'Abrir presupuesto',
                    onPressed: () => context.push('/presupuesto'),
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                  ),
                  IconButton(
                    tooltip: 'Abrir mapa Mapbox',
                    onPressed: () => context.push('/mapa'),
                    icon: const Icon(Icons.map_outlined),
                  ),
                  IconButton(
                    tooltip: 'Consultar cupón',
                    onPressed: () => context.push('/cupones/consultar'),
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
              child: TextField(
                readOnly: true,
                onTap: () => context.go('/explorar'),
                decoration: InputDecoration(
                  hintText: 'Buscar experiencias, lugares...',
                  hintStyle: const TextStyle(color: Color(0xFFB4B4B4)),
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Recomendados para ti',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: () => context.push('/gps'),
                    icon: const Icon(Icons.my_location),
                    label: const Text('GPS puntual · S6-01'),
                  ),
                  TextButton.icon(
                    onPressed: () => context.push('/misiones'),
                    icon: const Icon(Icons.explore_outlined),
                    label: const Text('Misiones'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 350,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                itemCount: demoExperiences.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _RecommendationCard(
                  experience: demoExperiences[index],
                ),
              ),
            ),
            const SizedBox(height: 25),
            Center(
              child: SizedBox(
                width: 210,
                child: OutlinedButton(
                  onPressed: () => context.go('/explorar'),
                  style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Ver más...', style: TextStyle(fontSize: 18)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.experience});
  final DemoExperience experience;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 228,
      child: Card(
        margin: EdgeInsets.zero,
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: ViexPalette.muted),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.go('/experiencia/${experience.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ViexExperienceImage(asset: experience.imageAsset, height: 176),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 5),
                child: Text(experience.title, maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(experience.description, maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14,
                    color: Color(0xFF919191), height: 1.25)),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 9),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(experience.priceLabel,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    const Icon(Icons.favorite, color: Colors.red),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
