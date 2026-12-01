import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/studio_commands.dart';

typedef LocalText = Map<String, String>;
String localText(dynamic value, String language) => value is Map
    ? (value[language] ?? value['en'] ?? '').toString()
    : value.toString();

class GuideArticle {
  GuideArticle(
    this.id,
    this.title,
    this.titleEn,
    this.ru,
    this.en,
    this.keywords,
    this.related,
  );
  final String id, title, titleEn, ru, en;
  final List<String> keywords, related;
  String name(String language) => language == 'en' ? titleEn : title;
  String body(String language) =>
      StudioCommands.expand(language == 'en' ? en : ru);
  int searchScore(String query, String language) {
    final words = query
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    final heading = '$title $titleEn'.toLowerCase();
    final tags = keywords.join(' ').toLowerCase();
    final text = '$heading $tags ${body(language)}'.toLowerCase();
    var score = 0;
    for (final word in words) {
      if (!text.contains(word)) return -1;
      score += heading.contains(word)
          ? 5
          : tags.contains(word)
          ? 3
          : 1;
    }
    return score;
  }
}

class LessonStep {
  LessonStep(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get condition => data['condition'] as String;
  String get target => data['target'] as String? ?? 'workspace';
  String title(String lang) => localText(data['title'], lang);
  String body(String lang) =>
      StudioCommands.expand(localText(data['body'], lang));
}

class GuideLesson {
  GuideLesson(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  int get version => data['version'] as int;
  int get minutes => data['minutes'] as int;
  bool get seed => data['seed'] == true;
  String get topic => data['topic'] as String;
  String get workspace => data['workspace'] as String? ?? 'editor';
  String title(String lang) => localText(data['title'], lang);
  late final steps = (data['steps'] as List)
      .map((e) => LessonStep(Map<String, dynamic>.from(e)))
      .toList();
}

class LearningCatalog {
  LearningCatalog(this.articles, this.lessons);
  final List<GuideArticle> articles;
  final List<GuideLesson> lessons;
  static Future<LearningCatalog> load([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    final manifest =
        jsonDecode(await assets.loadString('assets/guide/catalog.json')) as Map;
    final articles = await Future.wait(
      (manifest['articles'] as List).map(
        (a) async => GuideArticle(
          a['id'],
          a['title'],
          a['titleEn'],
          await assets.loadString('assets/guide/ru/${a['id']}.md'),
          await assets.loadString('assets/guide/en/${a['id']}.md'),
          List<String>.from(a['keywords']),
          List<String>.from(a['related']),
        ),
      ),
    );
    final lessons = (jsonDecode(
      await assets.loadString('assets/guide/lessons.json'),
    ) as List).map((e) => GuideLesson(Map<String, dynamic>.from(e))).toList();
    return LearningCatalog(articles, lessons);
  }
}

final learningCatalogProvider = FutureProvider((ref) => LearningCatalog.load());
