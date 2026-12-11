import 'package:flutter/widgets.dart';
import '../../design/locl_colors.dart';
import '../../models/place.dart';

/// Eine Person (Freund oder Creator).
class LoclPerson {
  const LoclPerson({
    required this.id,
    required this.name,
    required this.color,
    this.handle,
    this.avatarUrl,
    this.bio,
    this.followers = 0,
    this.isCreator = false,
  });

  final String id;
  final String name;
  final Color color;
  final String? handle;
  final String? avatarUrl;
  final String? bio;
  final int followers;
  final bool isCreator;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.first.characters.first.toUpperCase();
  }

  String get firstName => name.split(' ').first;
}

/// Was ein Freund zu einem Spot sagt.
class FriendNote {
  const FriendNote({required this.friend, this.quote, this.visits = 1});
  final LoclPerson friend;
  final String? quote;
  final int visits;

  String get headline => visits > 1
      ? '${friend.firstName} war $visits× hier'
      : '${friend.firstName} war hier';
}

class LoclSpot {
  const LoclSpot({
    required this.id,
    required this.name,
    required this.category,
    required this.area,
    required this.mood,
    required this.moodWord,
    this.distanceKm,
    this.rating,
    this.ratingCount,
    this.openText,
    this.imageUrl,
    this.lat,
    this.lng,
    this.friendNotes = const [],
    this.likes = 0,
    this.place,
  });

  final String id;
  final String name;
  final String category;
  final String area;
  final LoclMood mood;
  final String moodWord;
  final double? distanceKm;
  final double? rating;
  final int? ratingCount;
  final String? openText;
  final String? imageUrl;
  final double? lat;
  final double? lng;
  final List<FriendNote> friendNotes;
  final int likes;
  final Place? place;

  String get distanceText {
    final d = distanceKm;
    if (d == null) return '';
    if (d < 1) return '${(d * 1000).round()} m';
    return '${d.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  String get meta =>
      [category, area, distanceText].where((e) => e.isNotEmpty).join(' · ');

  String get ratingText =>
      rating == null ? '' : rating!.toStringAsFixed(1).replaceAll('.', ',');

  String? get friendLine {
    if (friendNotes.isEmpty) return null;
    if (friendNotes.length == 1) return friendNotes.first.headline;
    final names = friendNotes.take(2).map((n) => n.friend.firstName).join(' und ');
    return friendNotes.length > 2
        ? '$names und ${friendNotes.length - 2} weitere waren hier'
        : '$names waren hier';
  }

  /// Ordnet eine Kategorie aus der Datenbank einer Stimmung zu.
  static (LoclMood, String) moodFor(String category) {
    final c = category.toLowerCase();
    bool has(List<String> words) => words.any(c.contains);
    if (has(['café', 'cafe', 'kaffee', 'coffee', 'bäcker', 'baecker', 'frühstück', 'brunch'])) {
      return (LoclMood.coffee, 'Kaffee');
    }
    if (has(['bar', 'club', 'cocktail', 'wein', 'bier', 'pub', 'nacht'])) {
      return (LoclMood.evening, 'Drinks');
    }
    if (has(['park', 'garten', 'natur', 'see', 'markt', 'flohmarkt'])) {
      return (LoclMood.nature, 'Draußen');
    }
    if (has(['sport', 'fitness', 'yoga', 'lauf', 'kletter', 'bad', 'schwimm'])) {
      return (LoclMood.sport, 'Sport');
    }
    return (LoclMood.food, 'Essen');
  }

  factory LoclSpot.fromPlace(Place p) {
    final (mood, word) = moodFor('${p.category} ${p.kind ?? ''}');
    final area = (p.address ?? '').split(',').length > 1
        ? (p.address!.split(',')[1].replaceAll(RegExp(r'\d'), '').trim())
        : '';
    return LoclSpot(
      id: p.id,
      name: p.name,
      category: p.category,
      area: area,
      mood: mood,
      moodWord: word,
      distanceKm: p.distanceKm,
      rating: p.rating > 0 ? p.rating : null,
      ratingCount: p.ratingCount > 0 ? p.ratingCount : null,
      openText: p.shortStatus.isNotEmpty ? p.shortStatus : null,
      imageUrl: p.imageUrl.startsWith('http') ? p.imageUrl : null,
      lat: p.lat,
      lng: p.lng,
      likes: p.favoritesCount,
      place: p,
    );
  }

  LoclSpot withFriendNotes(List<FriendNote> notes) => LoclSpot(
        id: id, name: name, category: category, area: area, mood: mood,
        moodWord: moodWord, distanceKm: distanceKm, rating: rating,
        ratingCount: ratingCount, openText: openText, imageUrl: imageUrl,
        lat: lat, lng: lng, friendNotes: notes, likes: likes, place: place,
      );
}

/// Eine Liste: eigene Liste, Creator-Liste oder KI-Plan.
class LoclList {
  const LoclList({
    required this.id,
    required this.title,
    required this.owner,
    required this.color,
    required this.spotIds,
    this.description,
    this.notes = const {},
    this.groupId,
    this.mine = false,
  });

  final String id;
  final String title;
  final LoclPerson owner;
  final Color color;
  final List<String> spotIds;
  final String? description;
  final Map<String, String> notes;
  final String? groupId;
  final bool mine;

  String get subtitle => '${spotIds.length} Spots · ${mine ? 'von dir' : owner.name}';
}

class ChatMessage {
  const ChatMessage({required this.author, required this.text, this.mine = false});
  final LoclPerson author;
  final String text;
  final bool mine;
}

class LoclGroup {
  const LoclGroup({
    required this.id,
    required this.name,
    required this.color,
    required this.memberCount,
    required this.about,
    this.listId,
  });
  final String id;
  final String name;
  final Color color;
  final int memberCount;
  final String about;
  final String? listId;

  String get shortName => name.length <= 11 ? name : '${name.substring(0, 10)}…';
}

class LoclMeetup {
  const LoclMeetup({
    required this.id,
    required this.title,
    required this.groupId,
    required this.start,
    required this.spotId,
    required this.attendees,
    required this.note,
    this.messages = const [],
  });
  final String id;
  final String title;
  final String groupId;
  final DateTime start;
  final String spotId;
  final List<LoclPerson> attendees;
  final String note;
  final List<ChatMessage> messages;

  static const _days = ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'];
  static const _daysLong = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
  String get dayShort => _days[start.weekday - 1];
  String get dayLong => _daysLong[start.weekday - 1];
  String get timeText => '${start.hour}${start.minute == 0 ? '' : ':${start.minute.toString().padLeft(2, '0')}'} Uhr';
}

class TripStop {
  const TripStop({required this.time, required this.kind, required this.title, this.note = '', this.spotId, required this.mood});
  final String time;
  final String kind;
  final String title;
  final String note;
  final String? spotId;
  final LoclMood mood;
}

class TripPlan {
  const TripPlan({required this.title, required this.prompt, required this.stops});
  final String title;
  final String prompt;
  final List<TripStop> stops;
}
