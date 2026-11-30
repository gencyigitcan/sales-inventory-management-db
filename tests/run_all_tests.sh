#!/usr/bin/env bash
# =============================================================================
# run_all_tests.sh
# Automated Test Runner for Sales & Inventory Management MS SQL Server 2019+
# =============================================================================
set -euo pipefail

DB_SERVER="${DB_SERVER:-localhost}"
DB_NAME="${DB_NAME:-SatisStokDB}"
DB_USER="${DB_USER:-sa}"
DB_PASSWORD="${DB_PASSWORD:-YourStrong!Passw0rd}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "==============================================================================="
echo " Sales & Inventory Management - Automated Test Suite"
echo " Target Server: ${DB_SERVER} | Database: ${DB_NAME}"
echo "==============================================================================="

if ! command -v sqlcmd &> /dev/null; then
    echo "[WARNING] 'sqlcmd' CLI tool not found in PATH."
    echo "To run these tests, ensure SQL Server 2019+ is reachable and 'sqlcmd' is installed."
    echo ""
    echo "Recommended manual execution order in SSMS / Azure Data Studio:"
    echo "  1. sql/01_schema.sql                      -> tests/00_schema_assertions.sql"
    echo "  2. sql/02_data.sql                        -> tests/01_seed_assertions.sql"
    echo "  3. sql/03_sp.sql                          -> tests/02_order_procedure_tests.sql"
    echo "  4. sql/04_triggers.sql                    -> tests/03_price_trigger_tests.sql"
    echo "                                            -> tests/04_return_trigger_tests.sql"
    echo "  5. sql/05_query.sql                       -> tests/05_reporting_reconciliation.sql"
    echo "  6. tests/06_concurrency_test_instructions.md (Two-session concurrency test)"
    exit 0
fi

run_sql() {
    local file_path="$1"
    local desc="$2"
    echo "[RUNNING] ${desc} (${file_path})..."
    sqlcmd -S "${DB_SERVER}" -d "${DB_NAME}" -U "${DB_USER}" -P "${DB_PASSWORD}" -i "${file_path}" -b
    echo "[PASS] ${desc}"
}

echo "Step 1: Deploying Production DDL and Seed Data..."
run_sql "${PROJECT_ROOT}/sql/01_schema.sql" "Deploying Schema"
run_sql "${PROJECT_ROOT}/sql/02_data.sql" "Loading Seed Data"
run_sql "${PROJECT_ROOT}/sql/03_sp.sql" "Deploying Stored Procedure"
run_sql "${PROJECT_ROOT}/sql/04_triggers.sql" "Deploying Triggers"

echo ""
echo "Step 2: Executing Verification Assertions..."
run_sql "${PROJECT_ROOT}/tests/00_schema_assertions.sql" "Schema Assertions"
run_sql "${PROJECT_ROOT}/tests/01_seed_assertions.sql" "Seed & Reconciliation Assertions"
run_sql "${PROJECT_ROOT}/tests/02_order_procedure_tests.sql" "Order Procedure Test Suite"
run_sql "${PROJECT_ROOT}/tests/03_price_trigger_tests.sql" "Price Change Trigger Test Suite"
run_sql "${PROJECT_ROOT}/tests/04_return_trigger_tests.sql" "Return & Stock Trigger Test Suite"
run_sql "${PROJECT_ROOT}/tests/05_reporting_reconciliation.sql" "Analytical Reporting Reconciliation Suite"

echo ""
echo "==============================================================================="
echo " ALL TESTS COMPLETED SUCCESSFULLY!"
echo " For Concurrency Race Tests: Follow tests/06_concurrency_test_instructions.md"
echo "==============================================================================="
