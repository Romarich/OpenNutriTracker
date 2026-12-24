import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';

class DeleteIntakeUsecase {
  final IntakeRepository _intakeRepository;

  /// Fork-only: puts what the entry took back in the household stock.
  final PantryDiaryLink? _stock;

  DeleteIntakeUsecase(this._intakeRepository, {PantryDiaryLink? stock})
    : _stock = stock;

  Future<void> deleteIntake(IntakeEntity intakeEntity) async {
    await _intakeRepository.deleteIntake(intakeEntity);
    await _stock?.onDeleted(intakeEntity);
  }
}
