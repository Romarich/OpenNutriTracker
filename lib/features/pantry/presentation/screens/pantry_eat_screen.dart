import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/pantry/data/pantry_repository.dart';
import 'package:opennutritracker/features/pantry/presentation/cubit/pantry_cubit.dart';
import 'package:opennutritracker/features/pantry/presentation/pantry_strings.dart';
import 'package:opennutritracker/features/pantry/presentation/widgets/pantry_eat_list.dart';

/// Reached from the add sheet's "From the fridge": pick something in stock,
/// say how much and for which meal, and it is logged on [day] and taken off
/// the stock.
class PantryEatScreen extends StatelessWidget {
  final DateTime day;
  final IntakeTypeEntity? suggestedType;

  /// Overrides for tests; the app uses the defaults.
  final Future<PantryRepository> Function()? openRepository;
  final PantryIntakeLogger? logIntake;

  const PantryEatScreen({
    super.key,
    required this.day,
    this.suggestedType,
    this.openRepository,
    this.logIntake,
  });

  static Route<void> route(DateTime day, {IntakeTypeEntity? suggestedType}) =>
      MaterialPageRoute(
        builder: (_) => PantryEatScreen(day: day, suggestedType: suggestedType),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(PantryStrings.of(context).fromFridge)),
      body: PantryEatList(
        day: day,
        suggestedType: suggestedType,
        openRepository: openRepository,
        logIntake: logIntake,
        onLogged: () => Navigator.of(context).pop(),
      ),
    );
  }
}
