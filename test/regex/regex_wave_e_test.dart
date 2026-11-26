// Wave E — absorb two capabilities from Blankj's Java `RegexUtils`:
//   1. `isMobileExact` extensible-segment mechanism (RegexUtils.java:108-125):
//      when the static exact regex misses, an 11-digit all-ASCII input whose
//      prefix matches a caller-supplied new carrier segment is accepted —
//      the regex can age without waiting for a library release.
//   2. `getMatches` (RegexUtils.java:305-314): all non-overlapping match
//      strings of a regex in an input, as a list.
//
// Strict TDD: this suite was written first and observed to fail with
// compile errors (`newSegments` named parameter / `getMatches` undefined)
// before the methods were added.
//
// Deliberate divergence from the Java source (registered, not a quirk copy):
// Java's `Character.isDigit` accepts Unicode digits (fullwidth `２`), so
// `１６１…` could pass its all-digit check; the Dart port uses `\d`
// (ASCII-only) and REJECTS fullwidth digits — stricter and correct for
// mobile numbers.

import 'package:cutils/regex/regex_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('E1 isMobileExact extensible segments', () {
    test('static regex hit short-circuits regardless of segments', () {
      expect(RegexUtils.isMobileExact('13812345678'), isTrue);
      expect(RegexUtils.isMobileExact('13812345678', newSegments: []), isTrue);
    });

    test('regex miss without segments stays false', () {
      // 161 is NOT in REGEX_MOBILE_EXACT (16[2567] only).
      expect(RegexUtils.isMobileExact('16112345678'), isFalse);
    });

    test('regex miss with matching new segment is accepted', () {
      expect(
        RegexUtils.isMobileExact('16112345678', newSegments: ['161']),
        isTrue,
      );
    });

    test('new segment must actually be a prefix of the input', () {
      expect(
        RegexUtils.isMobileExact('16112345678', newSegments: ['199', '162']),
        isFalse,
      );
    });

    test('segment must be a prefix, not merely contained (kills M1)', () {
      // '123' is contained in '16112345678' but is not its prefix —
      // locks startsWith against a contains() regression.
      expect(
        RegexUtils.isMobileExact('16112345678', newSegments: ['123']),
        isFalse,
      );
    });

    test('empty segment list stays false on regex miss', () {
      expect(RegexUtils.isMobileExact('16112345678', newSegments: []), isFalse);
    });

    test('empty segments are skipped, not treated as always-match', () {
      // Every string startsWith(''), so '' must not widen the check.
      expect(
        RegexUtils.isMobileExact('16112345678', newSegments: ['']),
        isFalse,
      );
      expect(
        RegexUtils.isMobileExact('16112345678', newSegments: ['', '161']),
        isTrue,
      );
    });

    test('non-11-digit input is rejected even with matching prefix', () {
      expect(
        RegexUtils.isMobileExact('1611234567', newSegments: ['161']),
        isFalse, // 10 digits
      );
      expect(
        RegexUtils.isMobileExact('161123456789', newSegments: ['161']),
        isFalse, // 12 digits
      );
    });

    test('non-digit characters are rejected even with matching prefix', () {
      // 11 chars, prefix 161 matches, but the tail is not all digits —
      // digit check runs BEFORE the prefix check (Java order).
      expect(
        RegexUtils.isMobileExact('1612345678a', newSegments: ['161']),
        isFalse,
      );
    });

    test('fullwidth digits are rejected (stricter than Java)', () {
      expect(
        RegexUtils.isMobileExact('１６１２３４５６７８９', newSegments: ['１６１']),
        isFalse,
      );
    });

    test('empty input is false', () {
      expect(RegexUtils.isMobileExact('', newSegments: ['161']), isFalse);
    });
  });

  group('E2 getMatches', () {
    test('returns all non-overlapping match strings', () {
      expect(RegexUtils.getMatches(r'\d+', 'a1b22c333'), ['1', '22', '333']);
    });

    test('returns whole-match groups (group 0), not capture groups', () {
      expect(RegexUtils.getMatches(r'(\w+)@(\w+)', 'a@b c@d'), ['a@b', 'c@d']);
    });

    test('non-overlapping semantics: adjacent repeats both counted', () {
      expect(RegexUtils.getMatches('aa', 'aaaa'), ['aa', 'aa']);
    });

    test('no match yields empty list', () {
      expect(RegexUtils.getMatches(r'\d+', 'abc'), isEmpty);
    });

    test('empty input yields empty list', () {
      expect(RegexUtils.getMatches(r'\d+', ''), isEmpty);
    });
  });
}
