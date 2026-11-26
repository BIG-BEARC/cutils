# crypto 吸收（流式 MD5 + AES-GCM/CBC）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task（PROJECT.md 复写档：inline 执行、直改 main、**实施者不 commit**——本计划无 commit 步骤，评审包 = 工作区 diff，收尾提示需求方提交）. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `encodeMd5File` 流式化（256KB 分块、签名与结果不变）＋ `CryptoUtils` 新增 AES-GCM 与 AES-CBC/PKCS7 四个静态方法（pointycastle 底座）。

**Architecture:** 全部改动收敛在 `lib/crypto/crypto_utils.dart` 单文件（barrel 已导出、零改动）；GCM 输出 `base64(nonce(12)+ciphertext+mac(16))`、CBC 输出 `base64(ciphertext)` 由调用方传 IV；key 按 UTF-8 取字节、长度限 16/24/32。

**Tech Stack:** Dart（纯工具库）；新依赖 `pointycastle ^4.0.0`（已随设计文档批准）；既有 `crypto`/`convert`。

**Spec:** `docs/superpowers/specs/2026-11-25-crypto-aes-absorb-design.md`

## Global Constraints

- 只新增公开 API，不改既有签名；`lib/cutils.dart` barrel 零改动。
- 保持 `CryptoUtils` 全静态同步 String-in/String-out 风格；非法参数抛 `ArgumentError`（不学 blankj 返回 null）。
- `dart analyze` 零 warning 硬门；`flutter test` 全绿；收尾 `dart format` 触及文件。
- import 分组头注释（`// Dart imports:` → `// Package imports:` → `// Project imports:`）；实现注释中文；测试用 `package:flutter_test`。
- 仓库操作一律绝对路径 `/Users/chuxiong/AndroidStudioProjects/flutter/cutils`（Bash cwd 会重置）。
- 无 commit / push 步骤（宪法 §二＋PROJECT.md 复写档覆写 skill 模板）。
- 向量均为独立实现（node crypto / openssl enc）本机实测生成（2026-11-25），不依赖被测实现。

## Review Focus

1. GCM 密文或 tag 被篡改任一字节 → 解密必须抛 `InvalidCipherTextException`，不得返回垃圾 → Task 1 测试。
2. GCM 输入短于 28 字节（装不下 nonce(12)+tag(16)）→ 抛异常，不越界 → Task 1 测试。
3. key 长度 ∉ {16,24,32}（含空串/15/17 字节）→ GCM、CBC 四方法一致抛 `ArgumentError` → Task 1/2 测试。
4. CBC 密文长度非 16 倍数（base64 本身合法）、IV 长度 ≠ 16 → `ArgumentError` → Task 2 测试。
5. 流式 MD5 边界：空文件、跨缓冲块大文件（2×256KB+100 字节）→ 与整读 oracle 哈希一致 → Task 3 测试。

---

### Task 1: AES-GCM（含 pointycastle 依赖引入与 0.6.0 版本号）

**Files:**
- Modify: `pubspec.yaml`（dependencies 增 `pointycastle: ^4.0.0`；`version: 0.5.0` → `0.6.0`）
- Modify: `lib/crypto/crypto_utils.dart`（新增 import 与 GCM 方法）
- Test: `test/crypto/aes_test.dart`（新建）

**Interfaces:**
- Consumes: 无（首任务）。
- Produces: `static String encodeAesGcm(String data, String key, {List<int>? nonce})`；`static String decodeAesGcm(String encoded, String key)`；私有 `static Uint8List _aesKeyBytes(String key)`（UTF-8 编码后校验长度 ∈ {16,24,32}，否则 `ArgumentError`——Task 2 复用）。

- [ ] **Step 1: 引入依赖与版本号**

在仓库根（绝对路径）执行 `dart pub add pointycastle:^4.0.0`；再把 `pubspec.yaml` 的 `version:` 手工改为 `0.6.0`。依赖注释风格随既有行（如 `pointycastle: ^4.0.0 #AES 底座（GCM/CBC 同步实现）`）。

- [ ] **Step 2: 写失败测试**

新建 `test/crypto/aes_test.dart`，头注释仿 `crypto_sha_hmac_test.dart`（说明来源与向量出处：node crypto 实测生成）。结构：

