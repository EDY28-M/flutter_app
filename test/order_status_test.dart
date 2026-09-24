import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/utils/order_status.dart';

/// All 13 values of the backend's `order_status_type` enum.
const _allStatuses = [
  'created',
  'pending_store_acceptance',
  'accepted_by_store',
  'rejected_by_store',
  'preparing',
  'ready_for_pickup',
  'rider_assigned',
  'picked_up',
  'on_the_way',
  'delivered',
  'cancelled',
  'failed_delivery',
  'returned_to_store',
];

void main() {
  test('statusLabel covers all 13 statuses with a non-empty Spanish label', () {
    for (final status in _allStatuses) {
      final label = statusLabel(status);
      expect(label, isNotEmpty, reason: 'missing label for "$status"');
      expect(
        label,
        isNot(status),
        reason: 'label for "$status" fell back to the raw value',
      );
    }
  });

  test('statusLabel falls back to the raw value for an unknown status', () {
    expect(statusLabel('some_future_status'), 'some_future_status');
  });

  test('isTerminalFailure is true only for cancelled/rejected/returned', () {
    const failures = {'cancelled', 'rejected_by_store', 'returned_to_store'};
    for (final status in _allStatuses) {
      expect(
        isTerminalFailure(status),
        failures.contains(status),
        reason: 'isTerminalFailure("$status") mismatch',
      );
    }
  });

  test('isTerminalSuccess is true only for delivered', () {
    for (final status in _allStatuses) {
      expect(
        isTerminalSuccess(status),
        status == 'delivered',
        reason: 'isTerminalSuccess("$status") mismatch',
      );
    }
  });

  test('isRetryableFailure is true only for failed_delivery', () {
    for (final status in _allStatuses) {
      expect(
        isRetryableFailure(status),
        status == 'failed_delivery',
        reason: 'isRetryableFailure("$status") mismatch',
      );
    }
  });

  test('statusStep maps every non-terminal-failure status to 0-3', () {
    const expected = {
      'created': 0,
      'pending_store_acceptance': 0,
      'accepted_by_store': 1,
      'preparing': 1,
      'ready_for_pickup': 1,
      'rider_assigned': 2,
      'picked_up': 2,
      'on_the_way': 2,
      'failed_delivery': 2,
      'delivered': 3,
    };
    expected.forEach((status, step) {
      expect(
        statusStep(status),
        step,
        reason: 'statusStep("$status") mismatch',
      );
    });
  });

  test('statusStep returns null for terminal-failure statuses', () {
    for (final status in [
      'cancelled',
      'rejected_by_store',
      'returned_to_store',
    ]) {
      expect(
        statusStep(status),
        isNull,
        reason: 'statusStep("$status") should be null',
      );
    }
  });

  test('statusColor and statusIcon are defined for every status', () {
    for (final status in _allStatuses) {
      // Just exercising the full switch for every value; a missing case
      // would throw inside the function.
      expect(statusColor(status), isNotNull);
      expect(statusIcon(status), isNotNull);
    }
  });
}
