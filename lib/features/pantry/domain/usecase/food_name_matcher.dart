import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Decides whether a stocked food and a recipe ingredient are "the same
/// thing".
///
/// The same product can come from Open Food Facts, the Supabase backend or
/// a custom meal, each with its own id, so an exact id is only the first
/// test. After it, names are compared loosely: lower case, accents and
/// punctuation dropped, and one name's words all found in the other's
/// ("lait" matches "Lait demi-écrémé Lactel"), except when the extra words
/// turn it into another food ("Lait de coco"), see [quality].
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

  /// Words that join a food to what qualifies it ("lait *de* coco").
  static const _linkWords = {'de', 'du', 'des', 'd'};

  /// Complements that say where a food comes from rather than what it is:
  /// "Farine de blé" is still flour, "Œufs de poules élevées en plein air"
  /// still eggs. Singular forms, as [tokens] gives them.
  static const _neutralComplements = {
    'ble', 'froment', 'canne', 'baratte', 'ferme', 'campagne', 'pays', //
    'saison', 'qualite', 'france', 'belgique', 'vache', 'chevre', 'brebi', //
    'poule', 'eleve', 'elevee', 'plein', 'air', 'sol', 'cage', 'bio', //
    'montagne', 'terroir', 'production', 'locale', 'local', //
  };

  /// The tokens before the first link word ("lait" in "lait de coco"), and
  /// those after it.
  (Set<String>, Set<String>) _headAndComplement(String? name) {
    final words = normalize(name).split(' ');
    final at = words.indexWhere(_linkWords.contains);
    if (at < 0) return (tokens(name), const {});
    return (tokens(words.take(at).join(' ')), tokens(words.skip(at).join(' ')));
  }

  bool sameFood(
    MealEntity? stockedMeal,
    String stockedName,
    MealEntity ingredient,
  ) => quality(stockedMeal, stockedName, ingredient) > 0;

  /// How surely a stocked food is the ingredient: 3 for the same barcode
  /// or id, 2 for the same words, 1 when one name's words are all in the
  /// other's, 0 for no match.
  ///
  /// "Lait" is not "Lait de coco" and "Pomme" is not "Pommes de terre": when
  /// the longer name adds a "de …" to the shorter one's words, it names
  /// another food. "Poulet" still matches "Filet de poulet".
  int quality(
    MealEntity? stockedMeal,
    String stockedName,
    MealEntity ingredient,
  ) {
    final code = ingredient.code;
    if (stockedMeal != null &&
        code != null &&
        code.isNotEmpty &&
        stockedMeal.code == code) {
      return 3;
    }
    final a = tokens(stockedName);
    final b = tokens(ingredient.name);
    if (a.isEmpty || b.isEmpty) return 0;
    if (a.length == b.length && a.containsAll(b)) return 2;
    final aIsSmaller = a.length <= b.length;
    final smaller = aIsSmaller ? a : b;
    final larger = aIsSmaller ? b : a;
    if (!larger.containsAll(smaller)) return 0;
    final (head, complement) = _headAndComplement(
      aIsSmaller ? ingredient.name : stockedName,
    );
    final telling = complement.difference(_neutralComplements);
    if (telling.isNotEmpty && head.containsAll(smaller)) return 0;
    return 1;
  }
}
