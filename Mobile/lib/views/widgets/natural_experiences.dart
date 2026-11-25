import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'demo_experience.dart';
import 'viex_ui.dart';

class ExperienceStrip extends StatelessWidget {
  const ExperienceStrip({
    super.key,
    required this.experiences,
    this.wide = false,
  });
  final Iterable<DemoExperience> experiences;
  final bool wide;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in experiences)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SizedBox(
              width: wide ? 185 : 145,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/experiencia/${item.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child: ViexExperienceImage(
                          asset: item.imageAsset,
                          height: wide ? 106 : 122,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: ViexPalette.sand,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            item.category,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
