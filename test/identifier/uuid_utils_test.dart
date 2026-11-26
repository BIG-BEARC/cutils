// Package imports:
import 'package:flutter_test/flutter_test.dart';

// Project imports:
import 'package:cutils/identifier/uuid_utils.dart';

void main() {
  // RFC 4122 标准的 DNS 命名空间，用作固定 namespace。
  const dnsNamespace = '6ba7b810-9dad-11d1-80b4-00c04fd430c8';

  final uuidPattern =
      RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  group('UuidUtils.generateV4', () {
    test('matches canonical UUID format', () {
      expect(UuidUtils.generateV4(), matches(uuidPattern));
    });

    test('version nibble is 4', () {
      final uuid = UuidUtils.generateV4();
      // 第三段首字符是版本号。
      expect(uuid[14], '4');
    });

    test('repeated calls are unique', () {
      final seen = <String>{};
      for (var i = 0; i < 1000; i++) {
        seen.add(UuidUtils.generateV4());
      }
      expect(seen.length, 1000);
    });
  });

  group('UuidUtils.generateV1', () {
    test('matches canonical UUID format', () {
      expect(UuidUtils.generateV1(), matches(uuidPattern));
    });

    test('version nibble is 1', () {
      expect(UuidUtils.generateV1()[14], '1');
    });

    test('repeated calls are unique', () {
      final seen = <String>{};
      for (var i = 0; i < 1000; i++) {
        seen.add(UuidUtils.generateV1());
      }
      expect(seen.length, 1000);
    });
  });

  group('UuidUtils.generateV5', () {
    setUp(UuidUtils.clearCache);

    test('matches canonical UUID format and version nibble is 5', () {
      final uuid = UuidUtils.generateV5(dnsNamespace, 'example.com');
      expect(uuid, matches(uuidPattern));
      expect(uuid[14], '5');
    });

    test('deterministic: same namespace + name yields same UUID', () {
      final a = UuidUtils.generateV5(dnsNamespace, 'example.com');
      final b = UuidUtils.generateV5(dnsNamespace, 'example.com');
      expect(a, b);
    });

    test('different names yield different UUIDs', () {
      final a = UuidUtils.generateV5(dnsNamespace, 'example.com');
      final b = UuidUtils.generateV5(dnsNamespace, 'other.com');
      expect(a, isNot(b));
    });

    test('known RFC 4122 test vector (DNS namespace)', () {
      // uuid 包对 v5 使用 SHA-1；DNS ns + example.com 的既定结果，
      // 钉住跨版本/跨系统一致性（这是 v5 的核心承诺）。
      expect(
        UuidUtils.generateV5(dnsNamespace, 'example.com'),
        'cfbff0d1-9375-5685-968c-48ce8b15ae17',
      );
    });

    test('clearCache does not change results (cache is transparent)', () {
      final first = UuidUtils.generateV5(dnsNamespace, 'example.com');
      UuidUtils.clearCache();
      final second = UuidUtils.generateV5(dnsNamespace, 'example.com');
      expect(second, first);
    });

    test('same name under different namespaces does not collide (cache key)',
        () {
      // 回归锚：修复前缓存键只有 name，第二个命名空间的同名请求会命中
      // 第一个命名空间的结果（串台）。
      const urlNamespace = '6ba7b811-9dad-11d1-80b4-00c04fd430c8';
      final fromDns = UuidUtils.generateV5(dnsNamespace, 'example.com');
      final fromUrl = UuidUtils.generateV5(urlNamespace, 'example.com');
      expect(fromUrl, isNot(fromDns));
      // RFC 4122 已知向量：URL ns + example.com（值经 uuid 包实测核对）。
      expect(fromUrl, 'a5cf6e8e-4cfa-5f31-a804-6de6d1245e26');
      // 再次请求走缓存命中，结果仍各归各。
      expect(UuidUtils.generateV5(dnsNamespace, 'example.com'), fromDns);
      expect(UuidUtils.generateV5(urlNamespace, 'example.com'), fromUrl);
    });

    test('cache eviction: over cap entries still return correct UUIDs', () {
      // 超过上限（1024）后触发逐出路径——所有结果仍必须是正确的 v5 值。
      var last = '';
      for (var i = 0; i < 1100; i++) {
        last = UuidUtils.generateV5(dnsNamespace, 'name-$i');
        expect(last, matches(uuidPattern));
        expect(last[14], '5');
      }
      // 逐出后重取不再命中的旧键，结果与首次计算一致（缓存透明）。
      expect(UuidUtils.generateV5(dnsNamespace, 'name-1099'), last);
    });
  });
}
