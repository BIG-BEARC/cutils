// Package imports:
import 'package:uuid/uuid.dart';

/// * @Author: chuxiong
/// * @Created at: 20/12/2023 11:07
/// * @Email:
/// * description uuid工具类
/// 依赖：`uuid`（纯 Dart）。

class UuidUtils {
  UuidUtils._();

  static const _uuid = Uuid();

  /// v5 缓存上限：超出后逐出最旧条目，防止海量不同 name 场景下无界增长。
  static const int _maxCacheEntries = 1024;

  /// v5 结果缓存；键为 `namespace|name` 复合键——只按 name 缓存会让不同
  /// 命名空间下的同名请求互相串台（返回错误 UUID）。`{}` 即 LinkedHashMap，
  /// 保持插入序，供逐出最旧条目。
  static final Map<String, String> _cache = {};

  /// 生成 UUID v1（基于时间）
  static String generateV1() {
    return _uuid.v1();
  }

  /// 生成 UUID v4（基于随机数，常用）
  static String generateV4() {
    return _uuid.v4();
  }

  /// 生成 UUID v5（基于命名空间和名称的哈希值）
  /// 让某个字符串生成一个 可预测、唯一且跨系统一致 的 UUID
  static String generateV5(String namespace, String name) {
    final key = '$namespace|$name';
    if (_cache.containsKey(key)) return _cache[key]!;

    final uuid = _uuid.v5(namespace, name);
    _cache[key] = uuid;
    if (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    return uuid;
  }

  /// 清空缓存（可选）
  static void clearCache() {
    _cache.clear();
  }
}
