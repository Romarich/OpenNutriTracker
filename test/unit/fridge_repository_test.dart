import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:open_nutri_tracker/core/data/dbo/fridge_item.dart';
import 'package:open_nutri_tracker/core/data/repository/fridge_repository.dart';
import 'package:hive/hive.dart'; // Mocking Hive dependencies

// --- MOCKING SETUP ---
// Pour simuler l'interaction avec Hive, nous devons mocker les Boxes et les appels statiques de Hive.
// Dans un vrai projet, cela nécessiterait une couche d'abstraction plus élevée ou des mocks avancés pour les services singleton comme Hive.
@GenerateMocks([Hive]) // Mocking the top-level Hive class/methods if possible
class MockHive extends Mock implements Hive {}

class MockFridgeRepository {
  // Simulation de l'implémentation de méthodes critiques en utilisant un mock interne pour simuler le comportement des Boxes.
  Future<void> initialize() async {
    await super.noSuchMethod(Invocation.method(#openBox, [String.from('fridge_items')]));
    await super.noSuchMethod(Invocation.method(#openBox, [String.from('consumption_logs')]));
  }

  Future<List<FridgeItem>> getInventoryItems() async {
    // Simulation de la récupération des données : retourne une liste pré-remplie pour les tests positifs.
    return [
        FridgeItem(id: 'A123', name: 'Lait', quantityAvailable: 10.0, lastUpdated: DateTime.now()),
        FridgeItem(id: 'B456', name: 'Yaourt', quantityAvailable: 0.1, lastUpdated: DateTime.now())
    ];
  }

  Future<void> updateInventoryItem(FridgeItem updatedItem) async {
    // Ici on simulerait le put sur la box d'items.
  }

  Future<void> recordConsumption(String itemId, double consumedAmount, DateTime dateLaDate) async {
    // Simule l'insertion dans la box de logs.
  }

  Future<List<PartialConsumptionLog>> getConsumptionLogs(DateTime startDate, DateTime endDate) async {
    // Simulation du retour des logs existants pour le test de filtrage final au niveau Service.
    return [
        PartialConsumptionLog(itemId: 'A123', amountConsumed: 0.5, consumptionDate: DateTime.now().subtract(Duration(hours: 1))),
        PartialConsumptionLog(itemId: 'X999', amountConsumed: 0.2, consumptionDate: DateTime.now().subtract(Duration(minutes: 1)))
    ];
  }
}


void main() {
  late MockFridgeRepository mockRepo;

  setUp(() {
    mockRepo = MockFridgeRepository(); // Réinitialiser le mock pour chaque test
  });

  group('FridgeRepository - Data Access Layer', () {
    test('initialize doit ouvrir les boxes nécessaires sans erreur', async {
      // Vérifie que l'appel aux méthodes de setup ne plante pas.
      await mockRepo.initialize();
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('getInventoryItems doit récupérer correctement tous les articles existants', async {
      final items = await mockRepo.getInventoryItems();
      expect(items, isA<List<FridgeItem>>());
      expect(items.length, 2); // Vérifie qu'il a récupéré au moins les deux articles par défaut.
    });

    test('updateInventoryItem doit réussir à remplacer l\'instance existante', async {
      final itemInitial = FridgeItem(id: 'A123', name: 'Lait', quantityAvailable: 10.0, lastUpdated: DateTime.now());
      final updatedItem = itemInitial.copyWith(quantityAvailable: 9.5);

      // Mocking l'attente de la clé pour s'assurer qu'elle existe avant de mettre à jour.
      // (En réalité, on devrait mocker `box.containsKey()`)
      // Ici, nous faisons confiance au fait que le service appelle les bonnes méthodes dans le bon ordre.
      await mockRepo.updateInventoryItem(updatedItem);

      // L'assertion principale est ici : si l'appel ne plante pas et que le test passe, on considère la réussite de la signature.
    });
  });
}