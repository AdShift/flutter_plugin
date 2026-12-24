import 'dart:async';

import 'package:adshift_flutter_sdk/adshift_flutter_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

Future<AdshiftResult> purchase(
  Harness h, {
  String productId = 'p',
  double revenue = 1,
  String currency = 'USD',
  String transactionId = 't',
}) => h.adshift.trackPurchase(
  productId: productId,
  revenue: revenue,
  currency: currency,
  transactionId: transactionId,
);

Future<AdshiftResult> adRevenue(
  Harness h, {
  String monetizationNetwork = 'admob',
  String currency = 'USD',
  double revenue = 0.5,
  String? adUnitId,
  String? precision,
  Map<String, Object>? additionalParameters,
}) => h.adshift.logAdRevenue(
  monetizationNetwork: monetizationNetwork,
  mediationNetwork: AdshiftMediationNetwork.googleAdMob,
  currency: currency,
  revenue: revenue,
  adUnitId: adUnitId,
  precision: precision,
  additionalParameters: additionalParameters,
);

StartMessage failedStart(ErrorCodeMessage code, String message) => StartMessage(
  success: false,
  error: ErrorMessage(code: code, message: message),
);

void main() {
  group('tracking before start', () {
    test('answers NOT_INITIALIZED before initialize', () async {
      final h = Harness();

      expect(
        await h.adshift.trackEvent('e'),
        failsWith(AdshiftErrorCode.notInitialized),
      );
      expect(await purchase(h), failsWith(AdshiftErrorCode.notInitialized));
      expect(await adRevenue(h), failsWith(AdshiftErrorCode.notInitialized));
    });

    test('hands calls to the SDK at once, in order, and warns once', () async {
      final h = Harness();
      await h.initialize();
      h.host.calls.clear();

      final answers = [
        h.adshift.trackEvent('first', values: {'a': 1}),
        purchase(h),
        adRevenue(h, revenue: 0.01),
      ];

      // The SDK keeps them until start(); the plugin holds nothing back.
      expect(h.host.calls, [
        [
          'trackEvent',
          'first',
          {'a': 1},
        ],
        ['trackPurchase', 'p', 1.0, 'USD', 't'],
        [
          'logAdRevenue',
          AdRevenueMessage(
            monetizationNetwork: 'admob',
            mediationNetwork: 'google_admob',
            currency: 'USD',
            revenue: 0.01,
          ),
        ],
      ]);
      expect(await Future.wait(answers), everyElement(succeeds));
      expect(h.logs.single, contains('Tracked before start()'));
    });

    test('does not warn once start() was called', () async {
      final h = Harness();
      await h.initialize();

      final starting = h.adshift.start();
      await h.adshift.trackEvent('during');
      await starting;
      await h.adshift.trackEvent('after');

      expect(h.logs, isEmpty);
    });

    test('sends the values as they were when the call was made', () async {
      final h = Harness();
      await h.initialize();
      final values = <String, Object>{'a': 1};

      final answer = h.adshift.trackEvent('e', values: values);
      values['b'] = 2;
      await answer;

      expect(h.host.argumentsOf('trackEvent').single, [
        'e',
        {'a': 1},
      ]);
    });

    test('takes any number of calls: the SDK holds the queue', () async {
      final h = Harness();
      await h.initialize();

      final answers = [
        for (var i = 0; i < 150; i++) h.adshift.trackEvent('e$i'),
      ];

      expect(await Future.wait(answers), everyElement(succeeds));
      expect(h.host.count('trackEvent'), 150);
    });

    test('keeps handing calls over after a start that failed', () async {
      final h = Harness();
      h.host.onStart = () async =>
          failedStart(ErrorCodeMessage.optedOut, 'tracking disabled');
      await h.initialize();
      await h.adshift.start();

      // What becomes of the event is the SDK's to say.
      h.host.onTrack = () async => ErrorMessage(
        code: ErrorCodeMessage.optedOut,
        message: 'tracking disabled',
      );

      expect(
        await h.adshift.trackEvent('e'),
        failsWith(AdshiftErrorCode.optedOut),
      );
      expect(h.host.count('trackEvent'), 1);
    });

    test('keeps the calls made before a stop() that interrupts '
        'a start', () async {
      final h = Harness();
      final platformStart = Completer<StartMessage>();
      h.host.onStart = () => platformStart.future;
      await h.initialize();

      final early = h.adshift.trackEvent('e');
      final starting = h.adshift.start();
      h.adshift.stop();
      platformStart.complete(StartMessage(success: true));
      await starting;

      expect(await early, succeeds);
      expect(
        await h.adshift.trackEvent('late'),
        failsWith(AdshiftErrorCode.notStarted),
      );
      expect(h.host.argumentsOf('trackEvent').map((call) => call.first), ['e']);
    });

    test('answers NOT_STARTED after stop', () async {
      final h = Harness();
      await h.initialize();

      final early = h.adshift.trackEvent('early');
      h.adshift.stop();

      expect(await early, succeeds);
      expect(
        await h.adshift.trackEvent('after'),
        failsWith(AdshiftErrorCode.notStarted),
      );
      expect(await purchase(h), failsWith(AdshiftErrorCode.notStarted));
      expect(await adRevenue(h), failsWith(AdshiftErrorCode.notStarted));
      expect(h.host.count('trackEvent'), 1);
    });
  });

  group('tracking after start', () {
    test('passes events straight through', () async {
      final h = Harness();
      await h.initializeAndStart();

      expect(await h.adshift.trackEvent('e', values: {'ok': true}), succeeds);
      expect(await h.adshift.trackEvent('e'), succeeds);

      expect(h.host.argumentsOf('trackEvent'), [
        [
          'e',
          {'ok': true},
        ],
        ['e', <String, Object?>{}],
      ]);
      expect(h.errors, isEmpty);
    });

    test('carries the platform error in the result', () async {
      final h = Harness();
      await h.initializeAndStart();

      h.host.onTrack = () async => ErrorMessage(
        code: ErrorCodeMessage.optedOut,
        message: 'disabled',
        nativeCode: '12',
      );
      final declined = await h.adshift.trackEvent('e');
      expect(declined, failsWith(AdshiftErrorCode.optedOut));
      expect(declined.error!.message, 'disabled');
      expect(declined.error!.nativeCode, '12');
      expect(await purchase(h), failsWith(AdshiftErrorCode.optedOut));
      expect(await adRevenue(h), failsWith(AdshiftErrorCode.optedOut));

      h.host.failure = StateError('plain');
      final thrown = await h.adshift.trackEvent('e');
      expect(thrown, failsWith(AdshiftErrorCode.unknown));
      expect(thrown.error!.message, contains('plain'));
      // The caller has the result; onError is for calls that return nothing.
      expect(h.errors, isEmpty);
    });

    test('validates the event name and values', () async {
      final h = Harness();
      await h.initializeAndStart();

      for (final answer in [
        h.adshift.trackEvent(''),
        h.adshift.trackEvent('  '),
        h.adshift.trackEvent('e', values: {'nested': <String, Object>{}}),
        h.adshift.trackEvent('e', values: {'list': <Object>[]}),
        h.adshift.trackEvent('e', values: {'when': DateTime(2026)}),
        h.adshift.trackEvent('e', values: {'n': double.nan}),
        h.adshift.trackEvent('e', values: {'n': double.infinity}),
      ]) {
        expect(await answer, failsWith(AdshiftErrorCode.invalidArgument));
      }
      expect(h.host.count('trackEvent'), 0);

      expect(
        await h.adshift.trackEvent('e', values: {'s': 'x', 'i': 1, 'd': 1.5}),
        succeeds,
      );
    });

    test('leaves the names app_open and app_install to the SDK', () async {
      final h = Harness();
      await h.initializeAndStart();

      // A session the app reports itself.
      expect(await h.adshift.trackEvent('app_open'), succeeds);

      h.host.onTrack = () async => ErrorMessage(
        code: ErrorCodeMessage.invalidArgument,
        message: 'reserved',
        nativeCode: '52',
      );
      final refused = await h.adshift.trackEvent(' App_Install ');

      expect(refused, failsWith(AdshiftErrorCode.invalidArgument));
      expect(refused.error!.message, 'reserved');
      expect(h.host.argumentsOf('trackEvent').map((call) => call.first), [
        'app_open',
        ' App_Install ',
      ]);
    });

    test('names the value that was refused', () async {
      final h = Harness();
      await h.initializeAndStart();

      final result = await h.adshift.trackEvent(
        'e',
        values: {'when': Object()},
      );

      expect(result.error!.message, contains('values.when'));
    });

    test('validates purchases', () async {
      final h = Harness();
      await h.initializeAndStart();

      for (final answer in [
        purchase(h, productId: ''),
        purchase(h, revenue: -1),
        purchase(h, revenue: double.nan),
        purchase(h, currency: ''),
        purchase(h, transactionId: ' '),
      ]) {
        expect(await answer, failsWith(AdshiftErrorCode.invalidArgument));
      }
      expect(h.host.count('trackPurchase'), 0);

      expect(await purchase(h, revenue: 0), succeeds);
      expect(h.host.argumentsOf('trackPurchase').single, [
        'p',
        0.0,
        'USD',
        't',
      ]);
    });

    test('validates ad revenue and forwards the optional fields', () async {
      final h = Harness();
      await h.initializeAndStart();

      for (final answer in [
        adRevenue(h, monetizationNetwork: ''),
        adRevenue(h, monetizationNetwork: '  '),
        adRevenue(h, revenue: 0),
        adRevenue(h, revenue: -0.1),
        adRevenue(h, revenue: double.infinity),
        adRevenue(h, revenue: double.nan),
        adRevenue(h, currency: ''),
        adRevenue(h, currency: '   '),
        adRevenue(h, additionalParameters: {'deep': <Object>[]}),
      ]) {
        expect(await answer, failsWith(AdshiftErrorCode.invalidArgument));
      }
      expect(h.host.count('logAdRevenue'), 0);

      expect(
        await adRevenue(
          h,
          adUnitId: 'unit',
          precision: 'exact',
          additionalParameters: {'placement': 'home'},
        ),
        succeeds,
      );
      expect(
        h.host.argumentsOf('logAdRevenue').single.single,
        AdRevenueMessage(
          monetizationNetwork: 'admob',
          mediationNetwork: 'google_admob',
          currency: 'USD',
          revenue: 0.5,
          adUnitId: 'unit',
          precision: 'exact',
          additionalParameters: {'placement': 'home'},
        ),
      );
    });

    test('sends every mediation network under its wire name', () async {
      final h = Harness();
      await h.initializeAndStart();

      for (final network in AdshiftMediationNetwork.values) {
        await h.adshift.logAdRevenue(
          monetizationNetwork: 'admob',
          mediationNetwork: network,
          currency: 'USD',
          revenue: 0.5,
        );
      }

      expect(
        h.host
            .argumentsOf('logAdRevenue')
            .map((call) => (call.single as AdRevenueMessage).mediationNetwork),
        AdshiftMediationNetwork.values.map((network) => network.wireName),
      );
    });

    test('requires a three-letter currency for ad revenue', () async {
      final h = Harness();
      await h.initializeAndStart();

      expect(
        await adRevenue(h, currency: 'US'),
        failsWith(AdshiftErrorCode.invalidArgument),
      );
      expect(
        await adRevenue(h, currency: 'DOLLAR'),
        failsWith(AdshiftErrorCode.invalidArgument),
      );
      expect(h.host.count('logAdRevenue'), 0);
      expect(await adRevenue(h, currency: 'USD'), succeeds);
    });

    test('passes on ad revenue of any amount, without a warning', () async {
      final h = Harness();
      await h.initializeAndStart();

      expect(await adRevenue(h, revenue: 15), succeeds);
      expect(await adRevenue(h, currency: 'KRW', revenue: 12000), succeeds);

      expect(h.logs, isEmpty);
      expect(
        h.host
            .argumentsOf('logAdRevenue')
            .map((call) => (call.single as AdRevenueMessage).revenue),
        [15, 12000],
      );
    });
  });
}
