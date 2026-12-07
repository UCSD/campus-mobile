import 'package:campus_mobile_experimental/core/models/notices.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notices parse from the API key names', () {
    final notices = noticesModelFromJson(
      '[{"notice-title":"Banner","notice-banner-image":"https://example.com/b.png","notice-banner-link":"https://example.com"}]',
    );

    expect(notices.single.title, 'Banner');
    expect(notices.single.imageUrl, 'https://example.com/b.png');
    expect(notices.single.link, 'https://example.com');
  });

  test('notices survive a json round trip through the cache', () {
    final original = [
      NoticesModel(title: 'Banner', imageUrl: 'https://example.com/b.png', link: 'https://example.com'),
      NoticesModel(title: 'Second', imageUrl: 'https://example.com/c.png', link: ''),
    ];

    final restored = noticesModelFromJson(noticesModelToJson(original));

    expect(restored.map((n) => n.title), ['Banner', 'Second']);
    expect(restored.map((n) => n.imageUrl), ['https://example.com/b.png', 'https://example.com/c.png']);
    expect(restored.map((n) => n.link), ['https://example.com', '']);
  });

  test('an empty list round trips as an empty list', () {
    expect(noticesModelFromJson(noticesModelToJson([])), isEmpty);
  });
}
