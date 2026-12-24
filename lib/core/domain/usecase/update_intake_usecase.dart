import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_diary_link.dart';

class UpdateIntakeUsecase {
  final IntakeRepository _intakeRepository;

  /// Fork-only: corrects what the entry took from the household stock.
  final PantryDiaryLink? _stock;

  UpdateIntakeUsecase(this._intakeRepository, {PantryDiaryLink? stock})
    : _stock = stock;

  Future<IntakeEntity?> updateIntake(
    String intakeId,
    Map<String, dynamic> intakeFields,
  ) async {
    final before = await _intakeRepository.getIntakeById(intakeId);
    final updated = await _intakeRepository.updateIntake(
      intakeId,
      intakeFields,
    );
    if (updated != null && updated.amount != before?.amount) {
      await _stock?.onAmountChanged(updated);
    }
    return updated;
  }
}
