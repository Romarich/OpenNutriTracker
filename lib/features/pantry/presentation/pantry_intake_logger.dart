import 'package:flutter/widgets.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';

/// Logs a food to the diary on [day] through the same path the meal-detail
/// screen uses (intake + tracked-day totals under the day lock), then
/// refreshes Home and Diary.
Future<void> logPantryIntake(
  BuildContext context,
  MealEntity meal,
  double amountG,
  IntakeTypeEntity type,
  DateTime day,
) async {
  final bloc = locator<MealDetailBloc>();
  try {
    final unit = MealEntity.liquidUnits.contains(meal.mealUnit?.toLowerCase())
        ? 'ml'
        : 'g';
    await bloc.addIntake(
      context,
      unit,
      amountG.toStringAsFixed(1),
      type,
      meal,
      day,
    );
  } finally {
    await bloc.close();
  }
  locator<HomeBloc>().add(const LoadItemsEvent());
  locator<DiaryBloc>().add(const LoadDiaryYearEvent());
  locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
}
