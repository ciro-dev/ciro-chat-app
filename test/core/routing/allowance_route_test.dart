import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('allowanceRouteFor (push tap routing)', () {
    test('a failed payout opens the child, where Pay now shows (US3)', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.payoutFailed',
          'childId': 'c1',
        }, FamilyRole.parent),
        '/wallet/children/c1',
      );
    });

    test('a payout reminder with a child opens that child', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.payoutReminder',
          'childId': 'c9',
        }, FamilyRole.parent),
        '/wallet/children/c9',
      );
    });

    test('a payout push without a child id falls back to the wallet', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.payoutFailed',
        }, FamilyRole.parent),
        AppRouterName.wallet,
      );
      expect(
        allowanceRouteFor({
          'type': 'allowance.payoutReminder',
          'childId': '',
        }, FamilyRole.parent),
        AppRouterName.wallet,
      );
    });

    test('a child always lands on the allowance home (FR-076)', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.payoutFailed',
          'childId': 'c1',
        }, FamilyRole.child),
        AppRouterName.wallet,
      );
    });

    test(
      'a request opens the request sheet: 2 taps to answer, also the Android path (FR-053, SC-003)',
      () {
        expect(
          allowanceRouteFor({
            'type': 'allowance.requestCreated',
            'childId': 'c1',
            'requestId': 'r42',
          }, FamilyRole.parent),
          '/wallet/children/requests/r42',
        );
      },
    );

    test(
      'a request push without a request id falls back to that child, then to the wallet',
      () {
        expect(
          allowanceRouteFor({
            'type': 'allowance.requestCreated',
            'childId': 'c1',
          }, FamilyRole.parent),
          '/wallet/children/c1',
        );
        expect(
          allowanceRouteFor({
            'type': 'allowance.requestCreated',
          }, FamilyRole.parent),
          AppRouterName.wallet,
        );
      },
    );

    test('a purchase push opens that child (US7)', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.purchase',
          'childId': 'c1',
        }, FamilyRole.parent),
        '/wallet/children/c1',
      );
    });

    test(
      'any other parent allowance push that names a child opens that child',
      () {
        for (final type in [
          'allowance.topUp',
          'allowance.payoutPaid',
          'allowance.cardPaused',
          'allowance.requestResolved',
        ]) {
          expect(
            allowanceRouteFor({
              'type': type,
              'childId': 'c1',
            }, FamilyRole.parent),
            '/wallet/children/c1',
            reason: type,
          );
        }
      },
    );

    test('a push without a child id opens the wallet', () {
      expect(
        allowanceRouteFor({'type': 'allowance.purchase'}, FamilyRole.parent),
        AppRouterName.wallet,
      );
      expect(
        allowanceRouteFor(const {}, FamilyRole.parent),
        AppRouterName.wallet,
      );
    });

    test('a child never lands on a parent screen, even for a request push', () {
      expect(
        allowanceRouteFor({
          'type': 'allowance.requestCreated',
          'childId': 'c1',
          'requestId': 'r42',
        }, FamilyRole.child),
        AppRouterName.wallet,
      );
    });

    test(
      'a role of none (just unlinked) opens the wallet for a push without a child',
      () {
        expect(
          allowanceRouteFor({'type': 'allowance.unlinked'}, FamilyRole.none),
          AppRouterName.wallet,
        );
      },
    );

    test('request and transaction paths are built and encoded correctly', () {
      expect(
        AppRouterName.walletRequestPath('r1'),
        '/wallet/children/requests/r1',
      );
      expect(
        AppRouterName.walletRequestPath('a b/c'),
        '/wallet/children/requests/a%20b%2Fc',
      );
      expect(
        AppRouterName.walletChildTransactionsPath('c1'),
        '/wallet/children/c1/transactions',
      );
      expect(
        AppRouterName.walletAllowanceTransactions,
        '/wallet/allowance/transactions',
      );
      expect(AppRouterName.walletAllowanceRequest, '/wallet/allowance/request');
    });

    test(
      'static children routes are distinct from the :childId pattern (they are declared above it)',
      () {
        expect(AppRouterName.walletRequests, '/wallet/children/requests');
        expect(
          AppRouterName.walletRequest,
          '/wallet/children/requests/:requestId',
        );
        expect(AppRouterName.walletChildrenAdd, '/wallet/children/add');
        expect(AppRouterName.walletChildDetail, '/wallet/children/:childId');
      },
    );

    test(
      'the simulator route is a static path that cannot clash with a child id',
      () {
        expect(
          AppRouterName.walletDevSimulator,
          '/wallet/dev/allowance-simulator',
        );
      },
    );
  });
}
