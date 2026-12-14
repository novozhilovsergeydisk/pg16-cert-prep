# Security Audit — 14 December 2026

## Scope

**Baseline:** Commit `6baa12df77d8e12b94379b3e9de57ec5a267b355`  
**Audit time:** 14 December 2026, ~17:50 MSK  
**Changes reviewed:** Offline mode fixes (`latestDrafts`, `restorePointers`) and PostgreSQL setup documentation  
**Deployed state:** Server `appuse` at commit `6baa12d`, service running, Node.js v20.20.2  
**Local environment:** Node.js v22.22.2, PostgreSQL 17.4, macOS

This audit reviews the security of recent changes (commit 6baa12d) and verifies key project security controls. It does not constitute a full penetration test or compliance certification.

---

## Summary

**Overall finding:** No critical or high-priority security issues identified in the reviewed changes.

- ✓ No new vulnerabilities introduced by offline code changes
- ✓ Zero dependency advisories (npm audit: 0 vulnerabilities)
- ✓ Secrets properly protected, not exposed in commits or examples
- ✓ Database role `cert_admin` correctly configured without elevated privileges
- ✓ Service isolation in place (PrivateTmp, ProtectHome, ProtectSystem, NoNewPrivileges)
- ⚠ P3: One hardening opportunity identified (see Finding SEC-AUD-01)

---

## Changes reviewed: Commit 6baa12d

### Files modified
1. `public/js/offline-core.js` — Added `latestDrafts()` function
2. `public/js/offline.js` — Refactored `restorePointers()` to use `latestDrafts()`
3. `CLAUDE.md` — Added PostgreSQL setup documentation
4. `tests/offline-resume-pointer.test.js` — Tests for new function

### Security analysis of `latestDrafts()`

**Function purpose:** Selects the most recently updated unfinished draft per exercise mode (training/check/exam) from IndexedDB-sourced attempts.

**Input validation:**
- ✓ Filters only valid kinds: `['training', 'check', 'exam']`
- ✓ Checks for required properties: `attempt.finished`, `attempt.draft`, `attempt.kind`
- ✓ For non-exam modes, validates `questions` array and `answers` object exist
- ✓ Null/undefined attempts are skipped

**Timestamp handling:**
- Uses `Date.parse()` with fallback to `0` for invalid dates
- Returns `0` for unparseable timestamps instead of throwing
- Deterministic tie-breaking by string comparison of `id`

**Data flow:**
- Input: Offline attempts from IndexedDB (user-scoped, local browser storage)
- Output: Object with latest draft per mode
- No XSS vectors: no `innerHTML`, `eval`, or `Function()` usage
- No server communication in this function

**localStorage usage in `restorePointers()`:**
- Keys include user email: `'pg16-exam:' + account.me.email`
- Email is already in client memory (authenticated session)
- localStorage is origin-scoped, no cross-site leakage
- No sensitive credentials stored (only draft state)

**Tests:**
- ✓ 2/2 tests pass in `tests/offline-resume-pointer.test.js`
- ✓ Covers timestamp comparison and deterministic tie-breaking

**Verdict:** No security issues identified in offline code changes.

---

## Dependency and runtime security

### Local environment
- **Node.js:** v22.22.2 (latest LTS as of audit date, supported until April 2027)
- **npm audit:** 0 vulnerabilities (production dependencies)
- **PostgreSQL:** 17.4 (latest stable)

### Production server (`appuse`)
- **Node.js:** v20.20.2 (LTS, supported until April 2026)
- **npm audit:** 0 vulnerabilities (production dependencies)
- **Deployed commit:** `6baa12d` (matches local, clean working tree)
- **Service isolation:**
  - User: `pgcert` (non-root)
  - Group: `pgcert`
  - `PrivateTmp=yes`, `ProtectHome=yes`, `ProtectSystem=strict`, `NoNewPrivileges=yes`

**Verdict:** ✓ Dependency and runtime security controls in place.

---

## Secrets and credential management

### Checks performed
1. ✓ `.env` not tracked in git history: `git log --all --full-history -- .env` returns empty
2. ✓ `.env.example` contains no actual secrets (checked by grep)
3. ✓ `.env` in `.gitignore`
4. ✓ Server `.env` permissions: `-rw-r----- 1 root pgcert` (readable only by service user)
5. ✓ No secrets in commit 6baa12d (reviewed diff)

