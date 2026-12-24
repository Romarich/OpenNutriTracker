import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';

class AddIntakeUsecase {
  final IntakeRepository _intakeRepository;

  /// Fork-only: takes what is logged off the household stock.
  final PantryDiaryLink? _stock;

  AddIntakeUsecase(this._intakeRepository, {PantryDiaryLink? stock})
    : _stock = stock;

  Future<void> addIntake(IntakeEntity intakeEntity) async {
    await _intakeRepository.addIntake(intakeEntity);
    await _stock?.onAdded(intakeEntity);
  }
}
