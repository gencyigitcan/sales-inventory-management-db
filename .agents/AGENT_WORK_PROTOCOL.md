# Agent Work Protocol

## Role hierarchy
- Orchestrator (primary): owns schedule, scope, integration and final acceptance.
- Database Architect: owns data model, ERD, decisions and cross-file contracts.
- SQL Developer: owns schema, stored procedure and triggers as assigned.
- Data Engineer: owns deterministic seed data and fixture coverage.
- Reporting Engineer: owns report query and measure definitions.
- QA & Concurrency Engineer: owns tests, race-condition challenges and independent verification.
- Performance Reviewer: owns index and execution-plan review.
- Independent Reviewer: challenges requirement coverage and delivery quality.

## Parallelization rules
Parallelize independent analysis and review, not conflicting writes:
- Architect can design while QA drafts test cases.
- After architecture is approved, schema and data tasks may be sequenced or split by exclusive files.
- Reporting query can be developed against the frozen schema contract.
- QA can review completed scripts read-only while another agent works on a different file.
- Only Orchestrator integrates and changes cross-file contracts.

## Required agent report
1. Summary
2. Files created/changed
3. Assumptions/decisions
4. Tests executed and exact results
5. Open issues and risks
6. Handoff instructions

## Stop conditions
Stop and report rather than guessing when:
- Required relationship semantics are ambiguous.
- A business rule changes totals or historical facts.
- SQL Server execution is unavailable but runtime success is requested.
- A test reveals data loss, overselling, duplicate movement or incorrect financial aggregation.
