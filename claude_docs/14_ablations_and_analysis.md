# 14 · Ablations and analysis of the harness parts (DeonticBench and BrowseComp-Plus)

**Status (2026-12-04).** One place for what each part of the solver-reader-verifier-compaction
harness contributes, on both benchmarks. Nothing here is a new run except §2.2 and §2.3 (run
on 2026-12-04, detail in [13](13_bcp_results.md) §11); every other number is copied from the
document named next to it, which stays the source. ✅ marks a number read from a run, 🔶 a
reading or an untested explanation. All runs are single runs at temperature 0.7 on small sets;
intervals are Wilson 95%. Added 2026-12-05: the full matrix of the verifier's round on SARA
numeric (§3.2.1), counted from the logs of the two v0.1 runs, no new run.

Owner's frame (2026-12-04): the parts we add are the **reader** and the **verifier**.
Compaction on BrowseComp-Plus is the CLM agent's own mechanism and gets no ablation. The
reader gets an ablation run; the verifier gets a table of what its round changed.

## 1. What kind of evidence exists

| | Reader | Verifier | Compaction |
|---|---|---|---|
| BrowseComp-Plus (`dev50`, Qwen3.5-9B) | ablation run: v0.2 without the reader (§2.2); v0.1 against v0.2 as "reads everything" against "selective" | before/after table of the one round, by the sha1 of the verified answer (§2.3) | not ablated (CLM's); counts of its use (§2.4) |
| DeonticBench (DAR subsets, Qwen3.5-35B-A3B) | no ablation run; counts of its use and its cost share (§3.3) | before/after table of the one round on four subsets and two base agents (§3.2); the full matrix with the report's verdict on SARA numeric (§3.2.1) | no ablation run; counts of its use (§3.3) |

No run without the verifier exists on either benchmark. A before/after table says what
changed after the round, not what the round caused: a solver without a verifier could have
revised its answer anyway.

## 2. BrowseComp-Plus

### 2.1 Current results on `dev50` ✅

50 questions, Qwen3.5-9B zero-shot, retriever Qwen3-Embedding-8B top 10, solver context
26,624 tokens, 100 steps, judge Qwen3.5-35B-A3B. Source: [13](13_bcp_results.md) §1, §10, §11.

| | CLM agent (baseline) | v0.2 without reader | v0.1 (reader reads all) | v0.2 (selective reader) |
|---|---:|---:|---:|---:|
| Correct of 50 | 14 (28.0%) | 22 (44.0%) | 27 (54.0%) | 26 (52.0%) |
| Wilson 95% | 17.5-41.7 | 31.2-57.7 | 40.4-67.0 | 38.5-65.2 |
| PFLOPs per question: every reader prompt token | 3.20 | 3.70 | 11.32 | 9.21 |
| ... a reader conversation's prefix once | 3.20 | 3.70 | 11.32 | 6.79 |
| ... the prefix shared by a trial's reader calls once | 3.20 | 3.70 | 9.56 | 3.87 |
| PFLOPs per correct answer (second rule) | 11.4 | 8.4 | 21.0 | 13.1 |
| Ended: submit / step limit / context limit | 9 / 4 / 37 | 13 / 20 / 17 | 20 / 29 / 1 | 17 / 33 / 0 |

The baseline on all 830 questions is 24.0% (199/830) at 3.23 PFLOPs (the CLM paper reports
28.8% at 1.52). Neither harness version has a number outside `dev50`.

### 2.2 Reader: ablation run ✅

`bcpsrvc2-noreader-dev50`: v0.2 with the reader's cards replaced by the documents' own text
(`search` shows the first 512 tokens of each document as numbered lines, `read_document` up
to 8,192 tokens); state table, verifier, gate and the rest of the skill unchanged.

| | v0.2 without reader | v0.2 | 
|---|---:|---:|
| Correct of 50 | 22 | 26 |
| Paired: only this one right | 1 (q1110) | 5 (q53, q610, q703, q728, q1040) |
| Trials ended at the context limit (correct among them) | 17 (0) | 0 |
| Rollbacks at the limit per trial (trials with one) | 3.96 (44) | 0.82 (19) |
| The solver's own context edits per trial | 5.08 | 2.52 |
| Solver compute, PFLOPs per question | 3.64 | 1.79 |
| Reader and verifier compute (second / third rule) | 0.06 | 5.00 / 2.08 |
| Searches per question | 34.9 | 48.3 |
| Gold recall of the searches | 0.54 | 0.63 |
| Wrong trials: gold never returned / returned, not reached / reached | 20 / 4 / 4 | 14 / 2 / 8 |

- ✅ Exact McNemar, v0.2 against without reader: p = 0.22. Without reader against the
  baseline: 10 gained, 2 lost, p = 0.039.
- 🔶 **Of the 24 points between the baseline and v0.2, 16 are there without the reader and 8
  come with it; the 8 are not significant on 50 questions.** What gives the 16 is not
  separated by any run: the candidates are the state table (with its best answer taken when
  the steps run out), numbered text that is shown once, the verifier with its gate, and the
  skill text.
- ✅ **The reader's measured effect is on the solver's context**: 17 trials end at the context
  limit without it (none of them right) and none with it; rollbacks fall to a fifth; the
  solver's compute halves; the solver can afford more searches and reaches more gold documents.
- ✅ **Reading selectively against reading everything** (v0.2 against v0.1, [13](13_bcp_results.md)
  §10): 52.0% against 54.0% (5 lost, 4 gained, p = 1.0); reader compute 4.93 against 9.59
  PFLOPs per question; tokens per document 2,178 against 4,598; gold documents passed on at
  the first reading 91.3% against 95.2%. 80% of the documents get no action after the first
  512 tokens.

### 2.3 Verifier: what the one round changed ✅

`bcp/analysis/verifier_matrix.py`. The answer file the verifier saw is found again in the
trial's records by its logged sha1 (50 of 50) and graded by the same judge when it differs
from the final file.

| | v0.1 | v0.2 |
|---|---:|---:|
| Trials with a verifier round (of 50) | 25 | 25 |
| Verified answer already correct | 25 | 23 |
| correct -> correct (text changed) | 25 (12) | 22 (14) |
| correct -> wrong | 0 | 1 |
| wrong -> correct | 0 | 1 |
| wrong -> wrong | 0 | 1 |
| Net change in correct answers | 0 | 0 |
| ACCEPT on a correct / wrong answer | 13 / 0 | 7 / 0 |
| REVISE on a correct / wrong answer | 11 / 0 | 16 / 2 |

- ✅ No net effect on accuracy in either run. 48 of the 50 answers that reach the verifier are
  already right: the solver writes an answer file only when it is sure.
- ✅ An accepted answer was right every time (20 of 20). Two wrong answers reached the
  verifier and both got REVISE: too few to call that a detection rate.
- ✅ REVISE is mostly a false alarm (27 of 29 on right answers), and it has a price: of v0.2's
  18 REVISE trials 8 then ran to the step limit, 2 of them wrong at the end.
- 🔶 The failures are not where the verifier stands: 22 of v0.2's 24 wrong trials never had a
  verifier round (no answer file was written before the steps ran out).

### 2.4 Compaction: use only ✅

CLM's mechanism in all four systems: the solver may edit its context file at any time (an
edit must shrink it), is reminded at 25/50/75% and above 90% of the limit, and at the limit
the newest turns are rolled back and a compaction is demanded (six times). Own edits per
trial: 2.50 (baseline, 18 trials with one), 2.54 (v0.1, 40), 2.52 (v0.2, 42), 5.08 (v0.2
without reader). Rollbacks at the limit: 5.30, 0.58, 0.82, 3.96. No ablation (owner).

