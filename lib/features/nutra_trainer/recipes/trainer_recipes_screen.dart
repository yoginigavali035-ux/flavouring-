import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../trainer_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerRecipesScreen extends StatefulWidget {
  const TrainerRecipesScreen({super.key});

  @override
  State<TrainerRecipesScreen> createState() => _TrainerRecipesScreenState();
}

class _TrainerRecipesScreenState extends State<TrainerRecipesScreen> {
  static const _teal = Color(BrandHex.staff);
  bool _isLoading = true;
  List<dynamic> _recipes = [];
  String _searchQuery = '';
  bool _isGridMode = true;

  @override
  void initState() {
    super.initState();
    _fetchRecipes();
  }

  Future<void> _fetchRecipes() async {
    setState(() => _isLoading = true);
    try {
      debugPrint('Fetching trainer recipes...');
      final res = await ApiService.get(ApiConstants.nutraTrainerRecipes);
      debugPrint('Recipes fetch status: ${res.statusCode}, success: ${res.data?['success']}');
      if (res.data?['success'] == true && res.data?['data'] is List) {
        setState(() {
          _recipes = res.data['data'];
        });
      }
    } catch (e) {
      debugPrint('Error fetching recipes: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load recipes: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteRecipe(dynamic recipe) async {
    debugPrint('Delete recipe clicked. Recipe data: $recipe');
    final recipeId = recipe['id'] ?? recipe['_id'];
    debugPrint('Resolved recipeId for delete: $recipeId');
    if (recipeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete: Recipe ID is missing'), backgroundColor: Colors.redAccent),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete Recipe', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
        content: Text('Are you sure you want to delete "${recipe['title'] ?? 'this recipe'}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748b)))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        setState(() => _isLoading = true);
        final res = await ApiService.delete('${ApiConstants.nutraTrainerRecipes}/$recipeId');
        if (res.data?['success'] == true || res.statusCode == 200) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Recipe deleted successfully'), backgroundColor: Colors.green),
          );
          _fetchRecipes();
        }
      } catch (e) {
        debugPrint('Error deleting recipe: $e');
        String errMsg = 'Failed to delete recipe: $e';
        if (e is DioException && (e.response?.statusCode == 404 || e.response?.statusCode == 403)) {
          errMsg = 'Cannot delete default system templates.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errMsg), backgroundColor: Colors.redAccent),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  void _showRecipeDetail(dynamic recipe) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecipeDetailSheet(recipe: recipe),
    );
  }

  void _showCreateOrEditModal([dynamic editData]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecipeCreateOrEditSheet(
        editData: editData,
        onSuccess: () {
          Navigator.pop(context);
          _fetchRecipes();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = _recipes.where((r) {
      final titleMatch = (r['title'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
      final tagMatch = (r['tags'] as List?)?.any((t) => t.toString().toLowerCase().contains(_searchQuery.toLowerCase())) ?? false;
      return titleMatch || tagMatch;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'RecipeMaker'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: const Text('Recipe Maker', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchRecipes,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : Column(
              children: [
                // Top Search & Filter Bar
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFe2e8f0)),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))
                            ],
                          ),
                          child: TextField(
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                            decoration: const InputDecoration(
                              hintText: 'Search recipes or tags...',
                              hintStyle: TextStyle(color: Color(0xFF94a3b8)),
                              border: InputBorder.none,
                              prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                              prefixIconConstraints: BoxConstraints(minWidth: 32, minHeight: 20),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFe2e8f0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.grid_view_rounded, size: 20, color: _isGridMode ? _teal : const Color(0xFF94a3b8)),
                              onPressed: () => setState(() => _isGridMode = true),
                            ),
                            IconButton(
                              icon: Icon(Icons.view_list_rounded, size: 20, color: !_isGridMode ? _teal : const Color(0xFF94a3b8)),
                              onPressed: () => setState(() => _isGridMode = false),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Stats Banner
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(BrandHex.staff), Color(0xFF0f172a)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(color: const Color(BrandHex.staff).withOpacity(0.2), blurRadius: 12, offset: const Offset(0, 4))
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Recipe Catalog', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                            const SizedBox(height: 4),
                            Text('${filtered.length} Delicious Blueprints', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const Icon(Icons.menu_book_rounded, color: Colors.white30, size: 40),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Recipes Catalog
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState()
                      : _isGridMode
                          ? GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 380,
                                mainAxisExtent: 290,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (_, i) => _buildRecipeCard(filtered[i]),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 16),
                              itemBuilder: (_, i) => _buildRecipeListCard(filtered[i]),
                            ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateOrEditModal(),
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Recipe', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.restaurant_rounded, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty ? 'No Recipes Published' : 'No Recipes Found',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
            ),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isEmpty
                  ? 'Add your first custom recipe and share macro-compliant blueprints with your clients.'
                  : 'Try adjusting your search keywords or tags.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF94a3b8)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecipeCard(dynamic recipe) {
    final tags = (recipe['tags'] as List?) ?? [];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)),
                child: Text('${recipe['calories'] ?? 0} kcal', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal)),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, size: 18, color: Color(0xFF64748b)),
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _showCreateOrEditModal(recipe),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_rounded, size: 18, color: Colors.redAccent),
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _deleteRecipe(recipe),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(recipe['title'] ?? 'Recipe', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(recipe['description'] ?? 'Macro-compliant guide.', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b)), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                if (tags.isNotEmpty)
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: tags.take(2).map<Widget>((t) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFf8fafc), border: Border.all(color: const Color(0xFFe2e8f0)), borderRadius: BorderRadius.circular(6)),
                      child: Text(t.toString(), style: const TextStyle(fontSize: 9, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                    )).toList(),
                  ),
              ],
            ),
          ),
          const Divider(color: Color(0xFFf1f5f9), height: 16),
          // Macro counts row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMacroItem('PRO', '${recipe['protein'] ?? 0}g', Colors.red),
              _buildMacroItem('CARB', '${recipe['carbs'] ?? 0}g', Colors.blue),
              _buildMacroItem('FAT', '${recipe['fat'] ?? 0}g', Colors.amber),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => _showRecipeDetail(recipe),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFe2e8f0)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              child: const Text('Open Recipe Guide', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecipeListCard(dynamic recipe) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.menu_book_rounded, color: _teal, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(recipe['title'] ?? 'Recipe', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
                    Text('${recipe['calories'] ?? 0} kcal', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _teal)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(recipe['description'] ?? 'Macro-compliant guide.', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 16),
          IconButton(
            icon: const Icon(Icons.visibility_rounded, color: Color(0xFF64748b)),
            onPressed: () => _showRecipeDetail(recipe),
          ),
          IconButton(
            icon: const Icon(Icons.edit_rounded, color: Color(0xFF64748b)),
            onPressed: () => _showCreateOrEditModal(recipe),
          ),
          IconButton(
            icon: const Icon(Icons.delete_rounded, color: Colors.redAccent),
            onPressed: () => _deleteRecipe(recipe),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroItem(String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6, height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text('$label: ', style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
        Text(value, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w900)),
      ],
    );
  }
}

