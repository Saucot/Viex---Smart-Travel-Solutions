/// Datos visuales extraídos del diseño Figma de VIEX.
/// No representan registros obtenidos del backend.
class DemoExperience {
  const DemoExperience({
    required this.id,
    required this.title,
    required this.description,
    required this.priceLabel,
    required this.imageAsset,
    required this.category,
  });

  final String id;
  final String title;
  final String description;
  final String priceLabel;
  final String imageAsset;
  final String category;
}

const demoExperiences = <DemoExperience>[
  DemoExperience(
    id: 'barro',
    title: 'Clase de Barro Local',
    description: 'Clase de experiencia de creación de artesanías tradicionales...',
    priceLabel: r'$17',
    imageAsset: 'assets/figma/clase_barro.png',
    category: 'Cultura',
  ),
  DemoExperience(
    id: 'cuatrimotos',
    title: 'Cuatrimotos Experience',
    description: 'Actividades divertidas y extremas para explorar...',
    priceLabel: r'$18',
    imageAsset: 'assets/figma/cuatrimotos.png',
    category: 'Aventura',
  ),
  DemoExperience(
    id: 'hiking',
    title: 'Hiking',
    description: 'Vistas espectaculares y guías de confianza para disfrutar...',
    priceLabel: r'$20',
    imageAsset: 'assets/figma/hiking.png',
    category: 'Naturaleza',
  ),
];

DemoExperience? demoExperienceById(String id) {
  for (final experience in demoExperiences) {
    if (experience.id == id) return experience;
  }
  return null;
}
