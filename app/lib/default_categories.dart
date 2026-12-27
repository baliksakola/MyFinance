import 'l10n/gen/app_localizations.dart';

({List<String> income, List<String> expense}) defaultCategories(
  AppLocalizations t,
) => (
  income: [t.catSalary, t.catOtherIncome],
  expense: [
    t.catFood,
    t.catTransport,
    t.catShopping,
    t.catBills,
    t.catOtherExpense,
  ],
);
