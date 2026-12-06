class BaseEmote {
  late String url;
  late String emoticonUnique;
  late double width;
  late double height;
  late final isOfficial = emoticonUnique.startsWith('official_');
  double get aspectRatio => width > 0 && height > 0 ? width / height : 1.0;

  BaseEmote.fromJson(Map<String, dynamic> json) {
    url = (json['url'] as String?) ?? '';
    emoticonUnique = (json['emoticon_unique'] as String?) ?? '';
    width = (json['width'] as num?)?.toDouble() ?? 20.0;
    height = (json['height'] as num?)?.toDouble() ?? width;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    'emoticon_unique': emoticonUnique,
    'width': width,
    'height': height,
  };
}

// class Emote extends BaseEmote {
//   late int count;
//   late String descript;
//   late String emoji;
//   late int emoticonId;
// }

/*
{
  "bulge_display": 1,
  "emoticon_unique": "upower_[{{emote}}]",
  "height": {{height}},
  "in_player_area": 1,
  "is_dynamic": 0, // 0 or 1
  "url": "{{url}}",
  "width": {{width}}
}

{
  "bulge_display": 1,
  "emoticon_unique": "room_{{room_id}}_{{int}}",
  "height": {{height}},
  "in_player_area": 1,
  "is_dynamic": 1,
  "url": "{{url}}",
  "width": {{width}}
}

*/
// class Uemote extends BaseEmote {
//   late int bulgeDisplay;
//   late int inPlayerArea;
//   late int isDynamic;
// }
