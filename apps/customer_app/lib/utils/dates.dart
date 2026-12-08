/// Small date formatting for the activity screens (24-hour, South African
/// day-month order).
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthShort(DateTime d) => _months[d.month - 1];

String clockTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// e.g. `8 Dec, 13:03`.
String dayAndTime(DateTime d) => '${d.day} ${monthShort(d)}, ${clockTime(d)}';