## 3. DeonticBench (DAR subsets)

Qwen3.5-35B-A3B, the solver-reader-verifier-compaction harness v0.1 on two base agents
(terminus-2 and terminus-kira). Source: [11](11_srvc_harness_design.md) §10-§13; cost in cents
per task with cache.

### 3.1 Results of v0.1 ✅

| | SARA numeric (35) | SARA binary (30) | Airline (80) | USCIS-AAO (28) |
|---|---|---|---|---|
| terminus-2 version | 17, 4.74 | 24 (macro-F1 0.799), 3.04 | 9, 7.38 | 17 (0.607), 3.44 |
| terminus-kira version | 18, 4.40 | 26 (0.866), 2.77 | 11, 7.01 | 13 (0.464), 3.25 |
| DAR paper: direct, terminus-2, KIRA | | 0.833 (terminus-2) | 0.14, 0.01, 0.01 | 0.48, 0.61, 0.72 |

Our own baseline exists on SARA numeric only: terminus-2 under the same cost protocol has
2/35 at 1.75 cents ([09](09_reader_verifier_harness.md) §10.12). Cells tuned later on the test
tasks (not held-out, [11](11_srvc_harness_design.md) §13.6): SARA binary 26/30, macro-F1 0.866
and USCIS-AAO 17/28, 0.607 on the terminus-2 version.

