import 'package:flutter/material.dart';
import 'package:open_nutritracker/core/data/repository/fridge_repository.dart';

/// Service Layer / Controller pour la gestion du cycle de vie complet des stocks du réfrigérateur.
/// Il sert d'abstraction au Repository, exposant uniquement les méthodes métiers nécessaires aux vues UI.
class FridgeService {
  final FridgeRepository _repository;

  // Injection de dépendances : On reçoit le repository configuré.
  FridgeService(this._repository); 

  /// Enregistre une consommation partielle et gère la validation complète du cycle métier.
  /// @param itemId L'ID de l'article concerné.
  /// @param fractionValue La valeur fractionnelle consommée (ex: 0.25 pour 1/4).
  /// @return true si la transaction est réussie, false sinon.
  Future<bool> recordPartialConsumption(String itemId, double fractionValue): async {
    // Validation préliminaire avant d'appeler le repository pour éviter des appels inutiles.
    if (fractionValue <= 0.0 || fractionValue > 1.0) {
      print("ERREUR SERVICE: La valeur de consommation doit être strictement comprise entre 0 et 1.");
      return false;
    }

    // Appel au repository pour la gestion atomique des stocks et logs.
    final success = await _repository.logPartialConsumption(itemId, fractionValue);
    
    if (success) {
        // Ici pourrait être déclenchée une notification globale ou une mise à jour de l'état global du panier/repas.
        print("SERVICE: Transaction de consommation partielle terminée avec succès.");
    } else {
        print("SERVICE: Échec de la transaction après appel au repository.");
    }
    return success;
  }

  // TODO: Ajouter une méthode pour 'syncFridgeFromInventory(List<FridgeItem> items)' si l'inventaire doit être synchronisé.
}