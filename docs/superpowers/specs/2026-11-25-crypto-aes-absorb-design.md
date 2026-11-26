# cutils crypto 吸收 blankj EncryptUtils（范围 B：流式哈希 + AES）设计

> 日期：2026-11-25 · 状态：待需求方批准（方案 Gate）
> 来源：`~/Downloads/ai-code/EncryptUtils.java`（blankj AndroidUtilCode）逐块对比分析（本会话）
> 需求方已选：范围 B（流式文件哈希 + AES）；AES 模式 GCM＋CBC 都给（GCM 安全默认、CBC 供存量 Java 后端互操作）
> 执行档位：复写重构档（PROJECT.md §十二——「从外部吸收复写」）；收尾档：标准

## 意图与为什么

- cutils 加密面现状只有哈希 / HMAC / XOR——XOR 是混淆不是加密，下游缺真正的对称加密能力。
- `encodeMd5File` 现为 `readAsBytesSync()` 整文件进内存（`lib/crypto/crypto_utils.dart:27-31`），大文件有 OOM 风险；blankj 用 `DigestInputStream` 256KB 分块是值得吸收的改进。

## 目标 / 非目标 / 反目标

- **目标**：① `encodeMd5File` 流式化（签名不变、结果不变）；② 新增 AES-GCM（安全默认）与 AES-CBC/PKCS7（存量互操作）。
- **非目标**：RSA、HMAC-SHA384/512 等哈希族补全（上轮范围 C 内容）、example 演示改动。
- **反目标**：照抄 blankj 的 `transformation` 自由参数（会放出 ECB 等弱模式）、吞异常返回 `null` 的风格（本项目既有风格是抛 `ArgumentError`）；不引入 DES/3DES/RC4/MD2。

## 约束

- 纯 Dart、无平台通道，web 可编译；保持 `CryptoUtils` 全静态同步 String-in/String-out 风格。
- 公开 API 只新增、不改既有签名（宪法 §十；barrel 已导出 `crypto/crypto_utils.dart`，同文件扩展则 barrel 零改动）。

## 方案选择（底座候选，源码级核实 2026-11-25）

| 候选 | 结论 | 证据 |
|---|---|---|
| cryptography 2.9.0 | **排除** | `AesCbc` 工厂强制 `macAlgorithm` 参数，解密路径无条件 `secretBox.checkMac`（包内 `secret_box.dart:94-107`），无法解无 MAC 的存量 `AES/CBC/PKCS5` 密文；`DartAesCbc` 无同步 API |
| pointycastle 4.0.0 | **选定** | `GCMBlockCipher`（block/modes/gcm.dart:12）、`CBCBlockCipher`（cbc.dart:12）、`PaddedBlockCipherImpl`+`PKCS7Padding` 齐备；同步 API；纯 Dart，依赖仅 collection+convert（convert 本仓已有）；sdk ^3.2.0 兼容本仓 ^3.6.2 |
| encrypt 5.0.3 | 排除 | 2023-09-18 后未发版（pub.dev API 实测），维护停滞 |

> 说明：上轮分析曾推荐 cryptography，本轮下载两包源码核实后改推 pointycastle（CBC 互操作需求与其 MAC 强制设计冲突）。需求方在范围 B 选项中看到的「cryptography 依赖」表述随之作废，以本方案为准。

## 定案设计

### 1. 流式 MD5（`encodeMd5File`，签名不变）

- `RandomAccessFile`（`openSync`）+ 256KB 缓冲 `readSync` 循环 + `md5.startChunkedConversion`（crypto 包 `hash.dart:34` 已核实该 API）分块喂入。
- 行为等价：同一文件哈希值与旧实现一致（测试对照兜底）。

### 2. AES（`CryptoUtils` 新增静态同步方法）

```dart
/// AES-GCM：输出 base64(nonce(12) + ciphertext + mac(16))；
/// nonce 默认每次随机（同 key 严禁重复），可显式传（测试/复现）。
static String encodeAesGcm(String data, String key, {List<int>? nonce})
static String decodeAesGcm(String encoded, String key)

/// AES-CBC/PKCS7：输出 base64(ciphertext)；IV 由调用方传 16 字节
/// （对接存量 Java AES/CBC/PKCS5 的互操作惯例；无认证标签）。
static String encodeAesCbc(String data, String key, List<int> iv)
static String decodeAesCbc(String encoded, String key, List<int> iv)
```

- `key`：String → UTF-8 字节，长度必须 ∈ {16, 24, 32}，否则抛 `ArgumentError`（带清晰信息，沿用本类既有风格）。
- GCM：macLength 16 字节、nonce 12 字节；CBC：IV 16 字节、密文长度非 16 倍数抛错。
- 底层拼装（实现期按 pointycastle `export.dart` 入口）：`GCMBlockCipher(AESEngine())` + `AEADParameters`；`PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))` + `ParametersWithIV`。整段 `processBytes`+`doFinal`，无需调用侧分块。

### 3. 版本与 CHANGELOG

- 0.5.0 → 0.6.0（纯新增公开 API，次版本号）；CHANGELOG 按既有 `## x.y.z — 标题` 格式新增条目。

## 受影响文件

| 文件 | 改动 |
|---|---|
| `pubspec.yaml` | +`pointycastle: ^4.0.0`；version → 0.6.0 |
| `lib/crypto/crypto_utils.dart` | 唯一源码改动点（流式化 + 4 个 AES 方法） |
| `test/crypto/aes_test.dart`（新增）、`test/crypto/crypto_utils_test.dart` | TDD：先写测试 |
| `CHANGELOG.md` | 0.6.0 条目 |

## 下游影响

- 纯 additive：既有方法签名零变化；`encodeMd5File` 语义等价（仅内存占用与实现路径变）。
- 新增传递依赖 pointycastle（及其已有依赖 convert、collection）。
- 新公开方法经既有 barrel 自动进入导出面。

## 风险 / 回退 / 验证

- **风险**：pointycastle 低层参数拼装错（macLength 位/字节等）→ 用 NIST GCM 已知答案向量兜底；GCM nonce 重用 → 默认随机 + 文档警示；CBC 无认证 → 文档明示仅限互操作场景。
- **回退**：单笔提交 revert 即回到 0.5.0 面（无迁移成本）。
- **验证**（标准收尾档）：TDD 全绿（NIST 向量 + openssl 现场生成 CBC 互操作对照 + GCM/CBC 往返 + 非法 key/IV 用例 + 流式 MD5 新旧对照与大文件用例）→ `dart analyze` 零告警 → `flutter test` → review。

## 留给实现

- 依赖引入（`pointycastle: ^4.0.0`）属外部依赖新增，随本方案批准一并授权，未批准不执行。
- 测试向量具体值、GCM doFinal 输出切分（尾 16 字节为 tag）等实现细节。
