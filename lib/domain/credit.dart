/// Credit-ledger helpers. Pure Dart. (Licence: domain/licence.dart.)

/// Balance from ledger amounts: positive entries are credit taken,
/// negative entries are repayments. Positive result = still owed.
int creditBalance(Iterable<int> amounts) =>
    amounts.fold(0, (sum, amount) => sum + amount);

/// Whole days between [oldestUnpaid] and [now], by calendar date.
/// Returns 0 when the debt is not yet a day old or lies in the future.
int daysOverdue(DateTime oldestUnpaid, DateTime now) {
  final from = DateTime(oldestUnpaid.year, oldestUnpaid.month, oldestUnpaid.day);
  final to = DateTime(now.year, now.month, now.day);
  final days = to.difference(from).inDays;
  return days < 0 ? 0 : days;
}

/// Human aging bucket for a debt that is [days] old.
String agingLabel(int days, bool en) {
  if (days <= 0) return en ? 'Today' : 'ဒီနေ့';
  if (days <= 7) return en ? '1-7 days' : '1-7 ရက်';
  if (days <= 30) return en ? '8-30 days' : '8-30 ရက်';
  if (days <= 60) return en ? '31-60 days' : '31-60 ရက်';
  if (days <= 90) return en ? '61-90 days' : '61-90 ရက်';
  return en ? 'Over 90 days' : 'ရက် 90 ကျော်';
}
