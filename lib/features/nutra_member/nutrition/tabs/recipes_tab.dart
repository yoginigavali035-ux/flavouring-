import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

class RecipesTab extends StatefulWidget {
  const RecipesTab({Key? key}) : super(key: key);
  @override
  State<RecipesTab> createState() => _RecipesTabState();
}

class _RecipesTabState extends State<RecipesTab> {
  bool _isLoading = true;
  List<dynamic> _recipes = [];
  String _search = '';
  dynamic _selectedRecipe;

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() { super.initState(); _fetch(); }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final r = await ApiService.get(ApiConstants.nutraAdminRecipes);
      if (r.data['success'] == true) {
        setState(() => _recipes = r.data['data'] ?? []);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> get _filtered => _search.isEmpty
      ? _recipes
      : _recipes.where((r) =>
          (r['title'] ?? '').toString().toLowerCase().contains(_search.toLowerCase())).toList();

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return Column(children: [
      // Search bar
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: TextField(
          onChanged: (v) => setState(() => _search = v),
          decoration: InputDecoration(
            hintText: 'Search recipes…',
            hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13),
            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _fetch,
          color: _teal,
          child: _filtered.isEmpty ? _buildEmpty() : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _filtered.length,
            itemBuilder: (ctx, i) => _RecipeCard(
              recipe: _filtered[i],
              onTap: () => _showDetail(_filtered[i]),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _buildEmpty() => ListView(children: [
    const SizedBox(height: 60),
    const Icon(Icons.menu_book_outlined, size: 56, color: Color(0xFFcbd5e1)),
    const SizedBox(height: 12),
    Center(child: Text(
      _search.isEmpty ? 'No recipes found.' : 'No results for "$_search".',
      style: const TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.w600))),
  ]);

  void _showDetail(dynamic recipe) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecipeDetailSheet(recipe: recipe),
    );
  }
}

// ── Recipe card ───────────────────────────────────────────────────────────────
class _RecipeCard extends StatelessWidget {
  final dynamic recipe;
  final VoidCallback onTap;
  const _RecipeCard({required this.recipe, required this.onTap});

  static const _teal = Color(BrandHex.staff);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFe2e8f0)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: _teal.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.menu_book_outlined, color: _teal, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(recipe['title'] ?? 'Recipe',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(BrandHex.staffDark))),
              if (recipe['description'] != null)
                Text(recipe['description'],
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748b)),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: _teal.withOpacity(0.08), borderRadius: BorderRadius.circular(20)),
              child: Text('${recipe['calories'] ?? 0} kcal',
                  style: const TextStyle(fontSize: 10, color: _teal, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            _MacroChip('PRO', recipe['protein'], Colors.red),
            const SizedBox(width: 6),
            _MacroChip('CARB', recipe['carbs'], Colors.blue),
            const SizedBox(width: 6),
            _MacroChip('FAT', recipe['fat'], Colors.amber),
            const Spacer(),
            const Row(children: [
              Text('View details', style: TextStyle(fontSize: 11, color: Color(BrandHex.staff), fontWeight: FontWeight.w700)),
              SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16, color: Color(BrandHex.staff)),
            ]),
          ]),
        ]),
      ),
    );
  }
}

class _MacroChip extends StatelessWidget {
  final String label;
  final dynamic value;
  final Color color;
  const _MacroChip(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(6)),
    child: Text('$label: ${value ?? 0}g',
        style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w800)),
  );
}

// ── Detail bottom sheet ───────────────────────────────────────────────────────
class _RecipeDetailSheet extends StatelessWidget {
  final dynamic recipe;
  const _RecipeDetailSheet({required this.recipe});

  static const _teal = Color(BrandHex.staff);

  @override
  Widget build(BuildContext context) {
    final ingredients = (recipe['ingredients'] as List?) ?? [];
    final steps = (recipe['steps'] as List?) ?? [];
    final videoUrl = recipe['videoUrl'];

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAF5),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(children: [
        // Handle
        Container(width: 36, height: 4, margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2))),
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(children: [
            Expanded(child: Text(recipe['title'] ?? 'Recipe',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(BrandHex.staffDark)))),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b)),
            ),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Macro summary
              Row(children: [
                _MacroBig('${recipe['calories'] ?? 0}', 'kcal', Colors.orange),
                const SizedBox(width: 8),
                _MacroBig('${recipe['protein'] ?? 0}g', 'Protein', Colors.red),
                const SizedBox(width: 8),
                _MacroBig('${recipe['carbs'] ?? 0}g', 'Carbs', Colors.blue),
                const SizedBox(width: 8),
                _MacroBig('${recipe['fat'] ?? 0}g', 'Fat', Colors.amber),
              ]),
              const SizedBox(height: 16),
              // Description
              if (recipe['description'] != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _teal.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _teal.withOpacity(0.15)),
                  ),
                  child: Text(recipe['description'],
                      style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5)),
                ),
                const SizedBox(height: 16),
              ],
              // Video
              if (videoUrl != null && videoUrl.toString().isNotEmpty) ...[
                _SectionTitle('Video Guide'),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _launchUrl(videoUrl.toString()),
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                    ),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: _teal.withOpacity(0.1), shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow_rounded, color: _teal, size: 18),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('Watch preparation video',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                      const Icon(Icons.open_in_new_rounded, size: 16, color: Color(0xFF94a3b8)),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Ingredients
              if (ingredients.isNotEmpty) ...[
                _SectionTitle('Ingredients'),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFe2e8f0)),
                  ),
                  child: Column(children: ingredients.asMap().entries.map<Widget>((e) {
                    final ing = e.value;
                    final last = e.key == ingredients.length - 1;
                    return Column(children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(ing['name'] ?? '-',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155))),
                        Text(ing['amount'] ?? '',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF94a3b8), fontWeight: FontWeight.w500)),
                      ]),
                      if (!last) const Divider(height: 14, color: Color(0xFFf1f5f9)),
                    ]);
                  }).toList()),
                ),
                const SizedBox(height: 16),
              ],
              // Steps
              if (steps.isNotEmpty) ...[
                _SectionTitle('Cooking Steps'),
                const SizedBox(height: 10),
                ...steps.asMap().entries.map<Widget>((e) {
                  final step = e.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 26, height: 26,
                        decoration: const BoxDecoration(color: _teal, shape: BoxShape.circle),
                        child: Center(child: Text('${e.key + 1}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(step['description'] ?? step.toString(),
                          style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5))),
                    ]),
                  );
                }),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
          color: Color(0xFF94a3b8), letterSpacing: 1));
}

class _MacroBig extends StatelessWidget {
  final String value, label;
  final Color color;
  const _MacroBig(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(14)),
    child: Column(children: [
      Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(fontSize: 9, color: color.withOpacity(0.7), fontWeight: FontWeight.w700)),
    ]),
  ));
}
