import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:opennutritracker/features/pantry/data/dbo/pantry_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/planned_meal_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/shopping_list_item_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/stock_movement_dbo.dart';
import 'package:opennutritracker/features/pantry/data/dbo/storage_location_dbo.dart';

void main() {
  // Hive.initFlutter() registers these at app start; a DBO on the same id
  // makes HiveRegistrar throw and the app fail to boot.
  test('pantry type ids stay clear of hive_ce_flutter adapters', () {
    final reserved = {ColorAdapter().typeId, const TimeOfDayAdapter().typeId};
    expect(reserved, isNot(contains(PantryItemDBOAdapter().typeId)));
    expect(reserved, isNot(contains(ShoppingListItemDBOAdapter().typeId)));
    expect(reserved, isNot(contains(PlannedMealDBOAdapter().typeId)));
    expect(reserved, isNot(contains(StorageLocationDBOAdapter().typeId)));
    expect(reserved, isNot(contains(StockMovementDBOAdapter().typeId)));
  });
}
