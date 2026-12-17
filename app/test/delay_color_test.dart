import 'package:salvia_vpn/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the WARP delay limit is off unless built with WARP_DELAY_LIMIT', () {
    expect(warpDelayLimit, isFalse);
    expect(useWarpDelayLimit(true), isFalse);
    expect(useWarpDelayLimit(false), isFalse);
  });

  test('a delay through WARP is red only past two seconds', () {
    expect(delayColor(300), StatusColors.good);
    expect(delayColor(1500), StatusColors.bad);
    expect(delayColor(1500, throughWarp: true), StatusColors.busy);
    expect(delayColor(1999, throughWarp: true), StatusColors.busy);
    expect(delayColor(2000, throughWarp: true), StatusColors.bad);
    expect(delayColor(300, throughWarp: true), StatusColors.good);
  });

  test('a delay without WARP turns red at one second', () {
    expect(delayColor(399), StatusColors.good);
    expect(delayColor(400), StatusColors.busy);
    expect(delayColor(999), StatusColors.busy);
    expect(delayColor(1000), StatusColors.bad);
  });
}