### Project secret handling rules (from CLAUDE.md)
- Never output passwords or tokens
- `.env` not opened via Read or `cat`
- SSH keys: only fingerprints shown, never full key content
- Database errors sanitized to avoid exposing connection details
- Project follows these rules consistently

**Verdict:** ✓ Secrets properly protected.

---

## Database security

### Local database (`pg16_cert_db`)

**Role:** `cert_admin` (created in task #3, rights granted in task #5)

**Privileges:**
- `rolsuper`: false
- `rolcreatedb`: false
- `rolcreaterole`: false
- Grants: SELECT, INSERT, UPDATE, DELETE on application tables only
- USAGE on sequences
- **No** GRANT OPTION on any privilege

**Table `users` permissions:**
```
cert_admin | INSERT | NO
cert_admin | SELECT | NO
cert_admin | UPDATE | NO
```

**Analysis:**
- ✓ Minimal privileges (follows principle of least privilege)
- ✓ Cannot create databases, roles, or escalate privileges
- ✓ Cannot grant permissions to others
- ✓ No superuser access
- ✓ No access to PostgreSQL system catalogs beyond public read

**Production database (from DB-ROLE-SEPARATION.md):**
- Production uses `pg16_owner` (NOLOGIN) and runtime role separation (migration 146)
- Runtime role has column-level grants, no DDL privileges
- Security audit SEC-08 closed after implementation on 12 November 2026
- Local database intentionally NOT subjected to role separation (documented)

**Verdict:** ✓ Database roles correctly configured for local development.

---

## Findings

### SEC-AUD-01: Node.js v20 approaching EOL (P3 — Hardening)

**Component:** Production server `appuse`  
**Current version:** Node.js v20.20.2  
**Issue:** Node.js 20 LTS support ends April 2026 (4 months from audit date)  
**Impact:** No immediate vulnerability, but approaching end of security updates  
**Existing mitigation:** Service already has documented upgrade process in `deploy/README.md`

**Recommendation:**  
Plan upgrade to Node.js 22 LTS (supported until April 2027) or Node.js 24 LTS (when available, supported until 2028) before April 2026 EOL.

**Priority:** P3 (plan ahead, not urgent)  
**Acceptance criteria:** Upgrade to supported LTS before April 2026

---

## Controls verified

### Passed checks
1. ✓ No XSS vectors in client code changes
2. ✓ No SQL injection paths in reviewed code
3. ✓ No hardcoded credentials or secrets in repository
4. ✓ `.env` properly excluded from version control
5. ✓ Zero npm audit vulnerabilities (production dependencies)
6. ✓ Service runs as non-root user with systemd hardening
7. ✓ Database roles follow least-privilege principle
8. ✓ Server file permissions restrictive (`.env` readable only by service user)
9. ✓ Deployed version matches committed code (no dirty files on server)
10. ✓ Client-side storage (localStorage) properly scoped to user email

### Not assessed in this audit
- Full penetration testing of authentication/authorization flows
- SSL/TLS configuration of nginx reverse proxy
- Network-level firewall rules
- Backup security and restoration procedures
- Full code review of server-side SQL query construction
- AI gateway security (out of scope for offline changes)
- Third-party service integrations (SMTP, model providers)

---

## Recommendations

1. **[P3] Plan Node.js upgrade** before April 2026 EOL (see SEC-AUD-01)
2. Continue monitoring `npm audit` on each dependency update
3. Maintain current secret-handling discipline
4. No immediate action required for reviewed changes

---

## Evidence

- Commit: `6baa12df77d8e12b94379b3e9de57ec5a267b355`
- Local Node.js: v22.22.2
- Server Node.js: v20.20.2
- npm audit (local): 0 vulnerabilities
- npm audit (server): 0 vulnerabilities
- Test results: `tests/offline-resume-pointer.test.js` — 2/2 pass
- Database role check: `cert_admin` verified minimal privileges
- Server systemd isolation: verified `PrivateTmp`, `ProtectHome`, `ProtectSystem`, `NoNewPrivileges`
- Server file permissions: `.env` = `-rw-r----- 1 root pgcert`
- Server working tree: clean (no uncommitted changes)

---

## Audit metadata

**Auditor:** Kiro (security-audit skill)  
**Date:** 14 December 2026  
**Duration:** ~30 minutes  
**Method:** Code review, dependency scan, database privilege inspection, server configuration verification  
**Limitations:** This audit reviews specific changes and key controls; it is not a comprehensive penetration test or compliance assessment.
