import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Decides whether a stocked food and a recipe ingredient are "the same
/// thing".
///
/// The same product can come from Open Food Facts, the Supabase backend or
/// a custom meal, each with its own id, so an exact id is only the first
/// test. After it, names are compared loosely: lower case, accents and
/// punctuation dropped, and one name's words all found in the other's
/// ("lait" matches "Lait demi-écrémé Lactel"). It errs on the side of
/// matching: a false "you have it" costs a glance, a false "missing" puts
/// something on the shopping list the user already owns.
class FoodNameMatcher {
  const FoodNameMatcher();

  static const _accents = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
    'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', //
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o', //
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', //
    'œ': 'oe', 'æ': 'ae', 'ß': 'ss',
  };

  /// Words too common to say anything on their own.
  static const _stopWords = {
    'de', 'du', 'des', 'la', 'le', 'les', 'l', 'd', 'au', 'aux', 'et', //
    'a', 'en', 'with', 'and', 'of', 'the', 'raw', 'cru', 'crue', //
  };

  String normalize(String? name) {
    if (name == null) return '';
    final lower = name.toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_accents[char] ?? char);
    }
    return buffer.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  Set<String> tokens(String? name) => normalize(name)
      .split(' ')
      .where((t) => t.length > 1 && !_stopWords.contains(t))
      .map(_singular)
      .toSet();

  // Plural "s"/"x" is enough for the French and English names in practice
  // ("tomates", "oeufs", "choux"), without a stemmer dependency.
  String _singular(String token) =>
      token.length > 3 && (token.endsWith('s') || token.endsWith('x'))
      ? token.substring(0, token.length - 1)
      : token;

  bool sameFood(
    MealEntity? stockedMeal,
    String stockedName,
    MealEntity ingredient,
  ) {
    final code = ingredient.code;
    if (stockedMeal != null &&
        code != null &&
        code.isNotEmpty &&
        stockedMeal.code == code) {
      return true;
    }
    final a = tokens(stockedName);
    final b = tokens(ingredient.name);
    if (a.isEmpty || b.isEmpty) return false;
    final smaller = a.length <= b.length ? a : b;
    final larger = identical(smaller, a) ? b : a;
    return larger.containsAll(smaller);
  }
}
