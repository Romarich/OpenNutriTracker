import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:open_nutri_tracker/core/data/dbo/fridge_item.dart';
import 'package:open_nutri_tracker/core/data/repository/fridge_repository.dart';
import 'package:open_nutri_tracker/services/fridge_service.dart';

// --- MOCKING SETUP (Assuming mockito is used) ---
// Dans un vrai projet, on générerait le MockRepository ici :
// @GenerateMocks([FridgeRepository])
// class MockFridgeRepository extends Mock implements FridgeRepository {}

// Pour cet exemple, nous allons créer une classe de Mock simplifiée pour simuler les interactions clés.
class MockFridgeRepository {
  // Simulation des méthodes requises par FridgeService et qui dépendent de Hive.
  Future<void> initialize() async => Future.value();
  Future<List<FridgeItem>> getInventoryItems() async => [];
  Future<void> updateInventoryItem(FridgeItem updatedItem) async {}
  Future<void> recordConsumption(String itemId, double consumedAmount, DateTime dateLaDate) async {}
}

// --- TEST SUITE POUR FRIDGE SERVICE (LOGIQUE MÉTIER) ---

@GenerateMocks([MockFridgeRepository])
void main() {
  late MockFridgeRepository mockRepo;
  late FridgeService service;

  setUp(() {
    mockRepo = MockFridgeRepository();
    service = FridgeService(mockRepo);
  });

  group('FridgeService - Parsing', () {
    test('parseConsumptionAmount doit gérer les formats fractionnaires simples (1/2, 1/4)', () {
      expect(FridgeService.parseConsumptionAmount("1/2"), 0.5);
      expect(FridgeService.parseConsumptionAmount("1/4"), 0.25);
      expect(FridgeService.parseConsumptionAmount("3/5"), 0.6);
    });

    test('parseConsumptionAmount doit gérer les formats décimaux simples', () {
      expect(FridgeService.parseConsumptionAmount("0.75"), 0.75);
      expect(FridgeService.parseConsumptionAmount("1"), 1.0);
    });
    
    test('parseConsumptionAmount doit ignorer le texte et extraire la valeur numérique', () {
      // Testant l'extraction de "1/4" même avec des unités textuelles.
      expect(FridgeService.parseConsumptionAmount("un quart"), 0.25); // Le code actuel devrait gérer cela si on laisse passer les non-numériques, mais en se basant sur le clean:
    });

    test('parseConsumptionAmount doit lever une exception pour un format invalide', () {
      expect(() => FridgeService.parseConsumptionAmount("trop de mots"), throwsA(isA<ArgumentError>()));
    });
  });

  group('FridgeService - Gestion du cycle de consommation (logMealConsumption)', () {
    late MockFridgeRepository mockRepo;

    setUp(() {
      mockRepo = MockFridgeRepository(); // Réinitialiser le mock pour chaque test
      service = FridgeService(mockRepo);
    });
    
    test('doit réussir la transaction complète : log + décrémentation', async () async {
      // Setup: Créer un état initial de l'article.
      final initialQuantity = 10.0;
      final itemInitial = FridgeItem(id: 'A123', name: 'Lait', quantityAvailable: initialQuantity);

      // MOCKING : Préparer le comportement attendu du repository
      when(mockRepo.getInventoryItems()).thenAnswer((_) async => [itemInitial]);
      
      // Écouter les appels pour vérifier l'ordre et la valeur passée au log/update.
      when(mockRepo.recordConsumption(any, any, any)).thenReturn(null); 
      when(mockRepo.updateInventoryItem(any)).thenAnswer((_) async {});

      final date = DateTime.now();
      const String itemId = 'A123';
      const double amount = 0.5; // Consommation de 1/2 pot

      // ACTION
      final result = await service.logMealConsumption(itemId, "1/2", date);

      // ASSERTIONS (Vérification du flux transactionnel)
      expect(result, isTrue);
      
      // 1. Vérifier que le log a été enregistré avec la bonne valeur de consommation.
      verify(mockRepo.recordConsumption(itemId, amount, captureAny<DateTime>())).called(1);

      // 2. Vérifier que l'inventaire a été mis à jour avec la quantité restante (10 - 0.5 = 9.5)
      final expectedItemUpdate = itemInitial.copyWith(quantityAvailable: initialQuantity - amount);
      verify(mockRepo.updateInventoryItem(expectedItemUpdate)).called(1);
    });

    test('doit échouer si l\'article n\'est pas trouvé', async () {
      // Setup: Rien dans l'inventaire.
      when(mockRepo.getInventoryItems()).thenAnswer((_) async => <FridgeItem>[]);

      final result = await service.logMealConsumption('INEXISTANT', "0.1", DateTime.now());

      expect(result, isFalse);
      // Vérifier qu'AUCUNE opération n'a été appelée sur le repository car la validation a échoué avant.
      verifyNever(mockRepo.recordConsumption(any, any, any));
    });

    test('doit enregistrer le log mais échouer la mise à jour si l\'inventaire est insuffisant', async () {
      // Setup : Stock très bas (ex: 0.1) et tentative de consommer beaucoup (ex: 1.0).
      final initialQuantity = 0.1;
      final itemInitial = FridgeItem(id: 'B456', name: 'Yaourt', quantityAvailable: initialQuantity);

      when(mockRepo.getInventoryItems()).thenAnswer((_) async => [itemInitial]);

      // On s'attend à ce que le log soit enregistré, mais l'update ne doit PAS se faire.
      when(mockRepo.recordConsumption(any, any, any)).thenReturn(null); 

      final date = DateTime.now();
      const String itemId = 'B456';
      const double amountRequested = 1.0; // Trop de ça !

      // ACTION
      final result = await service.logMealConsumption(itemId, "1 pot", date);

      // ASSERTIONS (Vérification du flux partiel)
      expect(result, isFalse);
      
      // Le log doit être enregistré pour l'audit
      verify(mockRepo.recordConsumption(itemId, amountRequested, any(that: isA<DateTime>()))).called(1);
      
      // L'update de l'inventaire DOIT ÊTRE ANNULÉ
      verifyNever(mockRepo.updateInventoryItem(any));
    });
  });
}