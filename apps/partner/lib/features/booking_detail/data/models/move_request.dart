import '../../../../shared/availability/availability_repository.dart';

/// Where a booking moves to. Date and time are always sent: the API only checks for clashes when
/// it has them.
class MoveRequest {
  const MoveRequest({required this.date, required this.startMinute, this.staffId});

  final DateTime date;
  final int startMinute;

  /// Only when the specialist changes.
  final String? staffId;

  Map<String, dynamic> toJson() => {
    'new_date': apiDate(date),
    'new_start_time':
        '${(startMinute ~/ 60).toString().padLeft(2, '0')}:${(startMinute % 60).toString().padLeft(2, '0')}',
    'new_staff_id': ?staffId,
  };

  @override
  bool operator ==(Object other) =>
      other is MoveRequest && other.date == date && other.startMinute == startMinute && other.staffId == staffId;

  @override
  int get hashCode => Object.hash(date, startMinute, staffId);
}
