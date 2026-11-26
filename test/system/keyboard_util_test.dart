// analysisKeyEvent 键盘字符解析测试。
//
// 回归锚（评审批1 P1-3）：小键盘键（numpad0-9 等）的 keyId 在高位区（>255，
// 如 numpad5 = 0x00200000235），修复前会被高位过滤直接返回空串，纯数字
// 键盘录入全部失声；修复后高位分支先走小键盘解析再放弃。

// Flutter imports:
import 'package:flutter/services.dart';

// Package imports:
import 'package:flutter_test/flutter_test.dart';

// Project imports:
import 'package:cutils/system/keyboard_util.dart';

void main() {
  // analysisKeyEvent 读取 HardwareKeyboard.instance（Shift 状态），需要绑定。
  TestWidgetsFlutterBinding.ensureInitialized();

  KeyDownEvent key(
    LogicalKeyboardKey logical, {
    PhysicalKeyboardKey? physical,
    String character = '',
  }) {
    return KeyDownEvent(
      logicalKey: logical,
      physicalKey: physical ?? PhysicalKeyboardKey.f24,
      character: character,
      timeStamp: Duration.zero,
    );
  }

  group('小键盘（高位 keyId）解析', () {
    test('numpad0-9 经物理键映射返回数字', () {
      const cases = <(PhysicalKeyboardKey, LogicalKeyboardKey, String)>[
        (PhysicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad0, '0'),
        (PhysicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad1, '1'),
        (PhysicalKeyboardKey.numpad2, LogicalKeyboardKey.numpad2, '2'),
        (PhysicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad3, '3'),
        (PhysicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad4, '4'),
        (PhysicalKeyboardKey.numpad5, LogicalKeyboardKey.numpad5, '5'),
        (PhysicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad6, '6'),
        (PhysicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad7, '7'),
        (PhysicalKeyboardKey.numpad8, LogicalKeyboardKey.numpad8, '8'),
        (PhysicalKeyboardKey.numpad9, LogicalKeyboardKey.numpad9, '9'),
      ];
      for (final (physical, logical, expected) in cases) {
        expect(
          KeyboardUtils.analysisKeyEvent(key(logical, physical: physical)),
          expected,
          reason: '$physical 应产生 "$expected"',
        );
      }
    });

    test('numpad 运算键经物理键映射返回符号', () {
      const cases = <(PhysicalKeyboardKey, LogicalKeyboardKey, String)>[
        (PhysicalKeyboardKey.numpadAdd, LogicalKeyboardKey.numpadAdd, '+'),
        (
          PhysicalKeyboardKey.numpadSubtract,
          LogicalKeyboardKey.numpadSubtract,
          '-',
        ),
        (
          PhysicalKeyboardKey.numpadMultiply,
          LogicalKeyboardKey.numpadMultiply,
          '*',
        ),
        (
          PhysicalKeyboardKey.numpadDivide,
          LogicalKeyboardKey.numpadDivide,
          '/',
        ),
        (
          PhysicalKeyboardKey.numpadDecimal,
          LogicalKeyboardKey.numpadDecimal,
          '.',
        ),
      ];
      for (final (physical, logical, expected) in cases) {
        expect(
          KeyboardUtils.analysisKeyEvent(key(logical, physical: physical)),
          expected,
          reason: '$physical 应产生 "$expected"',
        );
      }
    });

    test('character 非空时直接采用（character 优先）', () {
      expect(
        KeyboardUtils.analysisKeyEvent(key(
          LogicalKeyboardKey.numpad5,
          physical: PhysicalKeyboardKey.numpad5,
          character: '5',
        )),
        '5',
      );
    });

    test('物理键未命中映射且 label 非裸数字 → 空串（不误报）', () {
      // 模拟"physicalKey 取不到值"的平台形态：物理键传一个不在任何映射里
      // 的键。现版 Flutter 的 numpad5.keyLabel 是 'Numpad 5'（非 '5'），
      // 数字 label 映射不命中，结果应为空串。
      expect(
        KeyboardUtils.analysisKeyEvent(
          key(LogicalKeyboardKey.numpad5, physical: PhysicalKeyboardKey.f24),
        ),
        '',
      );
    });

    test('numpadEnter 不产生字符（控制键语义不变）', () {
      expect(
        KeyboardUtils.analysisKeyEvent(
          key(LogicalKeyboardKey.numpadEnter,
              physical: PhysicalKeyboardKey.numpadEnter),
        ),
        '',
      );
    });
  });

  group('主键区（低位 keyId）行为不变', () {
    test('keyA → a，digit1 → 1（shift 未按）', () {
      expect(
        KeyboardUtils.analysisKeyEvent(
          key(LogicalKeyboardKey.keyA, physical: PhysicalKeyboardKey.keyA),
        ),
        'a',
      );
      expect(
        KeyboardUtils.analysisKeyEvent(
          key(LogicalKeyboardKey.digit1, physical: PhysicalKeyboardKey.digit1),
        ),
        '1',
      );
    });

    test('enter → 空串（既有早退分支）', () {
      expect(
        KeyboardUtils.analysisKeyEvent(key(LogicalKeyboardKey.enter)),
        '',
      );
    });

    test('高位不可识别键（F5）→ 空串', () {
      expect(
        KeyboardUtils.analysisKeyEvent(
          key(LogicalKeyboardKey.f5, physical: PhysicalKeyboardKey.f5),
        ),
        '',
      );
    });
  });
}
