import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/features/household_sync/data/household_api.dart';

/// The sharing screens' strings, in French and English. Kept out of
/// `intl_*.arb` for the same reason as `PantryStrings`.
class HouseholdStrings {
  final bool _fr;
  final String _locale;

  const HouseholdStrings._(this._fr, this._locale);

  static HouseholdStrings of(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return HouseholdStrings._(locale.languageCode == 'fr', '$locale');
  }

  String _t(String fr, String en) => _fr ? fr : en;

  String get title => _t('Partage du foyer', 'Household sharing');

  String get intro => _t(
    'Partage le stock, la liste de courses, le programme et les recettes avec un autre téléphone, grâce au serveur installé chez toi.',
    'Share the stock, shopping list, meal plan and recipes with another phone, through the server you installed at home.',
  );
  String get diaryStaysHere => _t(
    'Ton journal, ton poids et ton profil restent sur ce téléphone.',
    'Your diary, weight and profile stay on this phone.',
  );
  String get joinMerges => _t(
    'Ce que tu as déjà ici sera réuni avec ce que contient le foyer.',
    'What you already have here is combined with what the household has.',
  );
  String get yourName => _t('Ton prénom', 'Your first name');
  String get nameNeeded =>
      _t('Indique d’abord ton prénom.', 'Enter your first name first.');
  String get scanInvite => _t('Scanner l’invitation', 'Scan the invitation');
  String get typeInvite =>
      _t('Saisir l’invitation à la main', 'Type the invitation');
  String get serverAddress => _t('Adresse du serveur', 'Server address');
  String get code => _t('Code d’invitation', 'Invitation code');
  String get join => _t('Rejoindre', 'Join');
  String get notAnInvite => _t(
    'Ce QR code n’est pas une invitation.',
    'This QR code is not an invitation.',
  );
  String get badAddress =>
      _t('Cette adresse n’est pas valable.', 'This address is not valid.');

  String get upToDate => _t('À jour', 'Up to date');
  String get syncing => _t('Synchronisation…', 'Syncing…');
  String get syncNow => _t('Synchroniser', 'Sync');
  String get never => _t('Pas encore synchronisé', 'Not synced yet');
  String lastSync(DateTime at) {
    final time = DateFormat.MMMd(_locale).add_Hm().format(at);
    return _t('Dernière synchro : $time', 'Last sync: $time');
  }

  String get members => _t('Dans le foyer', 'In the household');
  String get me => _t('ce téléphone', 'this phone');
  String get membersOffline => _t(
    'La liste s’affiche quand le serveur est joignable.',
    'The list shows when the server can be reached.',
  );
  String get invite => _t('Inviter quelqu’un', 'Invite someone');

  /// [pantry] is the title of the pantry screen, where the icon is.
  String inviteHelp(String pantry) => _t(
    'Sur l’autre téléphone : Profil, $pantry, icône de partage, puis Scanner l’invitation. Le code sert une seule fois, dans les 48 heures.',
    'On the other phone: Profile, $pantry, sharing icon, then Scan the invitation. The code works once, within 48 hours.',
  );
  String get changeAddress =>
      _t('Changer l’adresse du serveur', 'Change the server address');
  String get removeMember => _t('Retirer du foyer', 'Remove from household');
  String removeMemberQuestion(String name) => _t(
    'Retirer $name du foyer ? Son téléphone garde ce qu’il contient mais ne recevra plus rien.',
    'Remove $name from the household? Their phone keeps what it has but stops receiving changes.',
  );
  String get leave => _t('Arrêter le partage', 'Stop sharing');
  String get leaveQuestion => _t(
    'Arrêter le partage sur ce téléphone ? Tout ce qui s’y trouve reste, mais ne sera plus synchronisé. Pour revenir, il faudra une nouvelle invitation.',
    'Stop sharing on this phone? Everything on it stays, but is no longer synced. Coming back takes a new invitation.',
  );
  String get cancel => _t('Annuler', 'Cancel');
  String get close => _t('Fermer', 'Close');
  String get save => _t('Enregistrer', 'Save');

  String massDeletion(int count) => _t(
    '$count éléments partagés ont disparu de ce téléphone. Les supprimer aussi pour tout le foyer ?',
    '$count shared entries are gone from this phone. Delete them for the whole household too?',
  );
  String get restore => _t('Les récupérer', 'Bring them back');
  String get deleteForAll => _t('Supprimer pour tous', 'Delete for everyone');

  String failure(HouseholdFailure failure) => switch (failure) {
    HouseholdFailure.offline => _t(
      'Serveur injoignable. Tes changements sont gardés ici et partiront dès qu’il répondra.',
      'The server can’t be reached. Your changes are kept here and leave as soon as it answers.',
    ),
    HouseholdFailure.insecureAddress => _t(
      'Cette adresse est sur internet : il faut une adresse en https://.',
      'This address is on the internet: it needs to start with https://.',
    ),
    HouseholdFailure.invalidInvite => _t(
      'Cette invitation n’est plus valable. Demandes-en une nouvelle.',
      'This invitation is no longer valid. Ask for a new one.',
    ),
    HouseholdFailure.revoked => _t(
      'Ce téléphone ne fait plus partie du foyer. Arrête le partage ici, puis demande une nouvelle invitation.',
      'This phone is no longer part of the household. Stop sharing here, then ask for a new invitation.',
    ),
    HouseholdFailure.notAHousehold => _t(
      'Il n’y a pas de serveur de foyer à cette adresse.',
      'There is no household server at this address.',
    ),
    HouseholdFailure.server => _t(
      'Le serveur a répondu par une erreur. Nouvel essai bientôt.',
      'The server answered with an error. Trying again soon.',
    ),
  };

  /// While joining there is nothing kept for later yet.
  String joinFailure(HouseholdFailure failure) =>
      failure == HouseholdFailure.offline
      ? _t(
          'Serveur injoignable. Vérifie que ce téléphone est sur le wifi de la maison.',
          'The server can’t be reached. Check that this phone is on your home wifi.',
        )
      : this.failure(failure);
}
