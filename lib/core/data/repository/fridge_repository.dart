import 'package:hive/hive.dart';
import 'package:open_nutri_tracker/core/data/dbo/fridge_item.dart';
import 'package:open_nutri_tracker/core/data/dbo/partial_consumption_log.dart';

/// Repository layer for managing Fridge data via Hive.
/// This abstracts the raw database calls from the business logic.
class FridgeRepository {
  // Noms des boxes Hive supposés, à ajuster si la configuration change.
  static const String _itemBoxName = 'fridge_items';
  static const String _logBoxName = 'consumption_logs';

  /// Initialise le repository en s'assurant que les Boxes sont ouvertes/créées.
  Future<void> initialize() async {
    // Vérifie et ouvre les boxes nécessaires. Ceci est une étape de setup critique.
    await Hive.openBox(_itemBoxName);
    await Hive.openBox(_logBoxName);
  }

  /// Récupère l'état complet du garde-manger (tous les articles).
  Future<List<FridgeItem>> getInventoryItems() async {
    final box = Hive.box(_itemBoxName);
    // On suppose que la clé est l'ID unique de l'article, et on récupère toutes les instances.
    return await box.values.stagedList();
  }

  /// Met à jour l'inventaire après une consommation ou un ajout.
  /// @param updatedItem L'instance FridgeItem entièrement mise à jour (avec quantité réduite).
  Future<void> updateInventoryItem(FridgeItem updatedItem) async {
    final box = Hive.box(_itemBoxName);
    if (!await box.containsKey(updatedItem.id!)) {
      throw Exception("Article avec ID ${updatedItem.id} non trouvé dans l'inventaire.");
    }
    // Overwrite l'instance existante.
    await box.put(updatedItem.id!, updatedItem);
  }

  /// Enregistre une consommation partielle de produit spécifique.
  /// @param itemId L'ID de l'article consommé.
  /// @param consumedAmount La quantité consommée (ex: 0.25, 1/4).
  /// @param dateLaDate La date et heure de la consommation pour le log.
  Future<void> recordConsumption(String itemId, double consumedAmount, DateTime dateLaDate) async {
    final box = Hive.box(_logBoxName);
    final newLogEntry = PartialConsumptionLog(
      itemId: itemId,
      amountConsumed: consumedAmount, // Stocke la quantité numérique (ex: 0.25)
      consumptionDate: dateLaDate,
      // On pourrait ajouter un champ 'source' ici si besoin de savoir d'où vient le log.
    );
    // On utilise une clé composite ou incrémentielle pour l'unicité du log.
    await box.put(DateTime.now().millisecondsSinceEpoch.toString(), newLogEntry);
  }

  /// Récupère tous les logs de consommation dans un intervalle de temps donné.
  Future<List<PartialConsumptionLog>> getConsumptionLogs(DateTime startDate, DateTime endDate) async {
    final box = Hive.box(_logBoxName);
    // Ceci nécessite une implémentation plus robuste (filtrage par range), mais pour l'exportation, on liste tous les logs et on filtre en Dart/Service.
    return await box.values.stagedList(); 
  }
}