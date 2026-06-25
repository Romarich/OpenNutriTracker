import 'package:flutter/foundation.dart';
import 'package:open_nutri_tracker/core/data/dbo/fridge_item.dart';
import 'package:open_nutri_tracker/core/data/repository/fridge_repository.dart';

/// Service layer responsible for the business logic of fridge management.
class FridgeService {
  final FridgeRepository _repository;

  FridgeService(this._repository);

  /// Initialise le service en s'assurant que toutes les dépendances sont prêtes.
  Future<void> initialize() async {
    await _repository.initialize();
  }

  /// Détermine la quantité consommée à partir d'une chaîne de caractères utilisateur.
  /// Gère des formats comme "1/4", "1/3", "0.5 pot", ou juste un nombre simple.
  /// Retourne une quantité en double (ex: 0.25).
  static double parseConsumptionAmount(String input) {
    // Nettoyer l'input pour ne garder que les chiffres et le séparateur de fraction.
    String cleanInput = input.toLowerCase().replaceAll('[^0-9/.]', '');

    if (cleanInput.contains('/')) {
      final parts = cleanInput.split('/').map(double.parse).toList();
      // Si on a [numérateur, dénominateur], on calcule la fraction.
      if (parts.length >= 2 && !parts.any((p) => p == 0.0)) {
        return parts[0] / parts[1]; // ex: 1/4 -> 0.25
      }
    }

    // Si ce n'est pas une fraction, on assume que c'est un nombre décimal simple ou qu'il faut le traiter comme tel (ex: "0.5" ou juste "1").
    try {
      return double.parse(cleanInput);
    } catch (e) {
      if (kDebugMode) {
        print('Impossible de parser la quantité "${input}" : $e');
      }
      // En cas d'échec total, on considère une consommation minimale ou on lève l'erreur.
      throw ArgumentError("Format de quantité invalide: $input");
    }
  }

  /// Gère le processus complet de signalement de repas : enregistrement du log ET mise à jour de l'inventaire.
  /// @param itemId L'ID de l'article consommé.
  /// @param inputQuantité La description textuelle donnée par l'utilisateur ("1/4 pot", "0.5").
  /// @param dateLaDate La date actuelle de la consommation.
  /// @return True si le processus est réussi, False sinon.
  Future<bool> logMealConsumption(String itemId, String inputQuantité, DateTime dateLaDate) async {
    try {
      // 1. Calculer l'amount réel (ex: "1/4 pot" -> 0.25)
      final double consumedAmount = FridgeService.parseConsumptionAmount(inputQuantité);

      if (consumedAmount <= 0) {
        print("Erreur : La quantité consommée doit être positive.");
        return false;
      }

      // 2. Récupérer l'état actuel de l'inventaire pour validation et mise à jour.
      final inventory = await _repository.getInventoryItems();
      final itemToUpdate = inventory.firstWhere(
        (item) => item.id == itemId,
        orElseThrow: () => Exception("Article avec ID $itemId introuvable dans l'inventaire."),
      );

      // 3. Logique métier : Vérification de la disponibilité avant toute action.
      if (itemToUpdate.quantityAvailable < consumedAmount) {
        print("Erreur : Impossible d'enregistrer, seulement ${itemToUpdate.quantityAvailable.toStringAsFixed(2)} disponible, mais vous avez consommé au moins $consumedAmount.");
        // On enregistre quand même le log pour traçabilité, mais on n'update pas l'inventaire.
        await _repository.recordConsumption(itemId, consumedAmount, dateLaDate); 
        return false;
      }

      // 4. Transaction : Consommation possible. Exécution atomique (conceptuellement).
      try {
        // Log la consommation AVANT de modifier l'inventaire pour garder une piste d'audit complète.
        await _repository.recordConsumption(itemId, consumedAmount, dateLaDate);

        // Calculer le nouvel état.
        final newQuantity = itemToUpdate.quantityAvailable - consumedAmount;
        final updatedItem = itemToUpdate.copyWith(quantityAvailable: newQuantity);

        // Mise à jour de l'inventaire.
        await _repository.updateInventoryItem(updatedItem);

        print("✅ Succès : Consommation enregistrée pour ${itemToUpdate.name}. Nouveau stock: ${newQuantity.toStringAsFixed(2)}.");
        return true;
      } catch (e) {
        // Si la mise à jour de l'inventaire échoue, il est crucial que le log ne soit pas enregistré.
        // Ici, dans un vrai système, on devrait annuler l'opération précédente.
        print("❌ Échec critique lors de la mise à jour transactionnelle: $e");
        return false;
      }

    } catch (e) {
      print("Erreur Fatale du Service : ${e.toString()}");
      return false;
    }
  }
}