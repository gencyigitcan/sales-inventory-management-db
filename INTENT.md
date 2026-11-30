# INTENT — Sales & Inventory Management Database

## 1. Mission
Design, implement, test and document a production-grade Microsoft SQL Server relational database architecture for a multi-warehouse enterprise distribution company. Prioritize correctness, completeness, concurrency safety, explainability and verifiable execution.

## 2. Success outcome
Deliver exactly the five requested SQL scripts and a concise README:
1. `sql/01_schema.sql`
2. `sql/02_data.sql`
3. `sql/03_sp.sql`
4. `sql/04_triggers.sql`
5. `sql/05_query.sql`

The scripts must run on SQL Server 2019+ in the documented order. Include meaningful test data in every table and at least 200 orders (with corresponding details/payments/shipments/returns as appropriate). Include automated or repeatable verification scripts and evidence of successful execution.

## 3. Scope
Implement the 20 required tables:
Ulkeler, Sehirler, Musteriler, MusteriAdresleri, Kategoriler, Markalar, Urunler, Tedarikciler, UrunTedarikci, Depolar, Stoklar, StokHareketleri, Departmanlar, Calisanlar, Siparisler, SiparisDetaylari, Odemeler, Kargolar, Iadeler, FiyatGecmisi.

Required capabilities:
- PK, FK, CHECK, DEFAULT, UNIQUE constraints and justified indexes.
- Hierarchical categories and manager/employee self-reference.
- Supplier/product many-to-many relationship.
- Multi-warehouse inventory and immutable stock movement ledger.
- Atomic order creation stored procedure with TVP or JSON input, price snapshot, customer discount, stock validation, stock decrement, movement ledger, TRY/CATCH, rollback, output order ID and concurrency safety.
- Multi-row-safe product price audit trigger.
- Return trigger that validates returned quantity against sold quantity and restores stock with a movement entry.
- One analytical report query using recursive CTE, ordinary CTEs and window functions, with all requested measures and employee ranking.
- Optional index/execution-plan review.

## 4. Non-goals
No application/API/UI, authentication system, payment gateway, shipping provider integration, ORM, or cloud deployment unless explicitly requested later. Do not add extra business tables just to make implementation easier. Helper table types, views or functions may be proposed only when justified and documented; do not silently change the required 20-table scope.

## 5. Technical baseline
- SQL Server 2019+; T-SQL.
- Use `SET NOCOUNT ON` where appropriate.
- Use `XACT_ABORT ON` in transactional procedure logic, with TRY/CATCH and explicit rollback handling.
- Use `DECIMAL`, not FLOAT, for money and quantities where fractional quantities are permitted.
- Store timestamps consistently using `datetime2`; document timezone assumption.
- Use schema-qualified object names (default schema `dbo` unless a reason is documented).
- Prefer deterministic, set-based SQL; avoid cursors unless justified.
- Use `THROW` for application errors.
- Scripts must be rerunnable or explicitly fail fast with clear preconditions; never silently leave a half-created database.

## 6. Critical business rules to decide and document
The Architect must record final decisions in `docs/DECISIONS.md` before implementation:
- Currency and precision; single-currency assumption or currency column.
- Whether product prices include tax; report gross/net definitions.
- Discount rule and its precedence/cap.
- Address ownership validation (address must belong to supplied customer).
- Whether an order is created only when all requested products are available (all-or-nothing).
- Stock locking strategy and lock acquisition order.
- Stock movement sign convention and movement types.
- Return lifecycle and whether only approved/received returns restore stock.
- Return-to-order-detail and warehouse derivation.
- Partial/multiple returns and cumulative returned quantity validation.
- Payment completion definition; partial payments and overpayments.
- Shipment status definition for “not shipped”.
- Main-category roll-up for products whose category has no parent.
- Month boundary and 12-month reporting window.
- Employee sales attribution and department attribution when employee/department changes over time.
- Whether cancelled orders are excluded from revenue.

## 7. Engineering principles
- Correctness before cleverness.
- Design first, implementation second.
- Every requirement maps to an artifact and a test.
- Never fabricate test results. Run scripts against a real SQL Server 2019+ instance or clearly label unexecuted checks.
- Agents must not invent schema decisions silently. Record assumptions and ask the Orchestrator to resolve material ambiguity.
- Keep user-facing Turkish explanations concise; SQL identifiers and source code conventions remain consistent and documented.