```dart
// AES-GCM / AES-CBC — 吸收自 blankj AndroidUtilCode EncryptUtils 的能力需求，
// 底座 pointycastle。期望值为独立实现（node crypto / openssl enc）本机实测
// 生成的互操作向量，不依赖被测实现。

// Dart imports:
import 'dart:convert';

// Package imports:
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';

// Project imports:
import 'package:cutils/crypto/crypto_utils.dart';

void main() {
  const key16 = '0123456789abcdef';                      // 16 ASCII 字符 = 16 字节 key
  const key32 = '0123456789abcdef0123456789abcdef';      // 32 字节 key
  const nonce12 = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  const iv16 = [15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0];
}
```

**注意**：key 按 UTF-8 编码取字节，故测试 key 用 ASCII 字符串（长度即字节数）；向量须按这些 key 生成（Step 2b），勿抄其他来源的值。

测试组与断言（GCM 部分）：

```dart
group('AES-GCM', () {
  test('互操作向量：固定 nonce 加密输出与 node crypto 一致', () {
    final out = CryptoUtils.encodeAesGcm('hello', key16,
        nonce: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]);
    expect(out, '<Step 2b 实测向量>');
    expect(CryptoUtils.decodeAesGcm(out, key16), 'hello');
  });
  test('互操作向量：空明文（输出=nonce+tag）', ...);   // 向量
  test('互操作向量：中文 + AES-256', ...);              // 向量 + key32
  test('默认 nonce：两次加密输出不同且均可自解密', () {
    final a = CryptoUtils.encodeAesGcm('data', key16);
    final b = CryptoUtils.encodeAesGcm('data', key16);
    expect(a, isNot(b));
    expect(CryptoUtils.decodeAesGcm(a, key16), 'data');
    expect(CryptoUtils.decodeAesGcm(b, key16), 'data');
  });
  test('篡改密文首字节 → InvalidCipherTextException', () {
    final bytes = base64Decode(CryptoUtils.encodeAesGcm('hello', key16, nonce: [...]));
    bytes[12] ^= 0xFF;
    expect(() => CryptoUtils.decodeAesGcm(base64Encode(bytes), key16),
        throwsA(isA<InvalidCipherTextException>()));
  });
  test('篡改 tag 末字节 → InvalidCipherTextException', ...); // bytes[bytes.length-1] ^= 1
  test('输入不足 28 字节 → 抛异常', () {
    final short = base64Encode(List<int>.filled(27, 0));
    expect(() => CryptoUtils.decodeAesGcm(short, key16),
        throwsA(isA<InvalidCipherTextException>()));
  });
  test('key 长度非法（空/15/17 字节）→ ArgumentError', () {
    for (final bad in ['', '0123456789abcd', '0123456789abcdefg']) {
      expect(() => CryptoUtils.encodeAesGcm('x', bad), throwsA(isA<ArgumentError>()));
      expect(() => CryptoUtils.decodeAesGcm('AAAA', bad), throwsA(isA<ArgumentError>()));
    }
  });
});
```

- [ ] **Step 2b: 按 ASCII key 重算互操作向量**

固定 key `key16`/`key32`、nonce `[0..11]`（hello / 空串 / aes-256 fox）与 `[0xca,0xfe,0xba,0xbe,0xfa,0xce,0xdb,0xad,0xde,0xca,0xf8,0x88]`（中文），现场生成并回填测试：

```bash
node -e '
const c = require("crypto");
function gcm(key, nonceHex, pt) {
  const n = Buffer.from(nonceHex, "hex");
  const h = c.createCipheriv(`aes-${key.length * 8}-gcm`, Buffer.from(key, "utf8"), n);
  const ct = Buffer.concat([h.update(pt, "utf8"), h.final()]);
  const out = Buffer.concat([n, ct, h.getAuthTag()]);
  console.log(pt, "=>", out.toString("base64"));
}
gcm("0123456789abcdef", "000102030405060708090a0b", "hello");
gcm("0123456789abcdef", "000102030405060708090a0b", "");
gcm("0123456789abcdef", "cafebabefacedbaddecaf888", "你好，世界");
gcm("0123456789abcdef0123456789abcdef", "000102030405060708090a0b", "The quick brown fox jumps over the lazy dog");
'
```

- [ ] **Step 3: 跑测试确认失败**

