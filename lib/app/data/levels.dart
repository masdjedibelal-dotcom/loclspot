/// Profil-Zahlen und Level-Abzeichen (Belal 14.12.): Freunde · Momente ·
/// Aktivitäten. Jeder hat ein Abzeichen ab Level 1, statt eines Hakens.
class ProfileStats {
  const ProfileStats({this.moments = 0, this.activities = 0, this.visits = 0, this.friends = 0});
  final int moments;
  final int activities;
  /// Besuchte Spots/Check-ins: nicht sichtbar, zählen nur ins Level.
  final int visits;
  final int friends;

  /// Aktivitäten wiegen am meisten (echt mit Leuten unterwegs).
  int get points => activities * 3 + moments * 2 + visits;
  int get level => levelForPoints(points);

  ProfileStats atLeast(ProfileStats o) => ProfileStats(
        moments: moments > o.moments ? moments : o.moments,
        activities: activities > o.activities ? activities : o.activities,
        visits: visits > o.visits ? visits : o.visits,
        friends: friends > o.friends ? friends : o.friends,
      );
}

/// Ab so vielen Punkten gilt das Level (Index 0 = Level 1).
const levelSteps = [0, 5, 12, 25, 45, 70, 100, 140, 200, 300];
const levelNames = [
  'Neu dabei', 'Unterwegs', 'Entdecker', 'Stammgast', 'Viertelkenner',
  'Szenekenner', 'Stadtkenner', 'Insider', 'Local', 'Legende',
];

int levelForPoints(int p) {
  var l = 1;
  for (var i = 0; i < levelSteps.length; i++) {
    if (p >= levelSteps[i]) l = i + 1;
  }
  return l;
}

String levelName(int level) => levelNames[(level - 1).clamp(0, levelNames.length - 1)];

/// Punkte bis zum nächsten Level, null auf dem letzten.
int? pointsToNext(int points) {
  final l = levelForPoints(points);
  return l >= levelSteps.length ? null : levelSteps[l] - points;
}
