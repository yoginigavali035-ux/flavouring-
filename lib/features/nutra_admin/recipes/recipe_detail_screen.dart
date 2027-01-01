import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import 'recipe_model.dart';
import 'recipe_theme.dart';

/// Full Recipe Details screen displaying metadata, 4 colored nutrition cards,
/// conditional playable video preview, ingredients list, and numbered steps.
class RecipeDetailScreen extends StatelessWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipe,
    required this.onWatchVideo,
    this.onEdit,
    this.onDelete,
  });

  final RecipeModel recipe;
  final VoidCallback onWatchVideo;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final parsedVideo = recipe.parsedVideo;
    final heroUrl = recipe.displayImageUrl;

    return Scaffold(
      backgroundColor: RecipeTheme.background,
      appBar: AppBar(
        backgroundColor: RecipeTheme.darkGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          recipe.title.isNotEmpty ? recipe.title : 'Recipe Details',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        actions: [
          if (onEdit != null)
            IconButton(
              tooltip: 'Edit Recipe',
              icon: const Icon(Icons.edit_outlined),
              onPressed: onEdit,
            ),
          if (onDelete != null)
            IconButton(
              tooltip: 'Delete Recipe',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: onDelete,
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            if (heroUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 210,
                  width: double.infinity,
                  child: Image.network(
                    heroUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _HeroFallbackBanner(recipe: recipe),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Title, description & tags
            Container(
              padding: const EdgeInsets.all(16),
              decoration: RecipeTheme.cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          recipe.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: RecipeTheme.primaryText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: recipe.isAssignedOnly
                              ? RecipeTheme.amberCardBg
                              : RecipeTheme.lightGreen,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          recipe.isAssignedOnly ? 'Assigned only' : 'Public',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: recipe.isAssignedOnly
                                ? RecipeTheme.orangeDark
                                : RecipeTheme.darkGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (recipe.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      recipe.description,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: RecipeTheme.secondaryText,
                        height: 1.45,
                      ),
                    ),
                  ],
                  if (recipe.tags.isNotEmpty || recipe.category != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (recipe.category != null)
                          _TagPill(label: recipe.category!),
                        for (final tag in recipe.tags) _TagPill(label: tag),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 4 Colored Nutrition Cards
            LayoutBuilder(
              builder: (context, constraints) {
                final fourAcross = constraints.maxWidth >= 300;
                final cardWidth = fourAcross
                    ? (constraints.maxWidth - 24) / 4
                    : (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _NutritionCard(
                      width: cardWidth,
                      icon: Icons.local_fire_department_rounded,
                      value: recipe.formattedCalories,
                      label: 'Kcal',
                      bg: RecipeTheme.orangeBg,
                      fg: RecipeTheme.orangeDark,
                      iconColor: RecipeTheme.orange,
                    ),
                    _NutritionCard(
                      width: cardWidth,
                      icon: Icons.fitness_center_rounded,
                      value: '${recipe.formattedProtein}g',
                      label: 'Protein',
                      bg: RecipeTheme.redBg,
                      fg: RecipeTheme.red,
                      iconColor: RecipeTheme.red,
                    ),
                    _NutritionCard(
                      width: cardWidth,
                      icon: Icons.grain_rounded,
                      value: '${recipe.formattedCarbs}g',
                      label: 'Carbs',
                      bg: RecipeTheme.carbsBg,
                      fg: RecipeTheme.darkGreen,
                      iconColor: RecipeTheme.darkGreen,
                    ),
                    _NutritionCard(
                      width: cardWidth,
                      icon: Icons.water_drop_rounded,
                      value: '${recipe.formattedFat}g',
                      label: 'Fat',
                      bg: RecipeTheme.fatBg,
                      fg: RecipeTheme.fatFg,
                      iconColor: RecipeTheme.fatFg,
                    ),
                  ],
                );
              },
            ),

            // Conditional Video Preview Section (hidden completely if no videoUrl)
            if (recipe.hasVideo) ...[
              const SizedBox(height: 14),
              _VideoPreviewCard(
                parsed: parsedVideo,
                heroUrl: heroUrl,
                onPlay: onWatchVideo,
              ),
            ],

            if (recipe.ingredients.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: RecipeTheme.cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.shopping_basket_outlined,
                          size: 18,
                          color: RecipeTheme.darkGreen,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Ingredients',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: RecipeTheme.primaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < recipe.ingredients.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: RecipeTheme.darkGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                recipe.ingredients[i].name,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: RecipeTheme.primaryText,
                                ),
                              ),
                            ),
                            if (recipe.ingredients[i].amount.isNotEmpty)
                              Text(
                                recipe.ingredients[i].amount,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: RecipeTheme.secondaryText,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (i < recipe.ingredients.length - 1)
                        const Divider(height: 1, color: RecipeTheme.border),
                    ],
                  ],
                ),
              ),
            ],

            if (recipe.steps.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: RecipeTheme.cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.format_list_numbered_rounded,
                          size: 18,
                          color: RecipeTheme.darkGreen,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Preparation Steps',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: RecipeTheme.primaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < recipe.steps.length; i++) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              color: RecipeTheme.lightGreen,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: RecipeTheme.darkGreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              recipe.steps[i].description,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: RecipeTheme.primaryText,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (i < recipe.steps.length - 1)
                        const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroFallbackBanner extends StatelessWidget {
  const _HeroFallbackBanner({required this.recipe});

  final RecipeModel recipe;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: RecipeTheme.lightGreen,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.restaurant_menu_rounded,
            size: 42,
            color: RecipeTheme.darkGreen,
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              recipe.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: RecipeTheme.darkGreen,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: RecipeTheme.lightGreen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RecipeTheme.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: RecipeTheme.darkGreen,
        ),
      ),
    );
  }
}

class _NutritionCard extends StatelessWidget {
  const _NutritionCard({
    required this.width,
    required this.icon,
    required this.value,
    required this.label,
    required this.bg,
    required this.fg,
    required this.iconColor,
  });

  final double width;
  final IconData icon;
  final String value;
  final String label;
  final Color bg;
  final Color fg;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.14)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoPreviewCard extends StatelessWidget {
  const _VideoPreviewCard({
    required this.parsed,
    required this.heroUrl,
    required this.onPlay,
  });

  final ParsedRecipeVideo parsed;
  final String? heroUrl;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final isInvalid = parsed.type == RecipeVideoType.invalid;

    return Container(
      decoration: RecipeTheme.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPlay,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (heroUrl != null)
                    Image.network(
                      heroUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(BrandHex.ink),
                      ),
                    )
                  else
                    Container(
                      color: const Color(BrandHex.ink),
                    ),
                  Container(color: Colors.black.withValues(alpha: 0.42)),
                  Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Icon(
                        isInvalid
                            ? Icons.error_outline_rounded
                            : Icons.play_arrow_rounded,
                        color: isInvalid
                            ? RecipeTheme.red
                            : RecipeTheme.darkGreen,
                        size: 34,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        parsed.typeBadgeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isInvalid
                          ? (parsed.errorMessage ?? 'Invalid video URL')
                          : 'Watch Recipe Preparation Video',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isInvalid
                            ? RecipeTheme.red
                            : RecipeTheme.primaryText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: RecipeTheme.darkGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Play Video',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
