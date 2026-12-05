import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('newsModelFromJson tolerates a payload without an items key', () {
    final model = newsModelFromJson('{}');

    expect(model.items, isEmpty);
    expect(newsModelFromJson(newsModelToJson(model)).items, isEmpty);
  });

  test('newsModelFromJson trims description whitespace', () {
    final model = newsModelFromJson('''
    {
      "items": [
        {
          "date": "2026-12-01T00:00:00.000Z",
          "title": "Story",
          "description": "  Body copy.  ",
          "link": "https://example.com/article",
          "image": "https://example.com/article.jpg"
        }
      ]
    }
    ''');

    expect(model.items.single.title, 'Story');
    expect(model.items.single.description, 'Body copy.');
  });
}
