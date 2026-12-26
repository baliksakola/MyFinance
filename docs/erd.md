# ERD

## Sudah ada di skema (versi 1)

`journal_lines` ditambahkan di luar daftar PRD: `journal_entries` adalah kepala
jurnal, `journal_lines` baris debit/kreditnya.

```mermaid
erDiagram
  ledger_accounts ||--o| accounts : "dipakai"
  ledger_accounts ||--o| categories : "dipakai"
  categories ||--o{ categories : "subkategori"
  ledger_accounts ||--o{ transactions : "debit / kredit"
  transactions ||--o| transactions : "digantikan"
  transactions ||--o{ journal_entries : "menghasilkan"
  journal_entries ||--o| journal_entries : "direversal"
  journal_entries ||--|{ journal_lines : "berisi"
  ledger_accounts ||--o{ journal_lines : "dicatat"
```

## Rencana migrasi berikutnya

Kolom final ditentukan saat modulnya dikerjakan.

```mermaid
erDiagram
  transactions ||--o{ attachments : ""
  transactions ||--o{ transaction_tags : ""
  tags ||--o{ transaction_tags : ""
  budgets ||--|{ budget_items : ""
  categories ||--o{ budget_items : ""
  debts ||--o{ debt_schedules : ""
  debts ||--o{ debt_payments : ""
  transactions ||--o| debt_payments : ""
  savings_goals ||--o{ savings_entries : ""
  accounts ||--o{ savings_entries : ""
  recurring_rules ||--o{ recurring_occurrences : ""
  recurring_occurrences |o--o| transactions : ""
  import_batches ||--|{ import_rows : ""
```

Tabel mandiri: `dashboard_widgets`, `app_settings`, `notification_preferences`,
`notification_history`, `transaction_templates`, `saved_filters`,
`search_history`, `database_migrations`.
