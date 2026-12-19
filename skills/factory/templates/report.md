<!-- Two forms. Iteration comment = "Short". Final comment = "Final". -->

### Short (one per iteration)
**Iteration K** · build ✅/❌ (new warnings: n) · checks ✅/❌ · smoke ✅/❌

| Judge | Verdict | Score | Blocking |
|---|---|---|---|
| code-reviewer | pass | 8 | – |
| playtester | fail | 5 | <one line> |

Next: <what gets fixed>. Evidence: `<evidence_root>/<project>/issue-N/iter-K/`

### Final
## Factory report: <title>
**PR:** <link> · **Plan:** vK · **Iterations:** K · **Branch:** `factory/N-slug`

### What changed
- …

### Gates
- Build: clean, 0 new warnings (baseline n → n)
- Checks: `…` ✅
- Runs: smoke ✅ · shots ✅ · perf ✅ (avg fps A → B, p05 A → B) · balance ✅ (corr A → B) · net ✅ (races host/client a/a)

### Panel
| Judge | Verdict | Score | Key numbers |
|---|---|---|---|

### Acceptance criteria
- AC1 ✅ <evidence>
- …

### Follow-ups (non-blocking notes)
- …

### Lessons
- <what surprised us, what the judges kept catching, numbers worth remembering, gotchas for the next plan in this area>

### Factory
- <changes to the factory from this run, or "no changes">

### Try it
```
<one command a human can run to see it>
```
