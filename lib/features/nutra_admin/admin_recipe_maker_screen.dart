import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_navigation.dart';
import 'recipes/recipe_detail_screen.dart';
import 'recipes/recipe_form_screen.dart';
import 'recipes/recipe_model.dart';
import 'recipes/recipe_service.dart';
import 'recipes/recipe_theme.dart';
import 'recipes/recipe_video_screen.dart';

class AdminRecipeMakerScreen extends StatefulWidget {
  const AdminRecipeMakerScreen({
    super.key,
    this.repository,
    this.videoSurfaceBuilderOverride,
    this.urlLauncherOverride,
  });

  final RecipeRepository? repository;
  final RecipeVideoSurfaceBuilder? videoSurfaceBuilderOverride;
  final Future<bool> Function(Uri url)? urlLauncherOverride;

  @override
  State<AdminRecipeMakerScreen> createState() => _AdminRecipeMakerScreenState();
}

class _AdminRecipeMakerScreenState extends State<AdminRecipeMakerScreen> {
  late final RecipeRepository _repository;
  final TextEditingController _searchCtrl = TextEditingController();

  List<RecipeModel> _recipes = const <RecipeModel>[];
  bool _isLoading = true;
  String? _loadError;
  String _search = '';
  bool _isGridView = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? const DefaultRecipeRepository();
    _fetchRecipes();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchRecipes() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final fetched = await _repository.fetchRecipes();
      if (!mounted) return;
      setState(() {
        _recipes = fetched;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load recipes: $e'),
          backgroundColor: RecipeTheme.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<RecipeModel> get _filteredRecipes {
    if (_search.trim().isEmpty) return _recipes;
    return _recipes
        .where((r) => r.matchesSearch(_search))
        .toList(growable: false);
  }

  Future<void> _openCreateOrEdit({RecipeModel? editRecipe}) async {
    final result = await Navigator.of(context).push<RecipeModel>(
      MaterialPageRoute(
        builder: (_) => RecipeFormScreen(
          repository: _repository,
          editRecipe: editRecipe,
        ),
      ),
    );
    if (result != null && mounted) {
      await _fetchRecipes();
    }
  }

  Future<void> _openVideoPlayer(RecipeModel recipe) async {
    final parsed = recipe.parsedVideo;
    if (!recipe.hasVideo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No video link is configured for this recipe.'),
        ),
      );
      return;
    }
    if (parsed.type == RecipeVideoType.invalid || parsed.uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            parsed.errorMessage ?? 'This recipe has an invalid video link.',
          ),
          backgroundColor: RecipeTheme.red,
        ),
      );
      return;
    }

    if (parsed.type == RecipeVideoType.youtube) {
      final launcher =
          widget.urlLauncherOverride ??
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
      bool launched = false;
      try {
        launched = await launcher(parsed.uri!);
      } catch (_) {
        launched = false;
      }
      if (launched || !mounted) return;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecipeVideoScreen(
          recipeTitle: recipe.title,
          videoUrl: recipe.videoUrl,
          surfaceBuilderOverride: widget.videoSurfaceBuilderOverride,
        ),
      ),
    );
  }

  Future<void> _openDetailScreen(RecipeModel recipe) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (detailCtx) => RecipeDetailScreen(
          recipe: recipe,
          onWatchVideo: () => unawaited(_openVideoPlayer(recipe)),
          onEdit: () async {
            Navigator.of(detailCtx).pop();
            await _openCreateOrEdit(editRecipe: recipe);
          },
          onDelete: () async {
            final deleted = await _handleDelete(recipe);
            if (deleted && detailCtx.mounted) {
              Navigator.of(detailCtx).pop();
            }
          },
        ),
      ),
    );
  }

  Future<bool> _handleDelete(RecipeModel recipe) async {
    if (_deleting) return false;
    final confirm = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss delete dialog',
      barrierColor: RecipeTheme.darkGreen.withValues(alpha: 0.34),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 380),
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: RecipeTheme.border),
                  boxShadow: [
                    BoxShadow(
                      color: RecipeTheme.darkGreen.withValues(alpha: 0.16),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: RecipeTheme.redBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        color: RecipeTheme.red,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Delete Recipe',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: RecipeTheme.primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Are you sure you want to delete "${recipe.title}"? This action cannot be undone.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: RecipeTheme.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: RecipeTheme.darkGreen,
                              backgroundColor: RecipeTheme.background,
                              side: const BorderSide(color: RecipeTheme.border),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: RecipeTheme.red,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              'Delete',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
    if (confirm != true) return false;

    setState(() => _deleting = true);
    try {
      await _repository.deleteRecipe(recipe.id);
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted "${recipe.title}"'),
          backgroundColor: RecipeTheme.darkGreen,
        ),
      );
      await _fetchRecipes();
      return true;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete recipe: $e'),
          backgroundColor: RecipeTheme.red,
        ),
      );
      return false;
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _search = '');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRecipes;

    return Scaffold(
      backgroundColor: RecipeTheme.background,
      appBar: AppBar(
        backgroundColor: RecipeTheme.darkGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Recipe Maker',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh recipes',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isLoading ? null : _fetchRecipes,
          ),
        ],
      ),
      drawer: const NutraAdminDrawer(currentRoute: 'Recipe Maker'),
      body: SafeArea(
        child: Column(
          children: [
            _buildSearchAndActionHeader(),
            _buildCountAndLayoutBar(filtered.length, _recipes.length),
            Expanded(
              child: _buildBody(filtered),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchAndActionHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackControls = constraints.maxWidth < 300;
          final searchField = TextField(
            key: const ValueKey('recipe_search_field'),
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _search = v),
            decoration: RecipeTheme.inputDecoration(
              hintText: 'Search recipes...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: RecipeTheme.secondaryText,
              ),
              suffixIcon: _search.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: RecipeTheme.secondaryText,
                      ),
                      onPressed: _clearSearch,
                    )
                  : null,
            ),
          );

          final newRecipeBtn = ElevatedButton.icon(
            key: const ValueKey('new_recipe_button'),
            onPressed: () => _openCreateOrEdit(),
            style: ElevatedButton.styleFrom(
              backgroundColor: RecipeTheme.darkGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text(
              'New Recipe',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          );

          if (stackControls) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchField,
                const SizedBox(height: 8),
                newRecipeBtn,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: searchField),
              const SizedBox(width: 10),
              newRecipeBtn,
            ],
          );
        },
      ),
    );
  }

  Widget _buildCountAndLayoutBar(int filteredCount, int totalCount) {
    final countLabel = _search.trim().isEmpty
        ? '$totalCount recipe${totalCount == 1 ? '' : 's'}'
        : '$filteredCount of $totalCount recipe${totalCount == 1 ? '' : 's'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: RecipeTheme.freshGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              countLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: RecipeTheme.primaryText,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RecipeTheme.border),
            ),
            padding: const EdgeInsets.all(2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _layoutToggleBtn(
                  key: const ValueKey('recipe_list_view_btn'),
                  selected: !_isGridView,
                  icon: Icons.view_list_rounded,
                  tooltip: 'List view',
                  onTap: () => setState(() => _isGridView = false),
                ),
                _layoutToggleBtn(
                  key: const ValueKey('recipe_grid_view_btn'),
                  selected: _isGridView,
                  icon: Icons.grid_view_rounded,
                  tooltip: 'Grid view',
                  onTap: () => setState(() => _isGridView = true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _layoutToggleBtn({
    required Key key,
    required bool selected,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? RecipeTheme.lightGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? RecipeTheme.darkGreen : RecipeTheme.secondaryText,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(List<RecipeModel> filtered) {
    if (_isLoading && _recipes.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: RecipeTheme.darkGreen),
      );
    }

    if (_loadError != null && _recipes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: RecipeTheme.cardDecoration(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 42,
                  color: RecipeTheme.red,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Unable to Load Recipes',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RecipeTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: RecipeTheme.secondaryText,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _fetchRecipes,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: RecipeTheme.darkGreen,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      final hasQuery = _search.trim().isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: RecipeTheme.cardDecoration(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: RecipeTheme.lightGreen,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.restaurant_menu_rounded,
                    color: RecipeTheme.darkGreen,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  hasQuery ? 'No matching recipes found' : 'No recipes created yet',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RecipeTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  hasQuery
                      ? 'Try searching a different dish name, tag, or ingredient description.'
                      : 'Tap "+ New Recipe" to publish your first nutrition recipe.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: RecipeTheme.secondaryText,
                  ),
                ),
                const SizedBox(height: 14),
                if (hasQuery)
                  OutlinedButton.icon(
                    onPressed: _clearSearch,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RecipeTheme.darkGreen,
                      side: const BorderSide(color: RecipeTheme.border),
                    ),
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    label: const Text('Clear Search'),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: () => _openCreateOrEdit(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: RecipeTheme.darkGreen,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Recipe'),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: RecipeTheme.darkGreen,
      onRefresh: _fetchRecipes,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final int columns = !_isGridView
              ? 1
              : (constraints.maxWidth >= 900
                    ? 3
                    : (constraints.maxWidth >= 360 ? 2 : 1));

          if (columns == 1) {
            return ListView.builder(
              key: const PageStorageKey<String>('recipe_maker_list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: filtered.length,
              itemBuilder: (ctx, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _RecipeCard(
                  recipe: filtered[i],
                  compact: false,
                  onView: () => _openDetailScreen(filtered[i]),
                  onEdit: () => _openCreateOrEdit(editRecipe: filtered[i]),
                  onDelete: () => _handleDelete(filtered[i]),
                  onWatchVideo: () => _openVideoPlayer(filtered[i]),
                ),
              ),
            );
          }

          final rowCount = (filtered.length + columns - 1) ~/ columns;
          return ListView.builder(
            key: const PageStorageKey<String>('recipe_maker_grid'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: rowCount,
            itemBuilder: (ctx, rowIdx) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 10),
                      Expanded(
                        child: (rowIdx * columns + col) < filtered.length
                            ? _RecipeCard(
                                recipe: filtered[rowIdx * columns + col],
                                compact: true,
                                onView: () => _openDetailScreen(
                                  filtered[rowIdx * columns + col],
                                ),
                                onEdit: () => _openCreateOrEdit(
                                  editRecipe: filtered[rowIdx * columns + col],
                                ),
                                onDelete: () => _handleDelete(
                                  filtered[rowIdx * columns + col],
                                ),
                                onWatchVideo: () => _openVideoPlayer(
                                  filtered[rowIdx * columns + col],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({
    required this.recipe,
    required this.compact,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
    required this.onWatchVideo,
  });

  final RecipeModel recipe;
  final bool compact;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onWatchVideo;

  @override
  Widget build(BuildContext context) {
    final thumbUrl = recipe.displayImageUrl;
    final cardKey = ValueKey<String>(
      'recipe_card_${recipe.id.isNotEmpty ? recipe.id : recipe.title}',
    );

    return Container(
      key: cardKey,
      decoration: RecipeTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onView,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 11 : 14,
                compact ? 11 : 14,
                compact ? 11 : 14,
                12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _RecipeThumbnail(
                        imageUrl: thumbUrl,
                        size: compact ? 44 : 56,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              recipe.title.isNotEmpty
                                  ? recipe.title
                                  : 'Untitled Recipe',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: compact ? 14 : 16,
                                fontWeight: FontWeight.w800,
                                color: RecipeTheme.primaryText,
                                height: 1.25,
                              ),
                            ),
                            if (recipe.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                recipe.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: RecipeTheme.secondaryText,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),

                  // Nutrition row
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MacroPill(
                        icon: Icons.local_fire_department_rounded,
                        label: '${recipe.formattedCalories} kcal',
                        bg: RecipeTheme.orangeBg,
                        fg: RecipeTheme.orangeDark,
                        iconColor: RecipeTheme.orange,
                      ),
                      _MacroPill(
                        icon: Icons.bolt_rounded,
                        label: '${recipe.formattedProtein}g',
                        bg: RecipeTheme.redBg,
                        fg: RecipeTheme.red,
                        iconColor: RecipeTheme.red,
                      ),
                      _MacroPill(
                        icon: Icons.grain_rounded,
                        label: '${recipe.formattedCarbs}g',
                        bg: RecipeTheme.carbsBg,
                        fg: RecipeTheme.darkGreen,
                        iconColor: RecipeTheme.darkGreen,
                      ),
                      _MacroPill(
                        icon: Icons.water_drop_rounded,
                        label: '${recipe.formattedFat}g',
                        bg: RecipeTheme.amberCardBg,
                        fg: RecipeTheme.orangeDark,
                        iconColor: RecipeTheme.orange,
                      ),
                    ],
                  ),

                  if (recipe.hasVideo ||
                      recipe.isAssignedOnly ||
                      recipe.category != null ||
                      recipe.tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (recipe.hasVideo)
                          InkWell(
                            key: ValueKey<String>(
                              'recipe_video_btn_${recipe.id.isNotEmpty ? recipe.id : recipe.title}',
                            ),
                            onTap: onWatchVideo,
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: RecipeTheme.lightGreen,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: RecipeTheme.darkGreen
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.play_arrow_rounded,
                                    size: 14,
                                    color: RecipeTheme.darkGreen,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Video',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: RecipeTheme.darkGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (recipe.isAssignedOnly)
                          const _InfoTagChip(
                            label: 'Assigned only',
                            bg: RecipeTheme.amberCardBg,
                            fg: RecipeTheme.orangeDark,
                          ),
                        if (recipe.category != null)
                          _InfoTagChip(label: recipe.category!),
                        for (final tag in recipe.tags.take(compact ? 2 : 4))
                          _InfoTagChip(label: tag),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: RecipeTheme.border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            child: Row(
              children: [
                _CardActionButton(
                  icon: Icons.visibility_outlined,
                  label: 'View',
                  color: RecipeTheme.darkGreen,
                  onTap: onView,
                ),
                _CardActionButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit',
                  color: RecipeTheme.orangeDark,
                  onTap: onEdit,
                ),
                _CardActionButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  color: RecipeTheme.red,
                  onTap: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipeThumbnail extends StatelessWidget {
  const _RecipeThumbnail({required this.imageUrl, required this.size});

  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: RecipeTheme.lightGreen,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RecipeTheme.border),
      ),
      child: Icon(
        Icons.restaurant_menu_rounded,
        color: RecipeTheme.darkGreen,
        size: size * 0.48,
      ),
    );

    if (imageUrl == null) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          imageUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class _MacroPill extends StatelessWidget {
  const _MacroPill({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTagChip extends StatelessWidget {
  const _InfoTagChip({
    required this.label,
    this.bg = const Color(0xFFF1F5F2),
    this.fg = RecipeTheme.primaryText,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _CardActionButton extends StatelessWidget {
  const _CardActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
