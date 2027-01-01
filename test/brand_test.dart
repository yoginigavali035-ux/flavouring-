import 'package:flutter_test/flutter_test.dart';
import 'package:nutraite/core/brand/brand.dart';

void main() {
  group('which accounts may sign in', () {
    const account = {'organizationName': 'Green Leaf Clinic', 'organizationId': 'ABC123'};

    test('no organizations listed lets everyone in', () {
      expect(Brand.accountMatches(account, ''), isTrue);
    });
    test('matches the name or the id, whatever the capitals', () {
      expect(Brand.accountMatches(account, 'green leaf clinic'), isTrue);
      expect(Brand.accountMatches(account, 'other|abc123'), isTrue);
    });
    test('matches an organization sent as an object', () {
      expect(
        Brand.accountMatches({'organization': {'_id': 'X9', 'name': 'Fit'}}, 'x9'),
        isTrue,
      );
    });
    test('ignores spaces, hyphens and underscores', () {
      expect(Brand.accountMatches(account, 'greenleaf-clinic'), isTrue);
    });
    test('*name* matches part of the name, and only then', () {
      const branch = {'organizationName': 'Trimcare Wellness Pune'};
      expect(Brand.accountMatches(branch, '*trimcare wellness*'), isTrue);
      expect(Brand.accountMatches(branch, 'trimcare wellness'), isFalse);
      expect(Brand.accountMatches(account, '*trimcare wellness*'), isFalse);
      expect(Brand.accountMatches(account, '**'), isFalse);
    });
    test('refuses other organizations, and accounts that name none', () {
      expect(Brand.accountMatches(account, 'green leaf'), isFalse);
      expect(Brand.accountMatches(const {}, 'green leaf clinic'), isFalse);
    });
  });
}
