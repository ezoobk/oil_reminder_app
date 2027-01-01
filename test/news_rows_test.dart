import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/models/platform_news_item.dart';

void main() {
  test('a news row round-trips; a new item is inserted without an id', () {
    final item = PlatformNewsItem.fromRow({
      'id': '6f1c2d3e-4a5b-4c6d-8e9f-0a1b2c3d4e5f',
      'title': 'خبر',
      'summary': 'ملخص',
      'body': 'نص',
      'category': 'workshopOffer',
      'is_published': true,
      'is_pinned': true,
      'published_at': '2026-12-27T10:00:00Z',
      'updated_at': '2026-12-27T10:00:00Z',
    });
    expect(item.category, NewsCategory.workshopOffer);
    expect(item.isPinned, isTrue);
    expect(item.toRow()['id'], item.id);
    expect(item.toRow()['category'], 'workshopOffer');

    final fresh = item.copyWith(id: 'news-12345');
    expect(fresh.toRow().containsKey('id'), isFalse);
  });
}