### 3.2 Verifier: what the one round changed ✅

The answer in the file when the verifier was called against the final answer.

| | SARA numeric | SARA binary | Airline | USCIS-AAO |
|---|---|---|---|---|
| Right before the round, terminus-2 / kira | 13 / 13 | 26 / 24 | 5 / 5 | 17 / 17 |
| Right at the end | 17 / 18 | 24 / 26 | 9 / 11 | 17 / 13 |
| wrong -> right | 7 / 9 | 1 / 3 | 7 / 8 | 0 / 0 |
| right -> wrong | 3 / 4 | 3 / 1 | 3 / 2 | 0 / 4 |
| Net | +4 / +5 | -2 / +2 | +4 / +6 | 0 / -4 |

- ✅ The round gains in all four runs on the sets with a numeric answer, where most first
  answers are wrong, and has no net gain on the two-valued sets (-2, +2, 0, -4).
- ✅ Over eight later USCIS-AAO runs the round turned 21 right answers wrong and 6 wrong ones
  right ([11](11_srvc_harness_design.md) §13.6); with report format v4 and solver skill v6
  (v0.2) the round is at zero on USCIS-AAO (§13.3).
- 🔶 The rubrics do not tell right answers from wrong ones (on SARA numeric a rubric fails 31
  to 38% of right answers and 45 to 61% of wrong ones, §11.3). The round helps where a second
  pass with findings repairs a wrong computation, not because a FAIL marks the wrong answers.

### 3.2.1 SARA numeric: the full matrix (2026-12-05) ✅

`tools/srvc_verifier_matrix.py`, the same two tables as §2.3. The answer file the verifier saw
is logged whole (`rounds[0].answer` in `agent/rubric_verifier/summary.json`); its value is
graded by the rule of the task's own `tests/test.sh` and set against the trial's reward. The
same rule applied to the final file gives the reward in 70 of 70 trials. v0.1, one round per
trial, 35 tasks. Counts per trial: `outputs/srvc_numeric_verifier_matrix.json`.

| | terminus-2 version | terminus-kira version |
|---|---:|---:|
| Trials with a verifier round (of 35) | 35 | 35 |
| Verified answer already right | 13 | 13 |
| right -> right (file changed) | 10 (4) | 9 (5) |
| right -> wrong | 3 | 4 |
| wrong -> right | 7 | 9 |
| wrong -> wrong (value changed) | 15 (8) | 13 (6) |
| Net change in right answers | +4 | +5 |
| Report passed on a right / wrong answer | 6 / 3 | 4 / 4 |
| Report not passed on a right / wrong answer | 7 / 19 | 9 / 18 |
| Not passed, right answer: kept / turned wrong | 4 / 3 | 5 / 4 |
| Not passed, wrong answer: repaired / still wrong | 7 / 12 | 9 / 9 |
| Section table failed on a right / wrong answer | 6 / 12 | 5 / 15 |
| Fact table failed on a right / wrong answer | 3 / 11 | 5 / 9 |
| Grounded reasoning failed on a right / wrong answer | 6 / 13 | 4 / 14 |

