/// Burmese-first UI strings. [en] false = Myanmar (default), true = English.
class Strings {
  final bool en;
  const Strings(this.en);
  factory Strings.of(String lang) => Strings(lang == 'en');

  String _t(String my, String enText) => en ? enText : my;

  String get appName => _t('Mm Shop POS', 'Mm Shop POS');
  String get dashboard => _t('ပင်မစာမျက်နှာ', 'Dashboard');
  String get pos => _t('အရောင်း (POS)', 'POS');
  String get products => _t('ကုန်ပစ္စည်း', 'Products');
  String get stock => _t('လက်ကျန် / အဝင်', 'Stock');
  String get customers => _t('ဖောက်သည်', 'Customers');
  String get suppliers => _t('ပစ္စည်းသွင်းသူ', 'Suppliers');
  String get sales => _t('အရောင်းမှတ်တမ်း', 'Sales');
  String get reports => _t('အစီရင်ခံစာ', 'Reports');
  String get settings => _t('ဆက်တင်', 'Settings');
  String get more => _t('နောက်ထပ်', 'More');
  // Short labels for the 5-item bottom navigation (single line).
  String get navHome => _t('ပင်မ', 'Home');
  String get navPos => _t('အရောင်း', 'POS');
  String get navProducts => _t('ကုန်ပစ္စည်း', 'Products');
  String get navReports => _t('စာရင်း', 'Reports');
  String get navMore => _t('နောက်ထပ်', 'More');
  String get cashSales => _t('လက်ငင်း အရောင်း', 'Cash sales');
  String get cashExpenses => _t('လက်ငင်း ကုန်ကျစရိတ်', 'Cash expenses');
  String get cashRefunds => _t('လက်ငင်း ပြန်အမ်း', 'Cash refunds');
  String get search => _t('ရှာပါ', 'Search');
  String get searchHint =>
      _t('အမည် သို့မဟုတ် ဘားကုဒ် ရှာပါ', 'Search name or barcode');
  String get barcode => _t('ဘားကုဒ်', 'Barcode');
  String get scanBarcode => _t('ဘားကုဒ် စကင်ဖတ်ပါ', 'Scan barcode');
  String get cart => _t('ဈေးခြင်း', 'Cart');
  String get checkout => _t('ငွေရှင်းမည်', 'Checkout');
  String get total => _t('စုစုပေါင်း', 'Total');
  String get subtotal => _t('အခွန်မပါ စုစုပေါင်း', 'Subtotal');
  String get discount => _t('လျှော့ဈေး', 'Discount');
  String get tax => _t('အခွန်', 'Tax');
  String get paid => _t('ပေးငွေ', 'Paid');
  String get change => _t('အမ်းငွေ', 'Change');
  String get cash => _t('လက်ငင်း', 'Cash');
  String get credit => _t('အကြွေး', 'Credit');
  String get add => _t('ထည့်ပါ', 'Add');
  String get edit => _t('ပြင်ပါ', 'Edit');
  String get delete => _t('ဖျက်ပါ', 'Delete');
  String get save => _t('သိမ်းပါ', 'Save');
  String get cancel => _t('မလုပ်တော့ပါ', 'Cancel');
  String get confirm => _t('အတည်ပြုပါ', 'Confirm');
  String get close => _t('ပိတ်ပါ', 'Close');
  String get done => _t('ပြီးပါပြီ', 'Done');
  String get yes => _t('ဟုတ်ကဲ့', 'Yes');
  String get no => _t('မဟုတ်ပါ', 'No');
  String get todaySales => _t('ယနေ့ အရောင်း', "Today's sales");
  String get profit => _t('အမြတ် (ခန့်မှန်း)', 'Profit (estimate)');
  String get saleCount => _t('အရောင်း အကြိမ်ရေ', 'Number of sales');
  String get lowStock => _t('လက်ကျန်နည်း', 'Low stock');
  String get expiring => _t('သက်တမ်းကုန်ခါနီး', 'Expiring soon');
  String get creditOutstanding => _t('ရရန်ရှိ အကြွေး', 'Credit outstanding');
  String get supplierOwed => _t('ပေးရန်ရှိ', 'Owed to suppliers');
  String get stockValue => _t('လက်ကျန် တန်ဖိုး', 'Stock value');
  String get name => _t('အမည်', 'Name');
  String get nameEn => _t('အင်္ဂလိပ် အမည်', 'English name');
  String get phone => _t('ဖုန်း', 'Phone');
  String get address => _t('လိပ်စာ', 'Address');
  String get category => _t('အမျိုးအစား', 'Category');
  String get allCategories => _t('အမျိုးအစား အားလုံး', 'All categories');
  String get costPrice => _t('ဝယ်ဈေး', 'Cost price');
  String get retailPrice => _t('လက်လီဈေး', 'Retail price');
  String get wholesalePrice => _t('လက်ကားဈေး', 'Wholesale price');
  String get wholesale => _t('လက်ကား', 'Wholesale');
  String get retail => _t('လက်လီ', 'Retail');
  String get price => _t('ဈေးနှုန်း', 'Price');
  String get qty => _t('အရေအတွက်', 'Quantity');
  String get unit => _t('ယူနစ်', 'Unit');
  String get baseUnit => _t('အခြေခံ ယူနစ်', 'Base unit');
  String get units => _t('အခြား ယူနစ်များ', 'Other units');
  String get unitName =>
      _t('ယူနစ် အမည် (ဥပမာ ဒါဇင်)', 'Unit name (e.g. dozen)');
  String get unitFactor => _t('အခြေခံ ယူနစ် အရေအတွက်', 'Base units per unit');
  String get stockQty => _t('လက်ကျန် အရေအတွက်', 'Stock quantity');
  String get lowStockThreshold =>
      _t('လက်ကျန်နည်း သတိပေး ပမာဏ', 'Low-stock alert at');
  String get expiryDate => _t('သက်တမ်းကုန် ရက်', 'Expiry date');
  String get variant => _t('အမျိုးကွဲ (အရွယ်/အရောင်)', 'Variant (size/colour)');
  String get active => _t('ရောင်းချနေသည်', 'Active');
  String get inactive => _t('မရောင်းတော့ပါ', 'Inactive');
  String get sample => _t('နမူနာ', 'Sample');
  String get sampleData => _t('နမူနာ ဒေတာ', 'Sample data');
  String get sampleDataNote => _t(
    'နမူနာ ဒေတာ ပါဝင်နေသည်။ စတင်အသုံးပြုရန် ဖျက်နိုင်ပါသည်။',
    'Sample data is present. Clear it before real use.',
  );
  String get clearSampleData => _t('နမူနာ ဒေတာ ဖျက်ပါ', 'Clear sample data');
  String get noData => _t('ဒေတာ မရှိသေးပါ', 'No data yet');
  String get loading => _t('ဖွင့်နေသည်…', 'Loading…');
  String get error => _t('အမှားတစ်ခု ဖြစ်သွားသည်', 'Something went wrong');
  String get retry => _t('ထပ်စမ်းပါ', 'Retry');
  String get refresh => _t('ပြန်ဖွင့်ပါ', 'Refresh');
  String get login => _t('ဝင်ပါ', 'Sign in');
  String get logout => _t('ထွက်ပါ', 'Sign out');
  String get enterPin => _t('PIN နံပါတ် ရိုက်ပါ', 'Enter your PIN');
  String get wrongPin =>
      _t('PIN မှားနေသည်။ ထပ်စမ်းပါ။', 'Wrong PIN. Try again.');
  String get samplePinHint => _t(
    'နမူနာ PIN — ဆိုင်ရှင်: 1234 · ငွေကိုင်: 1111',
    'Sample PINs — Owner: 1234 · Cashier: 1111',
  );
  String get owner => _t('ဆိုင်ရှင်', 'Owner');
  String get cashier => _t('ငွေကိုင်', 'Cashier');
  String get staff => _t('ဝန်ထမ်း', 'Staff');
  String get role => _t('ရာထူး', 'Role');
  String get pin => _t('PIN', 'PIN');
  String get paymentMethod => _t('ငွေပေးချေ နည်း', 'Payment method');
  String get customer => _t('ဖောက်သည်', 'Customer');
  String get walkInCustomer => _t('သာမန် ဖောက်သည်', 'Walk-in customer');
  String get selectCustomer => _t('ဖောက်သည် ရွေးပါ', 'Select customer');
  String get creditNeedsCustomer =>
      _t('အကြွေးအတွက် ဖောက်သည် ရွေးရမည်', 'Credit needs a customer');
  String get creditLimit => _t('အကြွေး ကန့်သတ် ပမာဏ', 'Credit limit');
  String get balance => _t('လက်ကျန်', 'Balance');
  String get takeCredit => _t('အကြွေး ယူပါ', 'Give credit');
  String get repay => _t('အကြွေး ဆပ်ပါ', 'Repay');
  String get ledger => _t('မှတ်တမ်း', 'Ledger');
  String get note => _t('မှတ်ချက်', 'Note');
  String get amount => _t('ပမာဏ', 'Amount');
  String get date => _t('ရက်စွဲ', 'Date');
  String get receipt => _t('ပြေစာ', 'Receipt');
  String get receiptNo => _t('ပြေစာ နံပါတ်', 'Receipt no.');
  String get print => _t('ပုံနှိပ်ပါ', 'Print');
  String get sharePdf => _t('PDF မျှဝေပါ', 'Share PDF');
  String get holdCart => _t('ဈေးခြင်း ခဏသိမ်းပါ', 'Hold cart');
  String get heldCarts => _t('သိမ်းထားသော ဈေးခြင်းများ', 'Held carts');
  String get resume => _t('ပြန်ယူပါ', 'Resume');
  String get cartEmpty => _t('ဈေးခြင်း ဗလာ ဖြစ်နေသည်', 'Cart is empty');
  String get addToCart => _t('ဈေးခြင်းထဲ ထည့်ပါ', 'Add to cart');
  String get notFound => _t('မတွေ့ပါ', 'Not found');
  String get productNotFound => _t('ကုန်ပစ္စည်း မတွေ့ပါ', 'Product not found');
  String get insufficientStock => _t('လက်ကျန် မလောက်ပါ', 'Not enough stock');
  String get overrideStock => _t(
    'လက်ကျန်ထက် များနေသည်။ ဆက်ရောင်းမလား?',
    'Quantity is more than stock. Sell anyway?',
  );
  String get quickCash => _t('ငွေသား အမြန်', 'Quick cash');
  String get exact => _t('အတိအကျ', 'Exact');
  String get discountPercent => _t('လျှော့ဈေး %', 'Discount %');
  String get discountAmount => _t('လျှော့ဈေး ပမာဏ', 'Discount amount');
  String get refund => _t('ငွေပြန်အမ်းပါ', 'Refund');
  String get voidSale => _t('အရောင်း ပယ်ဖျက်ပါ', 'Void sale');
  String get completed => _t('ပြီးဆုံး', 'Completed');
  String get refunded => _t('ငွေပြန်အမ်းပြီး', 'Refunded');
  String get voided => _t('ပယ်ဖျက်ပြီး', 'Voided');
  String get reason => _t('အကြောင်းရင်း', 'Reason');
  String get today => _t('ယနေ့', 'Today');
  String get thisWeek => _t('ဒီအပတ်', 'This week');
  String get thisMonth => _t('ဒီလ', 'This month');
  String get customRange => _t('ရက် ရွေးပါ', 'Custom range');
  String get all => _t('အားလုံး', 'All');
  String get dailyClose => _t('နေ့စဉ် စာရင်းပိတ်', 'Daily close');
  String get cashExpected => _t('လက်ငင်း ရှိရမည်', 'Cash expected');
  String get cashCounted => _t('ရေတွက်ရသော လက်ငင်း', 'Cash counted');
  String get difference => _t('ကွာခြားမှု', 'Difference');
  String get creditGiven => _t('ပေးသော အကြွေး', 'Credit given');
  String get refunds => _t('ငွေပြန်အမ်း', 'Refunds');
  String get byPaymentMethod => _t('ငွေပေးချေ နည်းအလိုက်', 'By payment method');
  String get topProducts => _t('အရောင်းရဆုံး ကုန်ပစ္စည်း', 'Top products');
  String get monthlySummary => _t('လစဉ် အကျဉ်းချုပ်', 'Monthly summary');
  String get rangeSummary => _t('ကာလ အကျဉ်းချုပ်', 'Range summary');
  String get exportCsv => _t('CSV ထုတ်ပါ', 'Export CSV');
  String get importCsv => _t('CSV သွင်းပါ', 'Import CSV');
  String get purchaseIn => _t('ကုန်ပစ္စည်း အဝင်', 'Purchase in');
  String get purchases => _t('အဝင် မှတ်တမ်း', 'Purchases');
  String get movements => _t('လက်ကျန် အပြောင်းအလဲ', 'Stock movements');
  String get adjustStock => _t('လက်ကျန် ပြင်ပါ', 'Adjust stock');
  String get deltaQty => _t('ပြောင်းလဲမည့် အရေအတွက် (+/-)', 'Change (+/-)');
  String get supplier => _t('ပစ္စည်းသွင်းသူ', 'Supplier');
  String get selectSupplier => _t('ပစ္စည်းသွင်းသူ ရွေးပါ', 'Select supplier');
  String get paySupplier => _t('ငွေ ပေးချေပါ', 'Pay supplier');
  String get owed => _t('ပေးရန်ရှိ', 'Owed');
  String get shopName => _t('ဆိုင် အမည်', 'Shop name');
  String get shopInfo => _t('ဆိုင် အချက်အလက်', 'Shop info');
  String get receiptHeader => _t('ပြေစာ အပေါ်စာ', 'Receipt header');
  String get receiptFooter => _t('ပြေစာ အောက်စာ', 'Receipt footer');
  String get taxPercent => _t('အခွန် %', 'Tax %');
  String get currencyLabel => _t('ငွေကြေး အမည်', 'Currency label');
  String get language => _t('ဘာသာစကား', 'Language');
  String get myanmar => _t('မြန်မာ', 'Myanmar');
  String get english => _t('English', 'English');
  String get backup => _t('အရန်သိမ်း (Backup)', 'Backup');
  String get backupExport => _t('Backup ထုတ်ပါ', 'Export backup');
  String get backupRestore => _t('Backup ပြန်သွင်းပါ', 'Restore backup');
  String get lastBackup => _t('နောက်ဆုံး Backup', 'Last backup');
  String get never => _t('မလုပ်ရသေးပါ', 'Never');
  String get backupReminder => _t(
    'Backup မလုပ်တာ ကြာပါပြီ။ အခု Backup ထုတ်ပါ။',
    'No recent backup. Export one now.',
  );
  String get backupDone => _t('Backup ထုတ်ပြီးပါပြီ', 'Backup exported');
  String get restoreDone => _t('Backup ပြန်သွင်းပြီးပါပြီ', 'Backup restored');
  String get restoreWarning => _t(
    'လက်ရှိ ဒေတာအားလုံး Backup ဖိုင်ထဲက ဒေတာဖြင့် အစားထိုးမည်။ ဆက်လုပ်မလား?',
    'All current data will be replaced by the backup. Continue?',
  );
  String get paymentReference => _t(
    'ငွေလွှဲ မှတ်ချက် (နောက်ဆုံး ၄ လုံး၊ မဖြစ်မနေ မဟုတ်)',
    'Payment reference (last 4 digits, optional)',
  );
  String get backupRollback => _t(
    'Restore မလုပ်ခင် ဒေတာ ပြန်ယူပါ',
    'Roll back to before last restore',
  );
  String get backupInvalid => _t(
    'ဒီ Backup ဖိုင် မမှန်ပါ (Mm Shop backup မဟုတ် / ပျက်နေသည်)',
    'Not a valid Mm Shop backup file',
  );
  String get exportCreditCsv => _t('အကြွေး CSV ထုတ်ပါ', 'Export credit CSV');
  String get exportStockCsv => _t('လက်ကျန် CSV ထုတ်ပါ', 'Export stock CSV');
  String get auditLog => _t('လုပ်ဆောင်ချက် မှတ်တမ်း', 'Audit log');
  String get licence => _t('လိုင်စင်', 'Licence');
  String get licenceKey => _t('လိုင်စင် သော့', 'Licence key');
  String get licenceNote => _t(
    'တစ်သက်သာ လိုင်စင် — 1 device 1 key၊ အင်တာနက် မလိုပါ။ Device code ကို ပို့ပြီး key တောင်းပါ။',
    'Lifetime licence — 1 device 1 key, no internet needed. Send your Device code to get a key.',
  );
  String get deviceCode => _t('Device code', 'Device code');
  String get copy => _t('ကူးပါ', 'Copy');
  String get copied => _t('ကူးပြီးပါပြီ', 'Copied');
  String get activate => _t('Activate လုပ်ပါ', 'Activate');
  String get licenceActivated =>
      _t('လိုင်စင် Activate ပြီးပါပြီ ✓', 'Licence activated ✓');
  String get licenceValid => licenceActivated;
  String get licenceInvalid =>
      _t('လိုင်စင် key မမှန်ပါ', 'Licence key is not valid');
  String get licenceWrongDevice => _t(
    'ဒီ key က တခြား device အတွက်ပါ — ဒီ Device code နဲ့ key အသစ် တောင်းပါ',
    'This key is for another device — request a new key for this Device code',
  );
  String get about => _t('အကြောင်း', 'About');
  String get version => _t('ဗားရှင်း', 'Version');
  String get offlineNote => _t(
    'အင်တာနက် မလိုဘဲ အလုပ်လုပ်သည်။ ဒေတာ ဒီစက်ထဲမှာပဲ ရှိသည်။',
    'Works fully offline. Data stays on this device.',
  );
  String get ownerOnly => _t('ဆိုင်ရှင်သာ လုပ်နိုင်သည်', 'Owner only');
  String get deleteConfirm => _t('ဖျက်မှာ သေချာလား?', 'Delete for sure?');
  String get saved => _t('သိမ်းပြီးပါပြီ', 'Saved');
  String get deleted => _t('ဖျက်ပြီးပါပြီ', 'Deleted');
  String get required => _t('ဖြည့်ရမည်', 'Required');
  String get invalidNumber => _t('နံပါတ် မမှန်ပါ', 'Invalid number');
  String get overdue => _t('ကျော်လွန်', 'Overdue');
  String get addProduct => _t('ကုန်ပစ္စည်း ထည့်ပါ', 'Add product');
  String get editProduct => _t('ကုန်ပစ္စည်း ပြင်ပါ', 'Edit product');
  String get addCustomer => _t('ဖောက်သည် ထည့်ပါ', 'Add customer');
  String get addSupplier => _t('ပစ္စည်းသွင်းသူ ထည့်ပါ', 'Add supplier');
  String get addStaff => _t('ဝန်ထမ်း ထည့်ပါ', 'Add staff');
  String get addCategory => _t('အမျိုးအစား ထည့်ပါ', 'Add category');
  String get categories => _t('အမျိုးအစားများ', 'Categories');
  String get saleDetail => _t('အရောင်း အသေးစိတ်', 'Sale detail');
  String get actor => _t('လုပ်သူ', 'By');
  String get cameraNotAvailable => _t(
    'ဒီ device မှာ ကင်မရာ စကင် မရပါ။ ဘားကုဒ်ကို လက်ဖြင့် ရိုက်ထည့်ပါ။',
    'Camera scan is not available on this device. Type the barcode manually.',
  );
  String get torch => _t('ဓာတ်မီး', 'Torch');
  String get cameraPermission => _t(
    'ကင်မရာ ခွင့်ပြုချက် လိုအပ်သည်။ ဆက်တင်ထဲတွင် ခွင့်ပြုပါ။',
    'Camera permission is needed. Allow it in system settings.',
  );
  String get holdName => _t('ဈေးခြင်း အမည်', 'Cart name');
  String get selectUnit => _t('ယူနစ် ရွေးပါ', 'Select unit');
  String get editPrice => _t('ဈေးနှုန်း ပြင်ပါ', 'Edit price');
  String get remainingCredit => _t('အကြွေး ကျန်', 'Credit remaining');
  String get year => _t('နှစ်', 'Year');
  String get month => _t('လ', 'Month');
  // --- Expenses / net profit ---
  String get expenses => _t('ကုန်ကျစရိတ်', 'Expenses');
  String get addExpense => _t('ကုန်ကျစရိတ် ထည့်ပါ', 'Add expense');
  String get expenseCategory =>
      _t('ကုန်ကျစရိတ် အမျိုးအစား', 'Expense category');
  String get expenseCategoryHint => _t(
    'ဥပမာ ဆိုင်ငှားခ၊ လစာ၊ မီးဖိုး (ကိုယ်တိုင်လည်း ရေးနိုင်သည်)',
    'e.g. Rent, Salary, Electricity (or type your own)',
  );
  String get monthExpenses => _t('ဒီလ ကုန်ကျစရိတ်', "This month's expenses");
  String get todayExpenses => _t('ယနေ့ ကုန်ကျစရိတ်', "Today's expenses");
  String get byCategory => _t('အမျိုးအစား အလိုက်', 'By category');
  String get grossProfit => _t('အမြတ် (စရိတ်မနုတ်)', 'Gross profit');
  String get netProfit => _t('အသားတင် အမြတ်', 'Net profit');
  // --- Split payment / loyalty ---
  String get splitPayment => _t('ငွေပေးချေ ခွဲပါ', 'Split payment');
  String get firstPayment => _t('ပထမ ငွေပေးချေ', 'First payment');
  String get secondPayment => _t('ဒုတိယ ငွေပေးချေ', 'Second payment');
  String get remaining => _t('ကျန်ငွေ', 'Remaining');
  String get loyaltyPoints => _t('အမှတ် (Points)', 'Loyalty points');
  String get points => _t('အမှတ်', 'Points');
  String get redeemPoints => _t('အမှတ် သုံးပါ', 'Redeem points');
  String get pointsEarned => _t('ရသော အမှတ်', 'Points earned');
  String get pointsRedeemed => _t('သုံးသော အမှတ်', 'Points redeemed');
  String get pointsValue => _t('အမှတ် တန်ဖိုး', 'Points value');
  String get creditLimitExceeded => _t(
    'အကြွေး ကန့်သတ် ပမာဏ ကျော်နေသည်။ ရောင်း၍ မရပါ။',
    'Credit limit exceeded. Sale not allowed.',
  );
  // --- Stocktake / reorder / bulk price / labels ---
  String get stocktake => _t('လက်ကျန် ရေတွက်ပါ', 'Stocktake');
  String get countedQty => _t('ရေတွက်ရသော အရေအတွက်', 'Counted quantity');
  String get systemQty => _t('စာရင်းရှိ အရေအတွက်', 'System quantity');
  String get variance => _t('ကွာခြားမှု', 'Variance');
  String get applyStocktake => _t('ရေတွက်မှု အတည်ပြုပါ', 'Apply stocktake');
  String get stocktakeConfirm => _t(
    'ကွာခြားသော ကုန်ပစ္စည်းများ၏ လက်ကျန်ကို ရေတွက်ထားသည့်အတိုင်း ပြင်မည်။ ဆက်လုပ်မလား?',
    'Stock of changed products will be set to the counted quantity. Continue?',
  );
  String get reorder => _t('ပြန်မှာရန်', 'Reorder');
  String get suggestedQty =>
      _t('မှာရန် အကြံပြု အရေအတွက်', 'Suggested quantity');
  String get bulkPrice => _t('ဈေးနှုန်း အစုလိုက် ပြင်ပါ', 'Bulk price change');
  String get percentChange =>
      _t('ရာခိုင်နှုန်း ပြောင်းလဲမှု (+/- %)', 'Change (+/- %)');
  String get bulkPriceConfirm => _t(
    'ရွေးထားသော ကုန်ပစ္စည်းများ၏ ဈေးနှုန်းကို ပြောင်းမည်။ ဆက်လုပ်မလား?',
    'Prices of the selected products will change. Continue?',
  );
  String get productsUpdated =>
      _t('ကုန်ပစ္စည်း ပြင်ပြီးပါပြီ', 'Products updated');
  String get printLabels => _t('အညွှန်း ပုံနှိပ်ပါ', 'Print labels');
  String get shareLabels => _t('အညွှန်း မျှဝေပါ', 'Share labels');
  // --- Thermal printer ---
  String get thermalPrint => _t('Thermal ပုံနှိပ်ပါ', 'Thermal print');
  String get printerIp => _t('ပုံနှိပ်စက် IP လိပ်စာ', 'Printer IP address');
  String get printerIpHint => _t(
    'ဥပမာ 192.168.1.50 (Thermal ပုံနှိပ်စက်၊ port 9100)',
    'e.g. 192.168.1.50 (thermal printer, port 9100)',
  );
  String get testPrint => _t('စမ်းသပ် ပုံနှိပ်ပါ', 'Test print');
  String get printFailed => _t(
    'ပုံနှိပ်၍ မရပါ။ ပုံနှိပ်စက် စစ်ပါ။',
    'Printing failed. Check the printer.',
  );
  String get printDone => _t('ပုံနှိပ်ပြီးပါပြီ', 'Printed');
  String get noPrinter => _t(
    'ချိတ်ဆက်ထားသော ပုံနှိပ်စက် မရှိပါ။ ပုံနှိပ်စက် ချိတ်ပါ၊ PDF သိမ်းပါ၊ သို့မဟုတ် မျှဝေပါ။',
    'No printer is connected. Connect a printer, save the PDF, or share it.',
  );
  String get connectPrinter => _t('ပုံနှိပ်စက် ချိတ်ပါ', 'Connect printer');
  String get savePdf => _t('PDF သိမ်းပါ', 'Save PDF');
  String get printer => _t('ပုံနှိပ်စက်', 'Printer');
  String get bluetoothPrinter =>
      _t('Bluetooth ပုံနှိပ်စက်', 'Bluetooth printer');
  String get btAndroidOnly => _t(
    'Bluetooth ပုံနှိပ်စက်သည် Android တွင်သာ ရသည်',
    'Bluetooth printer is available on Android only',
  );
  String get btScan => _t('Bluetooth စက်များ ရှာပါ', 'Find Bluetooth devices');
  String get btPairedHint => _t(
    'ပုံနှိပ်စက်ကို ဖုန်း Bluetooth setting တွင် အရင် pair လုပ်ထားပါ',
    'Pair the printer in phone Bluetooth settings first',
  );
  String get btNoneFound =>
      _t('Pair လုပ်ထားသော စက် မတွေ့ပါ', 'No paired devices found');
  String get btConnected => _t('ချိတ်ဆက်ပြီး', 'Connected');
  String get btDisconnected => _t('မချိတ်ဆက်ရသေး', 'Not connected');
  String get btConnect => _t('ချိတ်ဆက်ပါ', 'Connect');
  String get btDisconnect => _t('ဖြုတ်ပါ', 'Disconnect');
  String get btOff => _t(
    'Bluetooth ပိတ်ထားသည်။ ဖွင့်ပေးပါ။',
    'Bluetooth is off. Please turn it on.',
  );
  String get btPermission => _t(
    'Bluetooth ခွင့်ပြုချက် လိုသည်။ ခွင့်ပြုပေးပါ။',
    'Bluetooth permission is needed. Please allow it.',
  );
  String get btFailed => _t(
    'Bluetooth ပုံနှိပ်စက် ချိတ်မရပါ။ စက်ဖွင့်ထားပြီး pair လုပ်ထားတာ စစ်ပါ။',
    'Could not connect to Bluetooth printer. Check it is on and paired.',
  );
  String get btConnectFailed => _t(
    'ပုံနှိပ်စက်က ချိတ်ဆက်မှု လက်မခံပါ။ စက်ဖွင့်ထားလား၊ တခြား ဖုန်း/app ချိတ်ထားလား စစ်ပြီး ထပ်စမ်းပါ။',
    'Printer refused the connection. Check it is on and not connected to another phone/app, then retry.',
  );
  String get btWriteFailed => _t(
    'ချိတ်ဆက်ပြီးမှ ပုံနှိပ်ဒေတာ ပို့မရပါ။ စက်ဖွင့်/ပိတ် ပြန်လုပ်ပြီး ထပ်စမ်းပါ။',
    'Connected, but sending print data failed. Restart the printer and retry.',
  );
  String get btTimeout => _t(
    'Bluetooth ပုံနှိပ်စက် အချိန်ကြာ၍ ရပ်လိုက်သည်။ စက်အနီးမှာ ထပ်စမ်းပါ။',
    'Bluetooth printer timed out. Move closer and retry.',
  );
  String get btPermissionPermanent => _t(
    'Bluetooth ခွင့်ပြုချက် ပိတ်ထားသည်။ ဖုန်း Setting > App > Mm Shop > Permissions မှာ Nearby devices ဖွင့်ပေးပါ။',
    'Bluetooth permission is blocked. Enable Nearby devices in phone Settings > Apps > Mm Shop > Permissions.',
  );
  String get btShowAllDevices => _t('စက်အားလုံး ပြပါ', 'Show all devices');
  String get btDiagnostics =>
      _t('ပုံနှိပ်စက် အခြေနေ စစ်ဆေးချက်', 'Printer diagnostics');
  String get btDiagSaved => _t('သိမ်းထားသော စက်', 'Saved printer');
  String get btDiagPermission => _t('ခွင့်ပြုချက်', 'Permission');
  String get btDiagBluetooth => _t('Bluetooth', 'Bluetooth');
  String get btDiagConnection => _t('ချိတ်ဆက်မှု', 'Connection');
  String get btDiagLastError => _t('နောက်ဆုံး အမှား', 'Last error');
  String get btDiagRefresh => _t('ပြန်စစ်ပါ', 'Refresh');
  String get btDiagNone => _t('မရှိပါ', 'None');
  String get btDiagOn => _t('ဖွင့်ထားသည်', 'On');
  String get btDiagOff => _t('ပိတ်ထားသည်', 'Off');
  String get btDiagTransport => _t('ချိတ်ဆက်နည်း', 'Transport');
  String get btDiagBle => _t('BLE အခြေနေ', 'BLE state');
  String get btBleNotFound => _t(
    'BLE ဖြင့် ပုံနှိပ်စက် မတွေ့ပါ။ စက်ဖွင့်ထားပြီး အနီးမှာ ထားပြီး ထပ်စမ်းပါ။',
    'Printer not found over BLE. Turn it on, keep it nearby and retry.',
  );
  String get btBleNoWritable => _t(
    'ပုံနှိပ်စက်တွင် BLE ပုံနှိပ်ရန် လမ်းကြောင်း မတွေ့ပါ။',
    'No BLE print channel found on this printer.',
  );
  String get btBleWriteFailed => _t(
    'BLE ချိတ်ဆက်ပြီးမှ ပုံနှိပ်ဒေတာ ပို့မရပါ။ စက်ဖွင့်/ပိတ် ပြန်လုပ်ပြီး ထပ်စမ်းပါ။',
    'Connected over BLE, but sending print data failed. Restart the printer and retry.',
  );
  String get last7Days => _t('နောက်ဆုံး ၇ ရက် အရောင်း', 'Last 7 days sales');
  String get newSale => _t('အရောင်း အသစ်', 'New sale');
  String get outOfStock => _t('ကုန်ပြီ', 'Out of stock');
  String get inStock => _t('ရှိသည်', 'In stock');
  String get seeAll => _t('အားလုံး ကြည့်ပါ', 'See all');
  String get showLess => _t('နည်းနည်း ပြပါ', 'Show less');
  // --- Cash drawer ---
  String get openingFloat => _t('အဖွင့် ငွေသား', 'Opening float');
  String get cashIn => _t('ငွေသား အဝင်', 'Cash in');
  String get cashOut => _t('ငွေသား အထွက်', 'Cash out');
  String get cashMovement => _t('ငွေသား အဝင်အထွက်', 'Cash movement');
  String get addCashMovement =>
      _t('ငွေသား အဝင်အထွက် ထည့်ပါ', 'Add cash movement');
  // --- Reports extras ---
  String get staffSales => _t('ဝန်ထမ်း အလိုက် အရောင်း', 'Sales by staff');
  String get slowProducts =>
      _t('အရောင်းနှေး ကုန်ပစ္စည်း', 'Slow-moving products');
  String get purchaseHistory => _t('ဝယ်ယူမှု မှတ်တမ်း', 'Purchase history');
  // --- v1.3 SAS parity ---
  String get unitsList => _t('ယူနစ်များ', 'Units');
  String get unitConversion => _t('ယူနစ် ချိတ်ဆက်မှု', 'Unit conversion');
  String get expiryList => _t('ကုန်စည် သက်တမ်းများ', 'Expiry dates');
  String get noExpiryDate => _t('သက်တမ်း မရှိပါ', 'No expire date');
  String get purchasePriceList =>
      _t('ကုန်စည် အဝယ်တန်ဖိုး', 'Purchase price list');
  String get stockValueList => _t('လက်ကျန် တန်ဖိုး စာရင်း', 'Stock value list');
  String get receivables => _t('ရရန်ရှိသည်များ', 'Receivables');
  String get payables => _t('ပေးရန်ရှိသည်များ', 'Payables');
  String get dailySales => _t('နေ့စဉ် အရောင်းစာရင်း', 'Daily sales');
  String get dailyPurchases => _t('နေ့စဉ် အဝယ်စာရင်း', 'Daily purchases');
  String get heldSales => _t('ဆိုင်းငံ့ အရောင်းစာရင်း', 'Pending / held sales');
  String get salesReport => _t('အရောင်း အစီရင်ခံစာ', 'Sales report');
  String get purchaseReport => _t('အဝယ် အစီရင်ခံစာ', 'Purchase report');
  String get profitReport => _t('အမြတ် စာရင်း', 'Profit report');
  String get allReports => _t('အစီရင်ခံစာများ', 'Reports');
  String get byProductValue =>
      _t('ကုန်ပစ္စည်း အလိုက် (တန်ဖိုး)', 'By product (value)');
  String get byProductQty =>
      _t('ကုန်ပစ္စည်း အလိုက် (အရေအတွက်)', 'By product (qty)');
  String get byCustomerValue =>
      _t('ဖောက်သည် အလိုက် (တန်ဖိုး)', 'By customer (value)');
  String get byCustomerCount =>
      _t('ဖောက်သည် အလိုက် (ဘောက်ချာ)', 'By customer (vouchers)');
  String get bySupplierValue =>
      _t('ပစ္စည်းသွင်းသူ အလိုက် (တန်ဖိုး)', 'By supplier (value)');
  String get bySupplierCount =>
      _t('ပစ္စည်းသွင်းသူ အလိုက် (ဘောက်ချာ)', 'By supplier (vouchers)');
  String get byProductProfit =>
      _t('ကုန်ပစ္စည်း အလိုက် အမြတ်', 'Profit by product');
  String get byDate => _t('ရက်စွဲ အလိုက်', 'By date');
  String get byMonth => _t('လ အလိုက်', 'By month');
  String get byYear => _t('နှစ် အလိုက်', 'By year');
  String get productCount => _t('ကုန်ပစ္စည်း အရေအတွက်', 'Product count');
  String get itemCount => _t('ပစ္စည်း အရေအတွက်', 'Items');
  String get totalUnits => _t('ယူနစ် စုစုပေါင်း', 'Total units');
  String get grandTotal => _t('စုစုပေါင်း', 'Grand total');
  String get staffExpenses => _t('ဝန်ထမ်း စရိတ်', 'Staff expenses');
  String get staffExpense => _t('ဝန်ထမ်း စရိတ်', 'Staff expense');
  String get advance => _t('ထုတ်ငွေ', 'Advance');
  String get tables => _t('စားပွဲများ', 'Tables');
  String get table => _t('စားပွဲ', 'Table');
  String get occupied => _t('အသုံးပြုနေသည်', 'Occupied');
  String get free => _t('လွတ်သည်', 'Free');
  String get openTable => _t('စားပွဲ ဖွင့်ပါ', 'Open table');
  String get tableMode => _t('စားပွဲ စနစ် (Table Mode)', 'Table mode');
  String get numberOfTables => _t('စားပွဲ အရေအတွက်', 'Number of tables');
  String get totalSales => _t('စုစုပေါင်း အရောင်း', 'Total sales');
  String get totalPurchases => _t('စုစုပေါင်း အဝယ်', 'Total purchases');
  String get serviceFee => _t('ဝန်ဆောင်ခ', 'Service fee');
  String get serviceFeePercent => _t('ဝန်ဆောင်ခ %', 'Service fee %');
  String get grossProfit1 =>
      _t('အမြတ် ၁ (ကုန်ပစ္စည်း အမြတ်)', 'Gross profit 1 (product)');
  String get grossProfit2 =>
      _t('အမြတ် ၂ (လျှော့ဈေး နုတ်ပြီး)', 'Gross profit 2 (−discount)');
  String get grossProfit3 =>
      _t('အမြတ် ၃ (စရိတ် နုတ်ပြီး)', 'Gross profit 3 (−expenses)');
  String get allCashiers => _t('ငွေကိုင် အားလုံး', 'All cashiers');
  String get dateRange => _t('ရက် အပိုင်းအခြား', 'Date range');
  String get voucherCount => _t('ဘောက်ချာ အရေအတွက်', 'Vouchers');
  String get atLeast => _t('အနည်းဆုံး', 'At least');
  String get sortAz => _t('A-Z စီပါ', 'Sort A-Z');
  String get sortZa => _t('Z-A စီပါ', 'Sort Z-A');
  String get featureSettings => _t('Feature ဖွင့်/ပိတ်', 'Feature toggles');
  String get themeColor => _t('အရောင် (Theme)', 'Theme colour');
  String get printSettings => _t('ပုံနှိပ် ဆက်တင်', 'Print settings');
  String get paperWidth => _t('စက္ကူ အကျယ်', 'Paper width');
  String get btPaperNote => _t(
    'Bluetooth ပုံနှိပ်စက်က 58mm (384 dots) အမြဲသုံးသည်။ 80mm က Network/PDF အတွက်သာ။',
    'Bluetooth printers always print at 58mm (384 dots). 80mm applies to network/PDF only.',
  );
  String get fontSize => _t('စာလုံး အရွယ် %', 'Font size %');
  String get lineSpacing => _t('စာကြောင်း အကွာအဝေး %', 'Line spacing %');
  String get paperSpacing => _t('စက္ကူ အကွာအဝေး', 'Paper spacing');
  String get cutPaper => _t('စက္ကူ ဖြတ်ပါ', 'Cut paper');
  String get logoText => _t('Logo စာ', 'Logo text');
  String get headerText => _t('အပေါ် စာ (Header)', 'Header text');
  String get footerText => _t('အောက် စာ (Footer)', 'Footer text');
  String get labelText => _t('အညွှန်း စာ (Label)', 'Label text');
  String get users => _t('အသုံးပြုသူများ', 'Users');
  String get aboutLicence => _t('အကြောင်း / လိုင်စင်', 'About / Licence');
  String get wipeData => _t('ဒေတာ အားလုံး ဖျက်ပါ', 'Wipe all data');
  String get wipeWarning => _t(
    'ဒေတာ အားလုံး ပျက်မည်။ Owner PIN ရိုက်ပြီး အတည်ပြုပါ။',
    'All data will be deleted. Enter owner PIN to confirm.',
  );
  String get newVoucher => _t('ဘောက်ချာ အသစ်', 'New voucher');
  String get voucherNo => _t('ဘောက်ချာ နံပါတ်', 'Voucher no.');
  String get payFullAmount => _t('အပြည့် ပေးပါ', 'Pay full amount');
  String get balanceDue => _t('ကျန်ငွေ', 'Balance');
  String get grand => _t('ကျသင့်ငွေ', 'Grand total');
  String get confirmPayment => _t('ငွေပေးချေ အတည်ပြုပါ', 'Confirm payment');
  String get printPreview => _t('ပုံနှိပ် ကြိုကြည့်ပါ', 'Print preview');
  String get printReceipt => _t('ပြေစာ ပုံနှိပ်ပါ', 'Print receipt');
  String get exportReceipt => _t('ပြေစာ ထုတ်ပါ', 'Export receipt');
  String get finish => _t('ပြီးပါပြီ', 'Finish');
  String get cashierName => _t('ငွေကိုင်', 'Cashier');
  String get thankYou => _t('ကျေးဇူးတင်ပါသည်', 'Thank you');
  String get startDate => _t('စရက်', 'Start date');
  String get endDate => _t('ဆုံးရက်', 'End date');
  String get allCategoriesFilter => _t('အကြောင်းအရာ အားလုံး', 'All categories');
  String get daysLeft => _t('ရက် ကျန်', 'days left');
  String get expired => _t('သက်တမ်း ကုန်ပြီ', 'Expired');
}
