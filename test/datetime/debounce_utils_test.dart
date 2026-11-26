import 'dart:async';

import 'package:cutils/datetime/debounce_utils.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

// DebounceUtils —— 防抖节流测试（方案 §五，18 条 + barrel 锚）。
//
// fakeAsync 直调（先例：timer_util_wave_f_test.dart）确定性推进 Timer；
// 每用例新建局部实例防跨用例状态污染，全局单例 debounceUtil 单独专测。
void main() {
  group('canRun 防连点门（throttle，前沿）', () {
    test('首次 true；窗口内同 key false；过窗后再 true', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k'), isTrue);
        expect(d.canRun('k'), isFalse);
        async.elapse(const Duration(milliseconds: 1000));
        expect(d.canRun('k'), isTrue);
      });
    });

    test('边界等号：999ms 仍拒、累计恰好 1000ms 放行（默认窗）', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k'), isTrue);
        async.elapse(const Duration(milliseconds: 999));
        expect(d.canRun('k'), isFalse);
        async.elapse(const Duration(milliseconds: 1));
        expect(d.canRun('k'), isTrue);
      });
    });

    test('自定义 duration 生效（300ms 边界等号）', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(
          d.canRun('k', duration: const Duration(milliseconds: 300)),
          isTrue,
        );
        async.elapse(const Duration(milliseconds: 299));
        expect(
          d.canRun('k', duration: const Duration(milliseconds: 300)),
          isFalse,
        );
        async.elapse(const Duration(milliseconds: 1));
        expect(
          d.canRun('k', duration: const Duration(milliseconds: 300)),
          isTrue,
        );
      });
    });

    test('新窗口锚点：窗口自放行调用起算，被拒调用不续窗', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k'), isTrue); // t0 放行
        async.elapse(const Duration(milliseconds: 999));
        expect(d.canRun('k'), isFalse); // t0+999 拒——若续窗会推到 t0+1999
        async.elapse(const Duration(milliseconds: 1)); // t0+1000 到期
        expect(d.canRun('k'), isTrue);
      });
    });

    test('不同 key 互不影响（A 锁窗不挡 B）', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('a'), isTrue);
        expect(d.canRun('b'), isTrue);
        expect(d.canRun('a'), isFalse);
        expect(d.canRun('b'), isFalse);
      });
    });

    test('key 空串 / 纯空白抛 ArgumentError；含内容空白合法；负 duration 抛', () {
      final d = DebounceUtils();
      expect(() => d.canRun(''), throwsArgumentError);
      expect(() => d.canRun(' '), throwsArgumentError);
      expect(() => d.canRun('\t'), throwsArgumentError);
      expect(d.canRun(' login '), isTrue); // 非空白内容即合法
      expect(
        () => d.canRun('k', duration: const Duration(milliseconds: -1)),
        throwsArgumentError,
      );
    });

    test('cancel(key) 后冷却解除，立即可再放行', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k'), isTrue);
        d.cancel('k');
        expect(d.canRun('k'), isTrue);
      });
    });

    test('cancel 后重锁窗，旧 Timer 不得提前解锁', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k'), isTrue); // 旧窗到期 t=1000
        async.elapse(const Duration(milliseconds: 900));
        d.cancel('k');
        expect(d.canRun('k'), isTrue); // 新窗到期 t=1900
        async.elapse(const Duration(milliseconds: 150)); // t=1050
        // 旧 Timer 若未 cancel，会在 t=1000 提前移除锁使本断言翻真
        expect(d.canRun('k'), isFalse);
      });
    });

    test('duration=0 退化语义：同步第二次 false、一轮事件循环后 true', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        expect(d.canRun('k', duration: Duration.zero), isTrue);
        expect(d.canRun('k', duration: Duration.zero), isFalse);
        async.elapse(Duration.zero); // Timer 下轮才移除
        expect(d.canRun('k', duration: Duration.zero), isTrue);
      });
    });

    test('cancel / clear 对不存在的 key 无害（不抛）', () {
      final d = DebounceUtils();
      d.cancel('never');
      d.clear();
    });
  });

  group('debounce 输入防抖（尾沿）', () {
    test('静默期满执行一次（默认 500ms）', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <int>[];
        d.debounce('k', () => fired.add(1));
        async.elapse(const Duration(milliseconds: 499));
        expect(fired, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(fired, [1]);
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, [1]); // 不重复执行
      });
    });

    test('窗口内重复调用重置计时，执行最后一次传入的回调', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        d.debounce('k', () => fired.add('first'));
        async.elapse(const Duration(milliseconds: 250));
        d.debounce('k', () => fired.add('second')); // 重置计时
        async.elapse(const Duration(milliseconds: 250)); // 距首调满 500、距重置仅 250
        expect(fired, isEmpty);
        async.elapse(const Duration(milliseconds: 250)); // 距重置满 500
        expect(fired, ['second']);
      });
    });

    test('中途 cancel(key) 不执行', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        d.debounce('k', () => fired.add('x'));
        d.cancel('k');
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, isEmpty);
      });
    });

    test('不同 key 独立计时', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        d.debounce('a', () => fired.add('a'));
        d.debounce(
          'b',
          () => fired.add('b'),
          duration: const Duration(milliseconds: 100),
        );
        async.elapse(const Duration(milliseconds: 100));
        expect(fired, ['b']);
        async.elapse(const Duration(milliseconds: 400));
        expect(fired, ['b', 'a']);
      });
    });

    test('key 空串 / 纯空白 / 负 duration 抛 ArgumentError', () {
      final d = DebounceUtils();
      expect(() => d.debounce('', () {}), throwsArgumentError);
      expect(() => d.debounce(' ', () {}), throwsArgumentError);
      expect(
        () =>
            d.debounce('k', () {}, duration: const Duration(milliseconds: -1)),
        throwsArgumentError,
      );
    });

    test('执行后自清：同 key 再调用重新完整计时', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <int>[];
        d.debounce('k', () => fired.add(1));
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, [1]);
        d.debounce('k', () => fired.add(2));
        async.elapse(const Duration(milliseconds: 250));
        expect(fired, [1]); // 重新计时中
        async.elapse(const Duration(milliseconds: 250));
        expect(fired, [1, 2]);
      });
    });

    test('回调抛错按未捕获异步异常传播，抛错后同 key 可再用', () {
      fakeAsync((async) {
        final errors = <Object>[];
        final d = DebounceUtils();
        runZonedGuarded(() {
          d.debounce('k', () => throw StateError('boom'));
          async.elapse(const Duration(milliseconds: 500));
        }, (e, _) => errors.add(e));
        expect(errors, hasLength(1));
        expect(errors.single, isA<StateError>());

        // 抛错后同 key 再防抖：全新计时仍正常触发。
        final ran = <bool>[];
        d.debounce('k', () => ran.add(true));
        async.elapse(const Duration(milliseconds: 500));
        expect(ran, [true]);
      });
    });

    test('回调内重入：执行中再 debounce 同 key 重新计时正常', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <int>[];
        d.debounce('k', () {
          fired.add(1);
          d.debounce('k', () => fired.add(2));
        });
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, [1]);
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, [1, 2]);
      });
    });
  });

  group('跨法互扰与全局单例', () {
    test('canRun 锁窗不挡 debounce 计时', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        expect(d.canRun('k'), isTrue);
        d.debounce('k', () => fired.add('x')); // 冷却中的 key 仍可防抖
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, ['x']);
      });
    });

    test('cancel 双清：冷却解除 ＋ 待执行取消', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        expect(d.canRun('k'), isTrue); // 锁窗
        d.debounce('k', () => fired.add('x')); // 同 key 待执行
        d.cancel('k');
        expect(d.canRun('k'), isTrue); // 冷却已解除
        async.elapse(const Duration(milliseconds: 500));
        expect(fired, isEmpty); // 待执行已取消
      });
    });

    test('clear 取消全部待执行 Timer（冷却 ＋ 待执行防抖）', () {
      fakeAsync((async) {
        final d = DebounceUtils();
        final fired = <String>[];
        expect(d.canRun('k'), isTrue); // 旧窗到期 t=1000
        async.elapse(const Duration(milliseconds: 600));
        d.debounce('q', () => fired.add('x')); // 待执行到期 t=1100
        d.clear();
        expect(d.canRun('k'), isTrue); // 新窗到期 t=1600
        async.elapse(const Duration(milliseconds: 500)); // t=1100
        expect(fired, isEmpty); // 待执行防抖已被取消
        // 冷却 Timer 若未 cancel，会在 t=1000 提前移除锁使本断言翻真
        expect(d.canRun('k'), isFalse); // 新冷却窗仍在（t=1600 到期）
      });
    });

    test('全局单例 debounceUtil 独立于局部实例，clear 复位', () {
      fakeAsync((async) {
        expect(debounceUtil, isNotNull);
        expect(identical(debounceUtil, DebounceUtils()), isFalse);
        expect(debounceUtil.canRun('k'), isTrue);
        expect(debounceUtil.canRun('k'), isFalse);
        debounceUtil.clear();
        expect(debounceUtil.canRun('k'), isTrue);
        debounceUtil.clear(); // 收尾复位，不留待执行 Timer
      });
    });
  });
}
