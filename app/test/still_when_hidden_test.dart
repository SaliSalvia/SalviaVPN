import 'package:salvia_vpn/ui/still_when_hidden.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the feature is off unless built with STILL_WHEN_HIDDEN', () {
    expect(stillWhenHiddenEnabled, isFalse);
  });

  testWidgets('keeps animations running while disabled', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      StillWhenHidden(
        child: Builder(
          builder: (context) {
            inside = context;
            return const SizedBox();
          },
        ),
      ),
    );
    bool running() => TickerMode.valuesOf(inside).enabled;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(running(), isTrue);
  });

  // A window in the tray or minimized animates nothing: the connecting arc
  // kept a laptop's GPU busy for a window nobody saw.
  testWidgets('animations stop while the window cannot be seen', (
    tester,
  ) async {
    late BuildContext inside;
    await tester.pumpWidget(
      StillWhenHidden(
        enabled: true,
        child: Builder(
          builder: (context) {
            inside = context;
            return const SizedBox();
          },
        ),
      ),
    );
    bool running() => TickerMode.valuesOf(inside).enabled;
    expect(running(), isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(running(), isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(running(), isTrue, reason: 'a window without the focus is seen');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(running(), isTrue);
  });

  testWidgets('animations stop while the app is paused', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      StillWhenHidden(
        enabled: true,
        child: Builder(
          builder: (context) {
            inside = context;
            return const SizedBox();
          },
        ),
      ),
    );
    bool running() => TickerMode.valuesOf(inside).enabled;
    expect(running(), isTrue);

    // Flutter only moves to paused through the hidden state.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(running(), isFalse);

    // Flutter returns from paused through hidden and inactive.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(running(), isTrue);
  });
}
