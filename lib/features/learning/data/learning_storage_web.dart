import 'package:web/web.dart' as web;

String? readLearningData() =>
    web.window.localStorage.getItem('ostinato.learning.v1');
void writeLearningData(String value) =>
    web.window.localStorage.setItem('ostinato.learning.v1', value);
