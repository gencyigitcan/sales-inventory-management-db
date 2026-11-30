# Security & Safety Guardrails

- Never commit passwords, tokens, connection strings or personal data.
- Use least-privilege SQL logins for execution and testing.
- Do not run destructive DDL against a non-disposable database.
- Do not use `DROP DATABASE`, mass deletes or broad cleanup without explicit user approval and a confirmed test target.
- Use parameterized calls and typed TVP/JSON parsing; never concatenate user input into executable SQL.
- Validate JSON payload shape and types if JSON input is selected.
- Avoid dynamic SQL; if unavoidable, use `sp_executesql` with parameters and strict identifier allowlists.
- Keep audit history and stock movement history protected from accidental cascade deletion.
- Treat all imported seed data as untrusted input.
- Do not use `NOLOCK` to mask blocking in correctness-sensitive queries.
- Explain permissions required to create types, tables, procedures and triggers.