// ── Recipe Detail Sheet ──
class _RecipeDetailSheet extends StatelessWidget {
  final dynamic recipe;
  const _RecipeDetailSheet({required this.recipe});

  static const _teal = Color(BrandHex.staff);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final ingredients = (recipe['ingredients'] as List?) ?? [];
    final steps = (recipe['steps'] as List?) ?? [];
    final videoUrl = recipe['videoUrl'];

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Color(0xFFf8fafc),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Container(
            width: 36, height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: [
                Expanded(child: Text(recipe['title'] ?? 'Recipe Details', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)))),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b)),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Macros Summarizer
                  Row(
                    children: [
                      _buildMacroSummaryBox('${recipe['calories'] ?? 0}', 'kcal', Colors.orange),
                      const SizedBox(width: 8),
                      _buildMacroSummaryBox('${recipe['protein'] ?? 0}g', 'Protein', Colors.red),
                      const SizedBox(width: 8),
                      _buildMacroSummaryBox('${recipe['carbs'] ?? 0}g', 'Carbs', Colors.blue),
                      const SizedBox(width: 8),
                      _buildMacroSummaryBox('${recipe['fat'] ?? 0}g', 'Fat', Colors.amber),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Description
                  if (recipe['description']?.toString().isNotEmpty == true) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _teal.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _teal.withOpacity(0.15)),
                      ),
                      child: Text(recipe['description'], style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5)),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Video Link
                  if (videoUrl != null && videoUrl.toString().trim().isNotEmpty) ...[
                    const Text('VIDEO REFERENCE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF94a3b8), letterSpacing: 1)),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _launchUrl(videoUrl.toString()),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFe2e8f0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: _teal.withOpacity(0.1), shape: BoxShape.circle),
                              child: const Icon(Icons.play_arrow_rounded, color: _teal, size: 18),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(child: Text('Watch preparation video', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0f172a)))),
                            const Icon(Icons.open_in_new_rounded, size: 16, color: Color(0xFF94a3b8)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Ingredients
                  if (ingredients.isNotEmpty) ...[
                    const Text('INGREDIENTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF94a3b8), letterSpacing: 1)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: Column(
                        children: ingredients.asMap().entries.map<Widget>((e) {
                          final ing = e.value;
                          final last = e.key == ingredients.length - 1;
                          return Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(ing['name'] ?? '-', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF334155))),
                                  Text(ing['amount'] ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
                                ],
                              ),
                              if (!last) const Divider(height: 16, color: Color(0xFFf1f5f9)),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Steps
                  if (steps.isNotEmpty) ...[
                    const Text('COOKING STEPS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF94a3b8), letterSpacing: 1)),
                    const SizedBox(height: 10),
                    ...steps.asMap().entries.map<Widget>((e) {
                      final step = e.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFe2e8f0)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 24, height: 24,
                              decoration: const BoxDecoration(color: _teal, shape: BoxShape.circle),
                              child: Center(child: Text('${e.key + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11))),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(step['description'] ?? step.toString(), style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5))),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroSummaryBox(String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 9, color: color.withOpacity(0.7), fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

// ── Recipe Create or Edit Sheet ──
class _RecipeCreateOrEditSheet extends StatefulWidget {
  final dynamic editData;
  final VoidCallback onSuccess;

  const _RecipeCreateOrEditSheet({this.editData, required this.onSuccess});

  @override
  State<_RecipeCreateOrEditSheet> createState() => _RecipeCreateOrEditSheetState();
}

class _RecipeCreateOrEditSheetState extends State<_RecipeCreateOrEditSheet> {
  final _formKey = GlobalKey<FormState>();
  static const _teal = Color(BrandHex.staff);
  bool _isSaving = false;

  late TextEditingController _titleController;
  late TextEditingController _descController;
  late TextEditingController _videoUrlController;
  late TextEditingController _calController;
  late TextEditingController _proController;
  late TextEditingController _carbController;
  late TextEditingController _fatController;
  late TextEditingController _tagsController;
  String _visibility = 'public';

  List<Map<String, String>> _ingredients = [];
  List<Map<String, String>> _steps = [];

  @override
  void initState() {
    super.initState();
    final d = widget.editData;
    _titleController = TextEditingController(text: d?['title'] ?? '');
    _descController = TextEditingController(text: d?['description'] ?? '');
    _videoUrlController = TextEditingController(text: d?['videoUrl'] ?? '');
    _calController = TextEditingController(text: d?['calories']?.toString() ?? '');
    _proController = TextEditingController(text: d?['protein']?.toString() ?? '');
    _carbController = TextEditingController(text: d?['carbs']?.toString() ?? '');
    _fatController = TextEditingController(text: d?['fat']?.toString() ?? '');

    final List? tagsList = d?['tags'];
    _tagsController = TextEditingController(text: tagsList?.join(', ') ?? '');
    _visibility = d?['visibility'] ?? 'public';

    final List? rawIngs = d?['ingredients'];
    if (rawIngs != null) {
      _ingredients = rawIngs.map<Map<String, String>>((i) {
        final map = i as Map;
        return {
          'name': map['name']?.toString() ?? '',
          'amount': map['amount']?.toString() ?? '',
        };
      }).toList();
    } else {
      _ingredients = [{'name': '', 'amount': ''}];
    }

    final List? rawSteps = d?['steps'];
    if (rawSteps != null) {
      _steps = rawSteps.map<Map<String, String>>((s) {
        final map = s as Map;
        return {
          'description': map['description']?.toString() ?? '',
        };
      }).toList();
    } else {
      _steps = [{'description': ''}];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _videoUrlController.dispose();
    _calController.dispose();
    _proController.dispose();
    _carbController.dispose();
    _fatController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_titleController.text.trim().isEmpty || _calController.text.trim().isEmpty) return;

    setState(() => _isSaving = true);

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final validIngs = _ingredients
        .where((i) => (i['name'] ?? '').trim().isNotEmpty)
        .map((i) => {
              'name': (i['name'] ?? '').trim(),
              'amount': (i['amount'] ?? '').trim(),
            })
        .toList();

    final validSteps = _steps
        .where((s) => (s['description'] ?? '').trim().isNotEmpty)
        .map((s) => {
              'description': (s['description'] ?? '').trim(),
            })
        .toList();

    final payload = {
      'title': _titleController.text.trim(),
      'description': _descController.text.trim(),
      'videoUrl': _videoUrlController.text.trim(),
      'calories': int.tryParse(_calController.text.trim()) ?? 0,
      'protein': int.tryParse(_proController.text.trim()) ?? 0,
      'carbs': int.tryParse(_carbController.text.trim()) ?? 0,
      'fat': int.tryParse(_fatController.text.trim()) ?? 0,
      'tags': tags,
      'visibility': _visibility,
      'ingredients': validIngs,
      'steps': validSteps,
    };

    try {
      Response res;
      final recipeId = widget.editData?['id'] ?? widget.editData?['_id'];
      if (recipeId != null) {
        try {
          res = await ApiService.put('${ApiConstants.nutraTrainerRecipes}/$recipeId', data: payload);
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 404) {
            debugPrint('PUT returned 404. Falling back to POST (create customized clone)...');
            res = await ApiService.post(ApiConstants.nutraTrainerRecipes, data: payload);
          } else {
            rethrow;
          }
        }
      } else {
        res = await ApiService.post(ApiConstants.nutraTrainerRecipes, data: payload);
      }

      if (res.data?['success'] == true || res.statusCode == 200 || res.statusCode == 201) {
        final isCloned = recipeId != null && res.requestOptions.method == 'POST';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isCloned 
                ? 'Recipe customized and saved to your library!' 
                : (recipeId != null ? 'Recipe updated successfully!' : 'Recipe published successfully!')),
            backgroundColor: Colors.green,
          ),
        );
        widget.onSuccess();
      }
    } catch (e) {
      debugPrint('Error saving recipe: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save recipe: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Container(
            width: 36, height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(child: Text(widget.editData != null ? 'Edit Custom Recipe' : 'Publish Custom Recipe', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)))),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  _buildInputLabel('Recipe Title *'),
                  TextFormField(
                    controller: _titleController,
                    validator: (v) => v!.trim().isEmpty ? 'Title is required' : null,
                    decoration: _inputDecoration('e.g. Protein Avocado Wrap'),
                  ),
                  const SizedBox(height: 16),

                  _buildInputLabel('Video / Reference URL'),
                  TextFormField(
                    controller: _videoUrlController,
                    decoration: _inputDecoration('https://youtube.com/...'),
                  ),
                  const SizedBox(height: 16),

                  _buildInputLabel('Description / Prep Guide'),
                  TextFormField(
                    controller: _descController,
                    maxLines: 3,
                    decoration: _inputDecoration('Give a brief description or instructions...'),
                  ),
                  const SizedBox(height: 16),

                  _buildInputLabel('Tags (comma separated)'),
                  TextFormField(
                    controller: _tagsController,
                    decoration: _inputDecoration('Vegan, High-Protein, Snack'),
                  ),
                  const SizedBox(height: 20),

                  // Visibility Scoping
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(BrandHex.staffTint).withOpacity(0.5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('RECIPE VISIBILITY SCOPING', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5)),
                        SizedBox(height: 12),
                        RadioListTile<String>(
                          value: 'assigned',
                          groupValue: _visibility,
                          activeColor: _teal,
                          contentPadding: EdgeInsets.zero,
                          title: Text('Only My Assigned Members'.t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                          subtitle: Text('Only members assigned to your care will see this recipe'.t, style: TextStyle(fontSize: 10, color: Color(0xFF64748b))),
                          onChanged: (v) => setState(() => _visibility = v!),
                        ),
                        RadioListTile<String>(
                          value: 'public',
                          groupValue: _visibility,
                          activeColor: _teal,
                          contentPadding: EdgeInsets.zero,
                          title: Text('Everyone in Organization'.t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
                          subtitle: Text('All members in this entire organization can find and use this recipe'.t, style: TextStyle(fontSize: 10, color: Color(0xFF64748b))),
                          onChanged: (v) => setState(() => _visibility = v!),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Macro elements
                  const Text('MACROS PER SERVING', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            const Text('CALORIES', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _calController,
                              keyboardType: TextInputType.number,
                              validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                              decoration: _macroDecoration(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('PROTEIN (G)', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _proController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                              decoration: _macroDecoration(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('CARBS (G)', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _carbController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                              decoration: _macroDecoration(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('FAT (G)', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _fatController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.amber),
                              decoration: _macroDecoration(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Ingredients List
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('INGREDIENTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
                      TextButton.icon(
                        onPressed: () => setState(() => _ingredients.add({'name': '', 'amount': ''})),
                        icon: const Icon(Icons.add_rounded, size: 14, color: _teal),
                        label: const Text('Add Item', style: TextStyle(fontSize: 11, color: _teal, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._ingredients.asMap().entries.map<Widget>((e) {
                    final idx = e.key;
                    final ing = e.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              initialValue: ing['name'],
                              onChanged: (v) => _ingredients[idx]['name'] = v,
                              decoration: _inputDecoration('e.g. Chicken breast'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 1,
                            child: TextFormField(
                              initialValue: ing['amount'],
                              onChanged: (v) => _ingredients[idx]['amount'] = v,
                              decoration: _inputDecoration('e.g. 150g'),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.delete_rounded, size: 18, color: Colors.grey),
                            onPressed: () => setState(() => _ingredients.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 20),

                  // Cooking Steps
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('PREPARATION STEPS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
                      TextButton.icon(
                        onPressed: () => setState(() => _steps.add({'description': ''})),
                        icon: const Icon(Icons.add_rounded, size: 14, color: _teal),
                        label: const Text('Add Step', style: TextStyle(fontSize: 11, color: _teal, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._steps.asMap().entries.map<Widget>((e) {
                    final idx = e.key;
                    final step = e.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFFf1f5f9),
                            child: Text('${idx + 1}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: step['description'],
                              onChanged: (v) => _steps[idx]['description'] = v,
                              decoration: _inputDecoration('e.g. Slice chicken into thin strips'),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.delete_rounded, size: 18, color: Colors.grey),
                            onPressed: () => setState(() => _steps.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 32),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFe2e8f0)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _teal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            elevation: 0,
                          ),
                          child: _isSaving
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('Save & Publish Recipe', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0, top: 4.0),
      child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _teal),
      ),
    );
  }

  InputDecoration _macroDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _teal),
      ),
    );
  }
}