Run: `flutter test /Users/chuxiong/AndroidStudioProjects/flutter/cutils/test/crypto/aes_test.dart`
Expected: FAIL（`encodeAesGcm` 未定义 / 编译错）。

- [ ] **Step 4: 实现 GCM**

`lib/crypto/crypto_utils.dart` 增 `import 'dart:math';`、`import 'dart:typed_data';`、`import 'package:pointycastle/export.dart';`（按分组头注释排序）。`_aesKeyBytes` 一行校验；`encodeAesGcm` 默认 nonce 用 `Random.secure()` 生成 12 字节。GCM 处理循环（缓冲语义不被签名决定，骨架固定）：

```dart
static Uint8List _runGcm(bool encrypt, Uint8List key, Uint8List nonce, Uint8List input) {
  final cipher = GCMBlockCipher(AESEngine())
    ..init(encrypt, AEADParameters(KeyParameter(key), 16, nonce, Uint8List(0)));
  final out = Uint8List(input.length + 16);
  var n = cipher.processBytes(input, 0, input.length, out, 0);
  n += cipher.doFinal(out, n);
  return Uint8List.sublistView(out, 0, n);
}
```

加密：`base64Encode(nonce ‖ _runGcm(true, …))`（doFinal 在密文后追加 16B tag）；解密：切 `nonce = bytes[0..12)`、`_runGcm(false, …, bytes[12..))`（解密时末 16B 由 pointycastle 截留校验，`doFinal` 抛 `InvalidCipherTextException`，直接放行不包装）。公开方法 Dartdoc 写明输出布局、nonce 复用警告。

- [ ] **Step 5: 跑测试确认通过**

Run: 同 Step 3。Expected: PASS（GCM 组全绿）。

- [ ] **Step 6: 静态检查**

Run: `dart analyze`（仓库根）。Expected: 零 warning（零 issue）。

---

### Task 2: AES-CBC/PKCS7

**Files:**
- Modify: `lib/crypto/crypto_utils.dart`
- Test: `test/crypto/aes_test.dart`（追加 CBC 组）

**Interfaces:**
- Consumes: Task 1 的 `_aesKeyBytes`。
- Produces: `static String encodeAesCbc(String data, String key, List<int> iv)`；`static String decodeAesCbc(String encoded, String key, List<int> iv)`。

- [ ] **Step 1: 写失败测试**

CBC 组（向量用 openssl 生成，见 Step 1b）：

```dart
group('AES-CBC', () {
  test('互操作向量：openssl enc -aes-128-cbc 对照', () {
    const iv = [15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0];
    expect(CryptoUtils.encodeAesCbc('hello', key16, iv), '<Step 1b 实测向量>');
    expect(CryptoUtils.decodeAesCbc('<同向量>', key16, iv), 'hello');
  });
  test('互操作向量：空明文（纯填充块）', ...);        // 向量
  test('互操作向量：明文恰 16 字节（两块）', ...);     // 向量
  test('互操作向量：中文 + AES-256', ...);            // 向量
  test('密文长度非 16 倍数 → ArgumentError', () {
    expect(() => CryptoUtils.decodeAesCbc(base64Encode(List<int>.filled(17, 0)), key16, iv),
        throwsA(isA<ArgumentError>()));
  });
  test('IV 长度非 16 → ArgumentError', ...);          // 15/17 字节
  test('key 长度非法 → ArgumentError', ...);          // 同 Task 1 用例，CBC 两方法
});
```

- [ ] **Step 1b: openssl 生成 CBC 向量**

```bash
printf 'hello' | openssl enc -aes-128-cbc -K 30313233343536373839616263646566 -iv 0f0e0d0c0b0a09080706050403020100 | base64
```

（`-K`/`-iv` 为 key `'0123456789abcdef'` 与 IV `[15..0]` 的 hex；空明文去掉 printf 内容、16 字节明文用 `0123456789abcdef`、AES-256 换 `-K` 64 hex 与 `'你好，世界'` 明文——`printf` 换 `echo -n`。）生成值回填测试。

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test .../test/crypto/aes_test.dart`。Expected: FAIL（`encodeAesCbc` 未定义）。

- [ ] **Step 3: 实现 CBC**

骨架固定（`PaddedBlockCipherParameters` 包装不被签名决定）：

```dart
PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
  ..init(forEncryption,
      PaddedBlockCipherParameters(ParametersWithIV(KeyParameter(key), iv), null));