"Passed" is all three rubrics PASS, the counterpart of ACCEPT in §2.3; "not passed" is the
counterpart of REVISE.

- ✅ Every change of the value follows a report that did not pass. After a passed report the
  value stayed in 17 of 17 trials.
- ✅ A passed report is not a sign of a right answer here: 10 of the 17 passed answers are
  right, 7 are wrong (on BrowseComp-Plus 20 of 20 accepted answers were right).
- ✅ The report fails wrong answers more often than right ones, and not by much: 37 of 44
  wrong answers (84%) against 16 of 26 right ones (62%) over the two runs (Fisher exact
  p = 0.045, not corrected for anything). Per rubric the two rates are closer (§3.2).
- ✅ The gain is repair after a failed report: 16 of the 37 wrong answers with a failed report
  are right at the end, and 14 more changed their value and are still wrong. The price is 7 of
  the 16 right answers with a failed report turned wrong.
- 🔶 The table says what followed the round, not what it caused (§1). There is no SARA numeric
  run of the harness without the verifier.

### 3.3 Reader and compaction: use and cost, no ablation ✅

- Reader: one survey per trial; the solver asked for more text in 11 of 35 numeric and 9 of 30
  binary trials (terminus-2), 19 and 16 on terminus-kira. Its share of the cost is 14 to 20%.
- Compaction: one call in 65 SARA trials on terminus-2, none on terminus-kira; 13 automatic
  calls on Airline (terminus-2), 5 on terminus-kira, none on USCIS-AAO. With a 32K window the
  rule documents of SARA do not need it.
- The verifier is the larger share of the cost: 2.07 of 3.44 cents on USCIS-AAO, 2.76 of 7.38
  on Airline.

## 4. Across the two benchmarks 🔶

- **Verifier.** The round changes the outcome where the first answers are mostly wrong and a
  second pass can repair them (SARA numeric 13 of 35 right before the round, Airline 5 of 80:
  +4 to +6). Where the answers that reach it are mostly right it has no net effect
  (BrowseComp-Plus 48 of 50 right: 0; SARA binary and USCIS-AAO: -4 over four runs). On
  BrowseComp-Plus its acceptance is reliable (20 of 20) and its REVISE is mostly a false alarm; on SARA
  numeric a passed report is not reliable (10 of 17 right) and a failed one is what the repairs
  follow (§3.2.1).
- **Reader.** On DeonticBench the rule document is given and small; the reader is a
  convenience with a cost share of 14 to 20% and no ablation. On BrowseComp-Plus the solver
  must look at about 140 documents per question in a 26,624-token context, and the reader is
  what keeps the solver away from the context limit (17 of 50 trials end there without it,
  none with it); its accuracy gain of 8 points is not significant on 50 questions.
- **Not separated by any run:** the 16 points that v0.2 without its reader has over the
  baseline on BrowseComp-Plus.

## 5. Files

- BrowseComp-Plus: `outputs/bcp/<job>/{scores.json,report.json}` for `clm-base-dev50`,
  `bcpsrvc-dev50`, `bcpsrvc2-dev50`, `bcpsrvc2-noreader-dev50`; `outputs/bcp/dev50_failures.json`
  (ends, gold documents, paired tables), `outputs/bcp/dev50_verifier_matrix.json`,
  `outputs/bcp/dev50_cost.json`, `outputs/bcp/dev50_shared_prefix.json`.
- Code: `bcp/roles_noreader.py`, `bcp/skills/bcp_solver_v2_noreader/`,
  `bcp/analysis/{failures,verifier_matrix,cost,shared_prefix}.py`.
- DeonticBench: the `outputs/*_inference_cost.json` files named in [11](11_srvc_harness_design.md);
  `tools/srvc_verifier_matrix.py` and `outputs/srvc_numeric_verifier_matrix.json` (§3.2.1).
