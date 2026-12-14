# Student wallet

The wallet contains Premium Credit Dingar (PCD). See [Phase 6](../../PHASE6.md) for deployment, storage and tests.

- `GET /api/wallet/` returns the signed-in student's balance and payment history.
- `POST /api/wallet/reviews/{payment_id}` accepts an administrator's decision of `APPROVED` or `REJECTED`. Self-approval is blocked.
- Telegram review uses the internal service network and a separate secret. The gateway blocks public access to the internal route.
- Approval and ledger posting share one database transaction. The ledger's primary key prevents duplicate credits.