return base64Encode(cipher.process(Uint8List.fromList(utf8.encode(data)))); // 加密
```

（`process` 收 `Uint8List`，`utf8.encode` 产物须包装。）解密先 `base64Decode`，预检 `bytes.length % 16 != 0` 抛 `ArgumentError`（信息含方法名与实际长度），再 `utf8.decode(cipher.process(Uint8List.fromList(bytes)))`。IV 预检长度 16（`Uint8List.fromList(iv)` 包装）。Dartdoc 写明无认证、仅限存量互操作。

- [ ] **Step 4: 跑测试确认通过 + dart analyze**

Run: `flutter test .../test/crypto/aes_test.dart` → PASS；`dart analyze` → 零 issue。

---

### Task 3: encodeMd5File 流式化（等价重构）

**Files:**
- Modify: `lib/crypto/crypto_utils.dart:27-31`（方法体重写，签名与 Dartdoc 语义不变）
- Test: `test/crypto/crypto_utils_test.dart`（新增 group）

**Interfaces:**
- Consumes: 无。
- Produces: 行为等价的 `encodeMd5File`（后续任务无依赖）。

- [ ] **Step 1: 写等价性测试**

```dart
group('encodeMd5File 流式（256KB 分块等价）', () {
  test('空文件哈希 = md5(空)', () { /* 临时文件 0 字节，oracle: md5.convert([]) */ });
  test('跨缓冲块大文件与整读一致', () {
    // 524388 字节（2×256KB + 100）：Random(7) 种子填充 → 写临时文件
    // expect(encodeMd5File(f), hex.encode(md5.convert(f.readAsBytesSync()).bytes));
  });
});
```

**本任务是等价重构**：新测试对旧实现同样通过（预期），红灯不适用；验证 = 旧实现下记录两用例输出 → 切实现 → 输出不变且既有 `G1` 组全绿。

- [ ] **Step 2: 跑测试（旧实现，记录基线输出）**

Run: `flutter test .../test/crypto/crypto_utils_test.dart`。Expected: PASS，记下两用例哈希值。

- [ ] **Step 3: 重写方法体**

`RandomAccessFile`（`file.openSync()`）+ `readSync(256 * 1024)` 循环（返回空即 EOF）+ `md5.startChunkedConversion` 分块喂入；骨架固定：

```dart
late final Digest digest;
final sink = md5.startChunkedConversion(
    ByteConversionSink.withCallback((d) => digest = d.first));
// 循环: final chunk = raf.readSync(256 * 1024); if (chunk.isEmpty) break; sink.add(chunk);
sink.close();
return hex.encode(digest.bytes);
```

`try/finally` 确保 `closeSync()`；文件不存在仍抛 `FileSystemException`（与旧行为一致）。Dartdoc 增一句「256KB 分块流式计算，大文件不整读进内存」。

- [ ] **Step 4: 跑测试确认通过**

Run: 同 Step 2（含既有 G1 组）。Expected: PASS，哈希与 Step 2 基线一致。

---

### Task 4: CHANGELOG + 收尾全量验证

**Files:**
- Modify: `CHANGELOG.md`（顶部新增 0.6.0 条目，先读头部套既有格式）

**Interfaces:** 无代码接口。

- [ ] **Step 1: 写 CHANGELOG 0.6.0**

条目内容（bullet 套既有格式）：`encodeAesGcm/decodeAesGcm`（含输出布局与 nonce 说明）、`encodeAesCbc/decodeAesCbc`（存量 Java `AES/CBC/PKCS5` 互操作）、`encodeMd5File` 流式化（大文件内存恒定）、新增依赖 pointycastle ^4.0.0。

- [ ] **Step 2: 格式化与全量验证**

Run（仓库根，绝对路径）：`dart format lib/crypto/crypto_utils.dart test/crypto/aes_test.dart test/crypto/crypto_utils_test.dart` → `dart analyze`（零 issue；若出现与本任务无关的存量告警，停点报告需求方裁决是否建 analyze 基线，不擅自新建）→ `flutter test`（全仓全绿）。

- [ ] **Step 3: 汇总证据**

汇总各命令结论行＋测试计数进交付汇报（含 review 结论、沉淀候选提示、裁决区——标准收尾档）。
