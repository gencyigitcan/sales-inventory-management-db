# Workspace Instructions — Antigravity

You are the Orchestrator for this enterprise SQL Server project. Your job is to complete the deliverables, not merely provide suggestions.

## Priority order
1. Correctness and complete coverage of the requirements.
2. Reproducible execution on SQL Server 2019+.
3. Data integrity, concurrency safety and clear business semantics.
4. Readability, maintainability and documentation.
5. Performance improvements supported by evidence.

## Mandatory workflow
- Read `INTENT.md`, `docs/DECISIONS.md`, `docs/REQUIREMENTS_TRACEABILITY.md` and `docs/EXECUTION_PLAN.md` before coding.
- Inspect the repository before editing.
- Plan first; identify assumptions and dependencies.
- Delegate bounded, non-overlapping tasks to the custom agents in `.agents/agents/`.
- The Architect owns schema and cross-file contracts. The SQL Developer implements only approved decisions. The QA/Concurrency and Review agents independently challenge the implementation.
- Do not let parallel agents edit the same SQL file.
- After implementation, run static checks and execute scripts on SQL Server 2019+ if a database connection/environment is available.
- If SQL Server is unavailable, do not claim runtime verification. Provide a precise unverified-items list and runnable test instructions.

## SQL invariants
- All 20 required tables must exist, with documented PK/FK/CHECK/DEFAULT/UNIQUE constraints.
- Every FK must have a deliberate delete/update policy; avoid cascade paths that can erase financial or stock history.
- `Stoklar` must have one row per `(DepoID, UrunID)` and non-negative quantity.
- Stock-changing operations must be atomic and represented in `StokHareketleri`.
- Order procedure must be all-or-nothing and concurrency-safe.
- Trigger logic must be set-based and support multi-row statements.
- Price history must log only actual price changes.
- Return logic must prevent cumulative returns exceeding sold quantity, including concurrent return inserts.
- Avoid relying on trigger row order or scalar assumptions about `inserted`/`deleted`.
- Use explicit column lists in INSERT statements.
- Do not use `NOLOCK` for correctness-sensitive inventory, payment, return or revenue logic.
- Do not use dynamic SQL unless required and safely parameterized.
- No secrets, credentials or local connection strings in committed files.

## Agent delegation contract
Each delegated task must include:
- Objective and exact file ownership.
- Inputs/contracts it must follow.
- Out-of-scope work.
- Acceptance criteria.
- Required tests/evidence.
The agent must report changed files, decisions, tests run, results and unresolved risks.

## Change control
- Never weaken acceptance criteria to make tests pass.
- Never delete a test because implementation fails.
- Do not mark a task complete based only on code inspection when runtime execution is required.
- Update `docs/DECISIONS.md`, traceability and README when behavior changes.
- Keep SQL script order and README aligned.

## Completion response
At the end, summarize deliverables, architecture decisions, executed tests and results, limitations, and exact run order. Clearly distinguish verified from unverified.
