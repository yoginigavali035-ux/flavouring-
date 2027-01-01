import '../services/terminology_service.dart';

extension TerminologyString on String {
  String get t {
    final terminology = TerminologyService.getTerminologySync();
    if (terminology.isEmpty) return this;
    
    String result = this;
    
    // Direct exact match
    if (terminology.containsKey(this)) {
      return terminology[this]!;
    }
    
    // Lowercase match
    final lowerKey = this.toLowerCase();
    if (terminology.containsKey(lowerKey)) {
      return _applyCase(this, terminology[lowerKey]!);
    }
    
    // Word boundary regex replacements
    final entries = terminology.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
      
    for (final entry in entries) {
      final key = entry.key;
      final value = entry.value;
      if (key.trim().isEmpty || value.trim().isEmpty) continue;
      
      final escapedKey = RegExp.escape(key);
      final pattern = RegExp(r'\b' + escapedKey + r'\b', caseSensitive: false);
      
      result = result.replaceAllMapped(pattern, (match) {
        return _applyCase(match.group(0) ?? '', value);
      });
    }
    
    return result;
  }

  String _applyCase(String source, String replacement) {
    if (source.isEmpty) return replacement;
    if (source == source.toUpperCase()) return replacement.toUpperCase();
    if (source == source.toLowerCase()) return replacement.toLowerCase();
    if (source[0] == source[0].toUpperCase()) {
      if (replacement.isEmpty) return replacement;
      return replacement[0].toUpperCase() + replacement.substring(1);
    }
    return replacement;
  }
}
