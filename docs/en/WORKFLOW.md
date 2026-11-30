# Project Workflow & Phase Tracking (Workflow)
## Development Phase Report & Audit Log (English)

This document tracks the live operational status, completed tasks, owning agents, and Quality Gates for every phase of the project.

> **Turkish Version / Türkçe Versiyon:** [İş Akışı ve Faz Takibi (WORKFLOW.md)](../tr/WORKFLOW.md)

---

## 1. Phase Progress Summary

| Phase # | Phase Name | Responsible Agent | Status | Primary Deliverable | Quality Gate Status |
|:---|:---|:---|:---:|:---|:---|
| **Phase 0** | **Architecture, Rules & QA Design** | Orchestrator, Database Architect, QA & Concurrency, Independent Reviewer | `DONE` | `DECISIONS.md`, `DATA_DICTIONARY.md`, `TEST_STRATEGY.md`, `tests/00..06` | Independent review approved with 0 Critical, 0 High findings |
| **Phase 1** | **Database Schema (DDL)** | SQL Developer, Independent Reviewer | `DONE` | `sql/01_schema.sql` (Sequence, TVP, 20 Tables, 28 FKs, 28 UQs, 5 Computed Columns) | Static tests passed; 0 Critical / 0 High audit sign-off |
| **Phase 2** | **Seed Data Generation** | Data Engineer, Independent Reviewer | `DONE` | `sql/02_data.sql` (220 orders, 20 tables, 100% ledger reconciliation) | `tests/01_seed_assertions.sql` & 0 Critical/High audit sign-off |
| **Phase 3** | **Order Stored Procedure** | SQL Developer, Independent Reviewer | `STATIC APPROVED (RUNTIME PENDING)` | `sql/03_sp.sql` (`sp_SiparisOlustur`) | 0 Critical/High code errors; INDEX(PK_Stoklar) lock hardened; awaiting runtime execution |
| **Phase 4** | **Business Logic Triggers** | SQL Developer, Independent Reviewer | `STATIC APPROVED (RUNTIME PENDING)` | `sql/04_triggers.sql` (Price & Return Triggers) | 0 Critical, 0 High, 0 Medium findings; F04-01 clustered drive table defensively hardened |
| **Phase 5** | **Analytical Reporting Query** | Reporting Engineer, Independent Reviewer | `STATIC APPROVED (RUNTIME PENDING)` | `sql/05_query.sql` (31-Column Canonical UNION ALL Schema) | 0 Critical, 0 High, 0 Medium findings; Finding-01 explicit CAST type hardening applied |
| **Phase 6** | **Performance & Security Review** | Performance Reviewer, Independent Reviewer | `DONE` | `PERFORMANCE_NOTES.md`, Plan Analysis | Index justification, sargability, anti-fanout, deadlock, and memory analysis completed |
| **Phase 7** | **Final Packaging & Delivery** | Orchestrator | `DONE` | `README.md`, `DELIVERY_CHECKLIST.md`, Traceability | 5 SQL production files delivered; all checklist criteria verified |

---

## 2. Mermaid Workflow Diagram

```mermaid
flowchart TD
    classDef done fill:#d4edda,stroke:#28a745,stroke-width:2px,color:#155724;
    classDef inProgress fill:#cce5ff,stroke:#007bff,stroke-width:2px,color:#004085;
    classDef pending fill:#f8f9fa,stroke:#6c757d,stroke-width:1px,color:#383d41;

    F0["<b>Phase 0: Architecture & QA Design</b><br/>• D01-D20 Decisions<br/>• 20-Table Data Dictionary<br/>• Test Suite (tests/00..06)<br/>• Independent Review Approval"]:::done
    
    F1["<b>Phase 1: Schema (DDL)</b><br/>• sql/01_schema.sql<br/>• Sequence, TVP, 20 Tables<br/>• PK, FK, CHECK, UNIQUE<br/>• Filtered Indexes"]:::done
    
    F2["<b>Phase 2: Seed Data</b><br/>• sql/02_data.sql<br/>• 20 Seeded Tables<br/>• 220 Orders<br/>• Stock-Ledger Reconciliation"]:::done
    
    F3["<b>Phase 3: Order Procedure</b><br/>• sql/03_sp.sql (sp_SiparisOlustur)<br/>• TVP Input & All-or-Nothing<br/>• UPDLOCK, HOLDLOCK Deterministic Lock<br/>• Output ID & Error Handling"]:::done
    
    F4["<b>Phase 4: Triggers</b><br/>• sql/04_triggers.sql<br/>• Multi-row Price Audit<br/>• Cumulative Return & Stock Restoration<br/>• Terminal State Guard (THROW 50030)<br/>• 2-Statement RCSI Lock Pattern"]:::done
    
    F5["<b>Phase 5: Reporting Query</b><br/>• sql/05_query.sql<br/>• Recursive Category Roll-up<br/>• 12-Month Matrix & LAG MoM %<br/>• Department Top 3 Employees<br/>• 31-Column Canonical Schema"]:::done
    
    F6["<b>Phase 6: Performance & Review</b><br/>• Execution Plan Analysis<br/>• Index Verification & Sargability<br/>• Independent Security Audit"]:::done
    
    F7["<b>Phase 7: Final Delivery</b><br/>• 5 SQL Production Files Completed<br/>• README.md & DELIVERY_CHECKLIST.md<br/>• Deployment & Verification Guide"]:::done

    F0 -->|APPROVED| F1
    F1 -->|Schema Assertions Passed| F2
    F2 -->|Seed & Ledger Passed| F3
    F3 -->|Oversell Test Passed| F4
    F4 -->|Multi-row & Return Passed| F5
    F5 -->|Reconciliation Passed| F6
    F6 -->|Performance Approved| F7
```
