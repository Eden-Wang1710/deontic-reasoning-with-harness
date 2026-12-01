# 04 · Initial Proposal: Enhancing Agentic Deontic Reasoning with Self-Verification and Confidence Calibration

- **Date**: 2026-10-14
- **Status**: this is the thesis direction. It transcribes the independent-study proposal
  (`Proposal_Independent_Study_Zixuan.pdf`, "Enhancing Agentic Deontic Reasoning with
  Self-Verification and Confidence Calibration", Zixuan Wang, JHU CS), which has been reviewed with
  the senior PhD student (Guangyao Dou) and the advisor. The PDF is the authoritative text; this file
  restates it so that every session has the plan in context, and adds repo-specific notes.
- **Replaces**: the earlier version of this file (a Claude-drafted "trace-based confidence" plan,
  2026-09-27). That draft is superseded in full and survives only in git history.
- **This file also holds the project decision log** (§8).
- **Confidence convention**: ✅ = checked directly against code, data or a web page on the date
  given. 🔶 = expectation, inference, or a number taken from a secondary summary.
- **Nothing here has been run.** No trajectories have been collected and no metric computed.

## 1. Background and motivation

Deontic reasoning is the derivation of obligations, permissions and prohibitions from explicit
rules and case-specific facts. DeonticBench benchmarks this across legal and policy domains
([03](03_background_review.md)); DAR studies agentic harnesses that give the model on-demand
access to the rules and tool-assisted reasoning ([03](03_background_review.md) Part II).

In high-stakes domains such as tax, a wrong prediction has a real price: overpayment is lost
money, substantial underpayment draws penalties (Jurayj et al., 2026). Estimating how likely an
answer is to be correct therefore matters in its own right, because it identifies the uncertain
cases that should go to a human.

The project has two goals:

1. **Improve accuracy** of agentic deontic reasoning through self-verification: rubric-based and
   symbolic checks that find reasoning errors and guide answer revision.
2. **Improve reliability** through calibrated confidence in the final answer, so the system can
   decide whether to accept the answer or abstain.

## 2. Proposed approach

A module is integrated into the DAR harness that (a) performs self-verification on a completed
trajectory and (b) estimates the probability that the agent's final answer is correct. Both
verification approaches below **reuse the same model that produced the trajectory**, through
additional inference calls. The input to either approach is a completed candidate trajectory:
case facts, retrieved rules, tool calls, reasoning trace and the candidate answer. Either approach
can feed back to the agent to drive further reasoning and answer revision. Only the rubric-based
approach additionally yields a confidence estimate for the final retained answer.

### 2.1 Rubric-based self-verification

The model reviews its own trajectory and reasoning against a **manually initialised rubric set**
tailored to rule-grounded reasoning. Inspired by process evaluations (Guan et al., 2025,
*Monitoring Monitorability*), the initial rubrics check:

1. **Tool use**: whether tool calls use valid formats and appropriate arguments.
2. **Provision coverage**: whether the agent checked the relevant provisions, including their
   conditions, exceptions and cross-references.
3. **Grounded reasoning**: whether the reasoning follows from those provisions and the case facts.
   Concretely: which provisions were used, and whether their conditions and exceptions were applied
   correctly to the facts.

For each criterion the model reports one of **satisfied / violated / cannot be assessed** from the
available evidence. The agent can then use this feedback to revise its answer.

Two questions are explored on top of this:

- **Rubric → confidence.** How rubric assessments map to a calibrated confidence `p ∈ [0, 1]` that
  the final retained answer is correct. The mapping and its calibration are developed on held-out
  data using the metrics in §3, and the resulting `p` drives the accept / abstain decision.
- **Rubric self-improvement.** Following trajectory-based failure analysis and rubric evolution
  (Wan et al., 2026; Zhu et al., 2026, *SkillCoach*), failed trajectories and verification errors
  are analysed to find recurring failure modes and to propose additions or revisions to the
  criteria.

### 2.2 Symbolic reasoning verification

Inspired by SymDiag (Cui et al., 2026), Prolog is used to check the agent's reasoning. The model
encodes the relevant rules and case facts in Prolog and generates queries that test its
**intermediate conclusions**. When a check fails, the harness tells the agent which step is wrong
and why, and the agent regenerates an answer.

Repo note ✅ (2026-10-14): the DAR container already has `swipl`, and the DAR agent already writes
and runs Prolog programs as part of solving (see [03](03_background_review.md) Part II). The symbolic verifier
reuses that infrastructure but targets intermediate claims, not just the final program.

## 3. Evaluation

Three axes: answer accuracy, confidence calibration, and cost in a practical setting.

### 3.1 Accuracy

Final-answer accuracy **before vs. after** self-verification and answer regeneration.

Repo note ✅: correctness follows DAR's grader, which is exact integer match for numeric answers and
case-insensitive string match otherwise; macro-F1 is used for the binary subdomains
([03](03_background_review.md) §6.3). No ±$1 tolerance. Numbers are not comparable with the DeonticBench
paper without re-scoring (see `CLAUDE.md`).

### 3.2 Confidence calibration

Agreement between predicted confidence and empirical accuracy, measured by ECE and a
confidence-weighted Kuiper-based measure (Radharapu et al., 2025). Both are lower-is-better and
neither measures accuracy.

**ECE** with `M` confidence bins over `N` examples, where `B_m` is the set of examples in bin `m`,
`p̄_m` its mean predicted confidence and `ȳ_m` its empirical accuracy:

```
ECE = Σ_{m=1..M} (|B_m| / N) · |p̄_m − ȳ_m|
```

**Kuiper-based measure**, binning-free. Sort predicted confidences `p_1 ≤ … ≤ p_N` with correctness
labels `y_i ∈ {0, 1}`, set `C_0 = 0`, and compute

```
C_k    = (1/N) · Σ_{i=1..k} p_i · (y_i − p_i),   k = 1..N
Kuiper = max_{0≤k≤N} C_k − min_{0≤k≤N} C_k
```

`C_k` is the cumulative weighted discrepancy over the first `k` examples; the weight `p_i`
emphasises high-confidence predictions. (Formulas transcribed from the proposal; re-check against
Radharapu et al. before they appear in the thesis.)

### 3.3 Cost and efficiency

For numerical tax tasks, follow Jurayj et al. (2026) and report the **average cost per case**,
which counts losses from overpayment, penalties for substantial underpayment, and an assumed cost of
human review. The question is whether **referring low-confidence cases to a human** lowers this
cost compared with (a) accepting every agent answer and (b) sending every case to a human.

The additional **inference cost and latency** introduced by verification and confidence estimation
are reported separately.

Since 2026-11-11 (§8) inference cost is computed from the token counts of a run with a fixed
price card, and latency is neither reported nor used as a limit, because it depends on the
machine and the server settings; see `09` §10.12.

## 4. Experiments

### 4.1 Data

Two roles for data:

| Role | Datasets | Used for |
|---|---|---|
| **Development / calibration** (auxiliary) | RuleArena **NBA** subset (Zhou et al., 2025); ShARC (Saeidi et al., 2018); ConditionalQA (Sun et al., 2022); FOLIO (Han et al., 2024) | Collect labelled DAR trajectories; refine the rubric set; fit and calibrate the rubric → confidence mapping; train representation probes (§5.1) |
| **Evaluation benchmark** | **SARA** tasks within DeonticBench, run through the DAR harness | Test whether confidence methods developed on the auxiliary data transfer; calibration vs. baselines; abstention cost on SARA-Numeric |

Trajectories on the auxiliary datasets are collected with the DAR harness, which means each
auxiliary dataset needs a Harbor adapter in the style of `harbor-deonticbench/adapters/` 🔶 (none
exists yet; see §6).

Repo note ✅: the vendored Harbor datasets hold the 173 `hard` tasks of four subdomains
(sara_numeric 35, sara_binary 30, airline 80, uscis-aao 28); SARA `hard` is therefore 65 tasks
([03](03_background_review.md) Part II). SARA `whole` (100 numeric, 276 binary) exists in DeonticBench but has not
been generated as Harbor tasks 🔶. With sets this small, every reported number needs a confidence
interval.

### 4.2 Models

| Model | Access | Evaluated with |
|---|---|---|
| Open-weight Qwen, e.g. **Qwen3.5-35B-A3B** | Self-hosted, hidden states accessible | Rubric-based self-verification **and** representation-based probing (§5.1) |
| A frontier **API** model | API only | Rubric-based self-verification only |

### 4.3 Evaluation protocol on SARA

- **Calibration**: ECE and Kuiper of the rubric-derived confidence against baselines, in
  particular **self-verbalised confidence** (the model states a number directly). The baseline
  is fixed as the in-context elicitation of [07](07_verbalized_confidence.md) §2.1 (decision
  2026-10-21, §8); measured on Qwen3.5-35B-A3B it is at chance on SARA-Numeric (AUROC 0.35 /
  0.54, ECE 0.69 / 0.59) and uninformative on SARA-Binary.
- **Abstention cost** on SARA-Numeric: the break-even price metric of Jurayj et al. (2026), testing
  whether better confidence estimates reduce the combined cost of prediction errors and human
  review.
- **Overhead**: additional inference cost and latency, reported separately from accuracy.

## 5. Extended exploration

### 5.1 Representation-based confidence probing

For models whose hidden states are accessible (the Qwen model), train lightweight confidence
predictors on representations extracted **during verification**. Following Radharapu et al.
(2025), these are linear probes predicting final-answer correctness, with labels derived from task
ground truth. Compare their calibration and computational overhead with the rubric-based estimate.

### 5.2 Harness distillation

Inspired by Harness-Zero (Ye et al., 2026), distil the behaviours induced by the
self-verification-enhanced harness into the open-weight model. Rubric-guided verification and
correction trajectories (identifying reasoning gaps, inspecting missing rules, revising answers)
serve as fine-tuning supervision for Qwen. The test is whether the fine-tuned model **retains these
behaviours under standard harnesses** (`terminus-2`, Terminus-KIRA) without the added verification
module, evaluated by final-answer accuracy and break-even price.

## 6. Resources and open items

- **No trajectories exist yet** ✅ (re-checked 2026-10-14: `outputs/`, `bootstrap_results/` and
  `jobs/` are gitignored in both subtrees; the HuggingFace dataset carries cases, labels and
  reference Prolog only). Pass-1 trajectories must be produced by running DAR, or obtained from the
  author.
- **Compute**: running DAR needs Docker and `swipl` on a server (see
  [02](02_setup_and_sync.md) for per-machine status). Hosting Qwen3.5-35B-A3B with hidden-state
  access, probe training and distillation need GPUs. This is the resource request the proposal
  supports.
- **Adapters for auxiliary datasets** (RuleArena-NBA, ShARC, ConditionalQA, FOLIO): none exist in
  the vendored code ✅; they have to be written, outside the subtree directories.
- **Where our code lives**: outside `DeonticBench/` and `harbor-deonticbench/` (subtree rule in
  `CLAUDE.md`). The verification module should hook into the harness as a post-trajectory step
  rather than editing Harbor internals, to keep `git subtree pull` clean 🔶 (exact integration
  point to be decided once the harness has been run).
- **Still open from the DAR review**: `kira_deontic_grounded` and `kira_compute_then_answer` are
  missing from the released code ([03](03_background_review.md) §7); ask the author.
- **Not yet fixed**: the exact rubric wording; the functional form of the rubric → confidence
  mapping; which frontier API model; the human-review cost and penalty parameters (take them from
  Jurayj et al.).

## 7. References and where their summaries live

Chinese GPT-written summaries in `paper_review_gpt/` are secondary; check the original before
relying on a number.

| Reference | Role in the proposal | Summary |
|---|---|---|
| Dou et al., 2026a — DeonticBench (arXiv 2604.04443) | Benchmark | `paper_review_gpt/01_deonticbench.md`, [03](03_background_review.md) |
| Dou et al., 2026b — DAR (arXiv 2606.05009) | Harness the module is added to | `paper_review_gpt/02_dar_deontic_reasoning_with_agentic_harnesses.md`, [03](03_background_review.md) Part II |
| Jurayj, Holzenberger, Van Durme, AAAI 2026 — LMs and logic programs for trustworthy tax reasoning | Cost model, break-even price, human-review abstention | `paper_review_gpt/03_trustworthy_tax_reasoning.md` |
| Radharapu et al., 2025 — Calibrating LLM judges (arXiv 2512.22245) | ECE, Kuiper measure, linear probes | `paper_review_gpt/04_calibrating_llm_judges.md` |
| Ye et al., 2026 — Harness-Zero (arXiv 2609.24974) | Harness distillation | `paper_review_gpt/05_harness_zero.md` |
| Cui et al., 2026 — SymDiag (KDD 2026, arXiv 2608.08786) | Prolog-based symbolic verification | `paper_review_gpt/06_symdiag.md` |
| Guan et al., 2025 — Monitoring monitorability (arXiv 2512.18311) | Process-evaluation rubrics | `paper_review_gpt/08_monitoring_monitorability.md` |
| Wan et al., Findings of ACL 2026 — Test-time rubric-guided verification | Rubric evolution | — |
| Zhu et al., 2026 — SkillCoach (arXiv 2607.01874) | Self-evolving rubrics | — |
| Zhou et al., ACL 2025 — RuleArena | Auxiliary data (NBA subset) | — |
| Saeidi et al., EMNLP 2018 — ShARC | Auxiliary data | — |
| Sun, Cohen, Salakhutdinov, ACL 2022 — ConditionalQA | Auxiliary data | — |
| Han et al., EMNLP 2024 — FOLIO | Auxiliary data | — |

## 8. Decision log

| Date | Decision | Rationale |
|---|---|---|
| 2026-09-17 | Both upstream repos vendored as git subtrees; `harbor-deonticbench/datasets/` tracked in git rather than regenerated per machine | Pinned tasks mean every machine evaluates byte-identical inputs; regeneration drifts silently when `DeonticBench/` moves. See `02`. |
| 2026-10-14 | Thesis direction fixed to the reviewed proposal: self-verification (rubric-based + Prolog symbolic) and confidence calibration inside the DAR harness, evaluated by accuracy, ECE/Kuiper and break-even price | Reviewed with the senior PhD student and the advisor. Supersedes the Claude-drafted 2026-09-27 plan and all of its decisions. |
| 2026-10-14 | Verifier reuses the solver model via extra inference calls | As stated in the proposal; keeps the module model-agnostic and applicable to API models. |
| 2026-10-14 | Development on auxiliary datasets (RuleArena-NBA, ShARC, ConditionalQA, FOLIO), evaluation on SARA via DAR | SARA `hard` is too small to both fit and evaluate a calibration mapping; transfer to SARA is itself a research question. |
| 2026-10-14 | Correctness on SARA graded by DAR's rule (exact integer match, macro-F1 for binary) | The module lives in the DAR harness, so it is scored against that harness's own grader. |
| 2026-10-15 | Pass-1 native trajectories use **Qwen3.5-35B-A3B served locally on 0238** (vLLM, bf16, thinking on, sampling left at Harbor's terminus-2 default T 0.7 with the server's top-p/top-k, 16k output tokens per turn; corrected 2026-10-16, an earlier version of this row wrongly said T 1.0), DAR's `terminus-2` × `deonticbench-direct` first, `--n-concurrent 4` | The model the proposal names and the one that degrades under the harness in DAR's Table 1; no OpenRouter key yet; bf16 keeps numbers paper-comparable. Details in `06` §1. |
| 2026-10-15 | Pass-1 scope restricted to **SARA Numeric + SARA Binary** (65 tasks per framing); Airline and USCIS-AAO deferred | SARA is the evaluation benchmark of §4.1 and the break-even analysis needs SARA-Numeric; saves ~2/3 of local compute per pass. |
| 2026-10-16 | Agent timeout is DAR's 600 s × 3 = 1,800 s locally, and **every run reports two accuracies**: at 1,800 s and recomputed at the paper's 600 s limit (trials over 600 s counted wrong) | Local throughput (~60 tok/s) is far below the APIs the paper used; 20/35 Qwen numeric trials exceed 600 s. The 600 s figure is the paper-comparable one, the 1,800 s figure measures reasoning quality. |
| 2026-10-16 | **terminus-2 output truncation**: keep Harbor's 10,000-byte observation limit but run with a truthful marker (`tools/dar_terminus2_local.py`, `AGENT=t2fix`); stock terminus-2 numbers are kept as the paper-comparable row | Stock terminus-2 applies `_limit_output_length` twice, so the model is told "71 interior bytes omitted" when 17,205 bytes of the statute are missing (`06` §1.5). The 10 KB limit itself is part of DAR's task design (the agent navigates the statute with shell tools), so it stays; only the misleading count is fixed. Options considered: (a) stock, (b) 30,000 bytes as in KIRA, (c) 10 KB + truthful marker; owner chose (c), with (a) retained for comparison. |
| 2026-10-16 | **Sampling temperature stays 0.7** (Harbor's terminus-2 default, inherited by KIRA) | DAR's run scripts set no temperature, so the paper's numbers were produced at 0.7 (🔶 inferred; the paper is silent). Qwen's model card recommends 1.0 for thinking mode, but with single-sample n = 35 the difference is below sampling noise; 1.0 is a possible ablation, not the baseline. |
| 2026-10-16 | **Agent time limit stays 600 s × 3 = 1,800 s**, with the 600 s re-scoring always reported alongside | DAR served open models "via vLLM or OpenRouter"; Qwen3.5-35B is in no released run script, so its backend is unknown. Wall-clock limits mix hardware into the result (98% of agent time here is waiting on the LLM at ~17 tok/s per trial); 1,800 s removes the hardware cap locally, the 600 s column keeps the paper's protocol. A token budget is the intended long-term definition. |
| 2026-10-21 | **Confidence-calibration baseline = in-context self-verbalised confidence** (`07` §2.1): one extra turn appended to the agent's own conversation at task completion, asking for the probability that the final answer is exactly correct. The answer-only elicitation is *not* a baseline; it is reclassified as the first verification method (an independent re-solve, `07` §4). | Owner's review of `07`: a baseline must measure the agent's self-assessment in the state the harness leaves it; answer-only hands a fresh judge the full statute and re-solves the case, which is a verifier design (legitimate, since the statute is in the container, but a different thing). Measured baseline on Qwen3.5-35B-A3B: numeric AUROC 0.35 / 0.54 with CIs covering 0.5, mean confidence 0.86–0.90 at accuracy 0.17–0.31; binary ECE 0.09–0.13 but no separation of the 4 errors. Reported metrics: accuracy, mean confidence, AUROC, ECE, Kuiper; Kuiper/Brier lead because ECE's 10 bins are arbitrary (sensitivity ≤ 0.03 here). |
| 2026-10-25 | **Self-verbalised confidence is closed as a baseline** (`07` §2.1–2.4): post-hoc and answer-step (`lastturn`) elicitations give the same near-constant confidence (0.86–0.97) on both harnesses and in the direct setting, with AUROC indistinguishable from 0.5; the elicitation point is not pursued further. **Working target for the module: AUROC ≥ 0.7 and ECE ≤ 0.15 on SARA numeric, both at once.** Next work: rubric-based self-verification and confidence calibration (new session). Open follow-up only: 3–5 draws per answer-step history to separate sampling noise from the format effect behind the binary answer flips (`07` §2.3). | Reviewed with the owner 2026-10-25 on the side-by-side table of `07` §2.4. ECE/Kuiper collapse to \|mean conf − accuracy\| when the confidence is constant, so no change of elicitation timing can improve them; the signal has to come from evidence other than the answer (rubrics, independent re-solve). |
| 2026-10-26 | **First self-verification module = a rubric verifier sub-agent on terminus-2** (`08`): at every completion claim the harness runs a verifier in a fresh `Chat` (same model) with `tools/skills/rubric_verifier/SKILL.md`, the trajectory as the solver saw it (no thinking) and shell access via `environment.exec` (≤ 8 command steps); its report replaces the "Are you sure?" message; ≤ 3 rounds, then the solver must finish with a top-level `confidence`. Base agent t2fix; 1,800 s wall clock unchanged; no new control conditions (compare with `sara-t2fix-run1`); skill hand-written v1, optimisation deferred. **The harness holds no checking logic**: rubrics, evidence rules and the no-alternative-answer rule live in the skill only. | Owner's design review 2026-10-25/26. De-anchoring is the motivation (`07` §2.2 vs §2.1); a separate context also bounds the solver's context growth under up to three repair rounds. Host-side filters would be benchmark-specific hard-coding and were rejected; stock completion semantics are kept so the only change is the confirmation message. |
| 2026-10-26 | **Run-2 of the rubric verifier** (`08` §8): the solver writes a three-section answer file (statute quotes with line numbers, reasoning, `Answer:` last; grader unchanged) via a swapped terminus-2 prompt template; the verifier gets an index of the trajectory and reads the full text from a file in the container; skill v2; no confidence field; vLLM prefix caching switched on for all subsequent runs (`PREFIX_CACHE=0` reproduces the old server). No new control conditions; baseline not re-run. Timed-out trials: protocol number counts them wrong, the file-graded number is reported alongside. | Run-1 (`08` §7.2): repairs happened only on the error class visible in the solver's text (6/24 numeric, all standard-deduction); FUTA / dependents / status were never questioned; 11 timeouts from un-cached prefill contention; three right→wrong cases came from reports that supplied a wrong replacement; stated confidence constant at 100 %. The record and the verifier are both parts of one harness method, so they are not ablated separately (owner). |
| 2026-10-26 | **Run-3 of the rubric verifier** (`08` §9): the answer file's `## Statute` section lists section numbers only and `## Reasoning` is free text (template v2); skill v3 with a fixed four-step plan (locate, read, check, report; `verifier_max_steps=4`), one command step on later rounds, `NO` reserved for violations checked against the file and `UNKNOWN` for leads, an `UNUSED` fact reported as `NO` only with a section that changes what the question asks about, "the facts do not state X" never a `NO` on entailment tasks; the solver's decision text says a `NO` is a checked violation and an `UNKNOWN` a lead; `--n-concurrent 2`; verifier thinking stays on; rounds 3, wall clock 1,800 s. | Owner's decisions after `08` §8.2: the verbatim-quote + line-number requirement cost the solver ≈370 s per numeric trial in search episodes and the verifier re-verified quotes line by line without catching either damage; verifier time is its own generation (59 ms/token) so savings must come from fewer calls, not caching; per-request generation is 24 tok/s at 2 concurrent vs 16 at 4 and the wall clock is per trial. Disabling the verifier's thinking was rejected as a change of method rather than of efficiency. |
| 2026-10-28 | **The method is named the solver-verifier harness** (`08`): terminus-2 solver + rubric verifier sub-agent, run-3 configuration (section-number record, skill v3, four-step verifier). Docs reorganised: one background review `03` (DeonticBench, DAR, data statistics as Parts I–III), this file is the initial proposal `04`, repo map `05`, experiments `06`-`08`. | Owner's naming and ordering choice for the thesis write-up; all cross-references rewritten in the same commit. |
| 2026-10-28 | **Reader-verifier harness, version 1** (`09`): the run-3 solver calls two sub-agents as tools through a top-level `subagent` field in its JSON response (`reader` with a query; `verifier` without arguments); the reader runs in a fresh `Chat` with `tools/skills/reader_v1/SKILL.md`, sees the task text and the query, returns **line ranges** that the harness extracts verbatim (`sed -n`, ≤ 16,000 characters, 3 command steps); the verifier is run-3's mechanics with skill v4. Completion: the prompt says to call the verifier before finishing, and the harness accepts `task_complete` only when the answer file's hash, taken after the episode's commands, equals the hash the verifier last saw; a verified claim ends the trial at once (no "Are you sure?"); an unverified one is bounced, at most twice, then accepted and recorded; a call plus `task_complete` in one response is a call. The solver may still read the rule file itself (counted, not blocked). Reader calls unlimited; 3 verifier rounds; no confidence field; one draw on the 65 SARA tasks; **no control conditions** (no compactor-less / full-statute / second-draw ablations). Version 2 (a compactor that rebuilds the solver's context before a repair) deferred. | Owner's review of GPT's two-stage plan, 2026-10-28. The solver's conversation, not retrieval, is the bottleneck: SARA's statute is 6.1k tokens, so direct reasoning already sees all of it and any retrieval can only lose information; the harness has to win on a clean context, tool arithmetic and verification. Line ranges rather than model-copied text because a 6k-token copy would cost ≈6 min of generation at 59 ms/token; a hash gate rather than prompt-only because run-3's Qwen ignored skill-level budget rules; the gate holds no checking logic. The JSON field keeps terminus-2's text-based loop and parser unchanged. |
| 2026-10-28 | **One skill per role; verifier rubrics reorganised to four** (`09` §5–6): the solver's prompt is the stock terminus-2 template plus the `subagent` field and a `{skill}` slot filled from `tools/skills/solver_v1/SKILL.md`; skill v4 has four rubrics in the proposal's order, tool use → provision coverage → provision selection and application → grounded reasoning (v3's format check dropped, not moved to the harness; v3's rubric 5 split into "done with a tool" under 1 and "reproduces" under 4; selection before grounding). Coverage is defined once, in the reader's and the verifier's skills alike: a provision is covered when its text with its conditions and exceptions has reached the solver; the reader's job is to make it true, the verifier's to check it. The verifier keeps reading the full trajectory from the container file. All three skills shortened. | Owner's review 2026-10-28: the solver prompt had grown too far from the baseline's; a multi-agent design should decouple responsibilities, so each check sits with the agent that has the inputs for it (the reader has neither the answer file nor the trajectory and is stateless, so it cannot check coverage); a hard-coded format gate in the harness was rejected as benchmark-specific. |
| 2026-10-31 | **GPU use on BRTX always goes through Slurm** (`srun`/`sbatch`), including long-lived vLLM servers; we never start GPU processes directly on a node, and every job verifies at start that its allocated GPUs are actually free (`02` §3.1) | The lab wiki rule. On 2026-10-30 another user's two vLLM servers were found running outside Slurm on brtx602 for 32 and 11 days, invisible to `squeue`, so Slurm could hand their GPUs to a new job and collide. Bypassing Slurm ourselves would make the problem worse; the 24 h `ba100` limit is handled by a restartable `sbatch` script instead. **Every vLLM job carries a time limit of at most 24 h; no server is left running indefinitely**, and the 0238 server is stopped whenever no run needs it (stopped 2026-10-31 after 25 h idle). |
| 2026-11-01 | **Reader-verifier harness: prompt v2 and a protocol correction, no interception** (`09` §2, §6, §9). After `rv-smoke1` (both solvers `cat` the statute first; one sent the reader call as a shell keystroke, the other put `subagent` inside a command object, got a parse error and abandoned the reader) the fix is prompt-level plus one mechanical correction: template v2 shows a complete sub-agent-call response as a second example and says the field is top-level; solver skill v2 opens with "read the rule document through the reader, never yourself" and prescribes a broad reader call as the first response; the harness refuses to send a misplaced call to the shell and returns the correct form instead (counted, flagged in the verifier index). Reads of the rule file stay allowed and counted. A harness-forced first reader call (two-stage) is the fallback if v2 does not stop the self-reads; not adopted now. | Owner's decision 2026-11-01 after the smoke1 diagnosis: the solvers knew the reader existed and misplaced the call, so the problem is salience and position, not knowledge; a format error in the harness's own protocol is benchmark-independent and can be corrected mechanically, while blocking file reads was rejected on 2026-10-28 as a hard-coded gate. The owner also restated: on 0238 the vLLM server is stopped as soon as a run finishes. |
| 2026-11-01 | **Reader-verifier harness, first numeric run with a capped verifier** (`09` §9.3): `verifier_max_tokens=6000` (new setting, output cap per verifier call incl. thinking) and `verifier_max_steps=3`; the broad first reader call stays as is; all 35 SARA numeric tasks, one draw, no binary. Verifier skill v4 revised in place: suggested actions name a provision for a reader query, never a shell command on the rule file. | Owner's decision after `rv-smoke2`: the verifier took 63% of the numeric trial's 1,800 s (8–13k completion tokens per round) and its suggested `sed` was the only self-read of the statute. Numeric is where the harness has to beat direct reasoning (run-3: 0.400 vs 0.435), so it goes first. |
| 2026-11-10 | **Compactor implemented as a callable tool; reader-verifier-compactor harness** (`09` §10): the solver calls `"subagent": {"name": "compactor"}`; the compactor selects rule-file line ranges and solver step numbers and writes nothing; the harness snaps ranges to outline boundaries, restores sections the answer file cites, extracts the text verbatim and rebuilds the solver's context as task + one state page. Triggers: solver call, recommendation after a report with a NO (`compact_after_report=hint`), context note at 16k tokens, forced at 30k; at most 3 per task; 180 s per call with one retry without thinking. Verifier: thinking on, no output cap, `verifier_max_steps=3`. `AGENT=t2rvc`. | Owner's decisions 2026-11-09/10, following SelfCompact (arXiv 2609.37725v1) in making compaction a tool. "Select, do not write" keeps model-written text out of the solver's context: in the first replays free-text notes carried the verifier's conclusions and values. |
| 2026-11-10 | **Debugging on failed tasks is allowed within one boundary** (`09` §10): harness, skills and prompts are debugged on the tasks `rv-run1-numeric` got wrong, by offline replay of the compactor call (`tools/replay_compactor.py`) and small smoke runs; **no answer may leak and no hint may go beyond the harness level** (no task, case fact, provision or value in any skill, prompt or guard; gold labels never enter a prompt). | Owner's instruction. Consequence recorded in `09` §10.7: these tasks are no longer a clean test set for this harness, so final numbers carry that caveat. |
| 2026-11-10 | **Wall-clock limits for the reader and the verifier, with one fallback to no thinking** (`09` §10.9): one reader call gets 180 s and one verifier round 300 s; the model call in flight at the limit is cancelled and sent again with thinking disabled, and the run continues without thinking under a fresh limit, keeping the command steps already done; a second expiry ends the run without a result. Thinking stays on by default. A verifier round that ends without a report (time limit, step budget, context limit) no longer counts as a verified round. Defaults of `t2rv` and `t2rvc`; `t2verify` is unchanged. | Owner's decision after `rvc-smoke2-auto`: uncapped verifier rounds took 219–836 s and single reader calls up to 698 s of a 1,800 s trial, so no repair after the first report had time to finish (`09` §10.7). The reader takes the compactor's 180 s; the verifier takes 300 s because 180 s would end the thinking phase inside the first model call in most rounds, which would undo the decision to keep its thinking on. |
| 2026-11-11 | **No wall-clock limit decides a result; inference cost is the second metric next to accuracy** (`09` §10.12). Cost = tokens of a trial times a fixed price card, `tools/pricing/price_card.json`: 0.14 / 1.00 / 0.05 USD per million input / output / cache-read tokens, the OpenRouter prices of `qwen/qwen3.5-35b-a3b` fetched 2026-11-11 (raw responses stored next to the card; the card is not updated later). Two numbers per run: the cost without a cache (upper bound) and with a prompt cache simulated offline inside each trial (the prefix a prompt shares with an earlier prompt of the same trial is billed at the cache-read price). Nothing is cached across tasks; each task is priced on its own. Reported in cents per task and as a multiple of the baseline harness (`tools/inference_cost.py`). The metric is called **inference cost**; it is not the break-even price of §3.3, which prices errors and human review | Owner's decision: wall-clock time varies too much with the machine, the vLLM settings and the number of concurrent trials to be a limit or a metric (`rvc-run1-numeric` lost 14 of 35 trials to the 1,800 s limit at two concurrent trials, `09` §10.10). Token counts do not depend on any of these. A fixed card keeps runs made on different days comparable; the simulated cache is used because the local server's cache behaviour is a property of its configuration, and a provider's is not observable from here |
| 2026-11-11 | **Stopping rules without time** (`09` §10.12): (1) a **cost budget of 0.15 USD per task** at the no-cache price, checked before every solver step; the step in progress is finished and the answer file is graded as it is (`cost_budget_usd`, `tools/dar_cost_ledger.py`). (2) Sub-agent runs are bounded by **output tokens** instead of seconds, with the same single fallback to no thinking: reader 8,000, verifier 12,000, compactor 4,000 per run. (3) Every model call carries `max_tokens=16384`, the per-turn limit of 2026-10-15. (4) The request timeout (7,200 s) and Harbor's agent timeout (600 s x 24) remain as safety nets against a hung server; a trial that reaches one is an infrastructure failure and is rerun, not scored. The wall-clock limits of 2026-11-10 are off by default and kept only to reproduce `rvc-run1-numeric` | Chosen by Claude under the owner's delegation ("no time-outs, cost as the metric"), from the measured distributions: the costliest trial on record cost 11.7 cents and the costliest harness averages 6.5 cents on SARA numeric, so 15 cents stops only runaway trials; the sub-agent limits sit near the 95th percentile of the run without limits (`rv-run1-numeric`: reader 9.7k, verifier 12.0k; compactor 2.7k). Found on the way ✅: litellm's default request timeout of 600 s had been cutting long solver replies all along (longest replies on record end at 573-596 s; 8 solver requests in the four numeric runs have no reply), so earlier runs had a hidden time limit per call |
| 2026-10-31 | **Harbor job dirs are gitignored again** (`02` §4): `harbor-deonticbench/jobs/` (about 470 MB, 16k files) was tracked only from 2026-10-27 for the machine switch; from 2026-10-31 it is ignored and stays on the machine that produced it, while the small summaries in `outputs/` and `DeonticBench/outputs/` remain tracked. The jobs committed up to `rv-smoke1` stay in history (commit `0dc69015`) | The switch is done and every machine now has its own clone; committing every job directory bloats the public repo for no sync benefit. Numbers live in `claude_docs/`; raw jobs can be restored from history or copied with `rsync` when needed |
| 2026-11-17 | **No compactor agent; context management deferred** (`10` §1): the third harness drops the compactor sub-agent of `09` §10 and does not add a light context manager yet. Revisit when a benchmark has a rule document above the inline limit or trajectories that approach the context window | Owner with the PhD senior: compaction is not the bottleneck on the current benchmark. In `rvc-cost1-numeric` the compactor was called in 1 of 35 trials (0.02 cents per task); the errors are missed provisions and facts (`09` §10.11). |
| 2026-11-17 | **Rule document in the solver's first message when it is small** (`10` §2.1): at most `rule_inline_max_chars` = 60,000 characters goes verbatim into the solver template before the skill, and the reader is off; above the limit the solver uses the reader as in `09` | The SARA statute file is 27,196 characters (about 6.1k tokens); printing it once costs less than the reader calls (1.75 cents per task in `rvc-cost1-numeric`) and removes the case where the solver never asks for a provision it does not know exists. |
| 2026-11-17 | **The harness must stay benchmark-independent; what is checked lives in skills** (`10` §1, §2.2): the verifier is a list of check skills (`section_table`, `fact_table`, `grounded_reasoning`; `process` optional) that share one report format (`table`, `verdict`, `findings` with a verbatim `rule_text`, `notes`). The Python code only validates the shape, searches the rule document for each quote, merges reports, counts rounds and gates `task_complete`. The proposal to let the harness judge process rubrics from the trajectory was rejected | Owner: "这个有点太过拟合了，我们希望这个harness比较通用，也就是这个架构在别的benchmark也能用（skills具体的内容可以改）". Coverage as two tables that must be filled row by row (owner: "可以，拆成两个skill") replaces one rubric list read in one context. |
| 2026-11-17 | **Findings are claims: quote check, UNSUPPORTED status, rebuttal, answer-format guard** (`10` §2.3): a finding whose quote is not in the rule document does not block (status UNSUPPORTED, shown as a lead); the solver may leave the file unchanged and send a rebuttal, on which the checks with findings run again; an answer file without the four headings is sent back without using a round (at most twice); at most 3 rounds, then the file is accepted as it stands | A check can be wrong, and with three checks a wrong finding is more likely than with one verifier; the harness can test a quote mechanically but not a judgment. The guard exists because the first smoke run produced answer files with only the answer line. |
| 2026-11-17 | **Checks read the case text as complete (check format v2), pending the owner's confirmation** (`10` §6.3): `check_report_v2/FORMAT.md` says that what the case does not mention did not happen, so a condition that requires an absence is met when the case is silent and "the case does not say" is never a finding. Used for `sc-run1-binary`; v1 remains the code default and was used for both numeric runs. If the owner judges it beyond a harness-level hint, revert to v1 and rerun binary | With v1 the checks failed a correct binary answer because the case was silent on a negative condition, and the solver flipped it (`sc-smoke2`, `sc-smoke3-binary` 0/2; with v2 `sc-smoke4-binary` 3/3). The rule names no task, provision or value, but it is a convention of the benchmark's case descriptions (closed world), which is why it is recorded as a judgment call made by Claude, not yet confirmed. |
| 2026-11-17 | **Qwen3.8-27B tried as a second local model, SARA numeric only** (`10` §7.3, `06` §2): served on 0238 with the same script (`MODEL_DIR`, `SERVED_NAME=qwen3.8-27b`, `MAX_NUM_SEQS=16`), run with `MODEL=qwen3.8-27b AGENT=t2sc`, 16 concurrent trials and `AGENT_TIMEOUT_MULT=96` (16 h per trial instead of 4 h, because a request gets only about 3.7 output tokens/s; the cost budget must remain the only stopping rule). The per-task budget during the run uses the Qwen3.5 price card (same token allowance for both models); cost is reported with both that card and the model's own OpenRouter price (`tools/pricing/price_card_qwen3.8-27b.json`, 0.15 / 1.875 / 0.0375, fetched 2026-11-17) | Owner asked for a newer or stronger model than Qwen3.5-35B-A3B and limited the trial to numeric. One budget card keeps the stopping rule identical across models; the second card shows what the run would cost at that model's price. |
| 2026-11-19 | **The complete harness is solver-reader-verifier-compaction, v0.1** (`11`): four roles; the reader and compaction are built on the solver's context (the solver's messages plus one appended user message, so the prefix is read from the prompt cache); the verifier stays in contexts of its own; the context role is named *compaction*, not *compactor*; the reader stays although no DAR rule document needs one for its size; the harness is to be carried to KIRA after terminus-2 and to BrowseComp-Plus. `11` is a design proposal: the verifier changes (§4) and the settings in §8 are not decided | Owner's decision. A sub-agent with its own system prompt cannot reuse the solver's cached prefix; an appended message can (as in Claude Code and Codex compaction). The reader is there to keep the solver's context clean, which matters on BrowseComp-Plus. CLM studies compaction there with a forced 32K harness window, so contexts of tens of thousands of tokens with repetition are a fair setting. The verifier must not see the solver's reasoning. |
| 2026-11-19 | **Baseline rows of the paper table take their accuracy from the DAR paper**: SARA numeric with Qwen3.5-35B-A3B, direct reasoning 12/35 (34.0%) and terminus-2 8/35 (22.9%). Their cost columns come from our own runs (direct 1.30 cents, `10` §7.4; terminus-2 1.75 / 1.54 cents, `09` §10.12), whose accuracies differ (direct 43.5% exact match; terminus-2 2/35 under the cost protocol), so the table needs a note that accuracy and cost of these rows are from different runs | Owner's decision: the published numbers are the baseline. The note is ours: the paper reports no cost. |
| 2026-11-20 | **Verifier, window and cost column of v0.1** (`11` §3.3, §3.4, §4, §5): the thinking of a rubric is never thrown away (a reply cut inside its thinking is handed to the second call as notes); the verifier runs one round per task, with no rebuttal and no re-check of a corrected file; all three rubrics stay (section table, fact table, grounded reasoning), and a check is now called a rubric with its rubric table; compaction gets a 32K window and the solver may call it itself; the price with cache is the headline cost. Proposed and waiting for confirmation: answer-file writes through a harness channel instead of the terminal, the rule document reaching the solver only through the reader on SARA, the budget at the price with cache | Owner's decisions after the numbers of `11` §2: 2.06 cents per task were thrown away at the output limit; rounds 2 and 3 held 55% of the check output and all 8 corrections came after round 1 (looking back, one round gives 18/35 against 19/35); the answer file sits in the solver's context about 7 times. A 32K window follows the CLM setting; on SARA it does not fire, so compaction there is the solver's own call. |
| 2026-11-20 | **v0.1 confirmed and built as `AGENT=t2srvc`** (`11` §8, §9): the owner confirmed the six open points (check is renamed rubric with skill directories `rubric_*`; on SARA the rule document leaves the solver's first message and comes through the reader, the verifier keeps the full text; files are written through the `write_file` field of a solver response; the rubric output limit stays 8,000; the 0.15 USD budget is counted at the with-cache price; the reader thinks under the keep-thinking rule, compaction writes its page without thinking). Order of work: SARA numeric and binary in full with Qwen3.5-35B-A3B, then the KIRA adapter | Owner's go-ahead of 2026-11-20. The report-format wording that reads the case text as complete (`rubric_report_v3`, taken over from check format v2) is still unconfirmed and is used for both subsets. |
| 2026-11-20 | **Generic changes to the harness made during the unattended v0.1 runs** (`11` §9-§11; for the owner to review): a reader query that begins with line ranges is served by the harness without a model call; a reader result that inserts nothing names the ranges already in the solver's context; compaction counts turns (a user message, the reply, its tool messages) instead of message pairs; a solver reply whose objects are left open is closed the way the stock parser closes it before the harness reads its fields (`reply_object`); the cost ledger's prompt text includes tool definitions and tool calls. | Each one came from a smoke or a running trial and none is specific to a task or a benchmark: the solver copied outline rows as queries and paid a model branch for text it already had (`kirasrvc-smoke1`: 54% of the cost); a tool-call conversation is not a strict user/assistant alternation; the stock parser repaired a reply that our reading then took the inner object of, so a `write_file` was dropped without a note (7 of 65 trials of `srvc-run1`); a request with tools and one without do not share a cache prefix. |
| 2026-11-20 | **`srvc-run1` was not restarted after the `write_file` fix** (`11` §10.5; for the owner to review): the two full runs (SARA numeric 17/35 at 6.01 / 4.74 cents without / with cache, binary 24/30 at 3.68 / 3.04) are on commit `b158eddd`, before the fix in `1eafe0a0`. They are reported as the first full runs with the bug stated; the number for the paper table should come from a rerun on the fixed code. | The fix landed 85 minutes into a run of about six hours on a saturated server, the affected trials still wrote their file from the terminal, and a restart would have left no full run by the morning. The cost of this choice: the first full-run numbers carry a known defect in 7 trials. |
| 2026-11-20 | **The KIRA adapter is a class placed over KIRA's loop, not a copy of the harness** (`AGENT=kirasrvc`, `11` §11): `KiraSRVC` puts KIRA's agent under the SRVC classes in the class order; the four harness calls are native tools; reader, compaction and rubric skills are the same files; only the solver skill and the template have a tool-call version. Smoked on 3 tasks, not run in full. | It is the test of the claim that the harness is separate from the base agent (owner, 2026-11-19: the architecture should carry to other agents and benchmarks). A full KIRA run did not fit in the night next to the two SARA runs. |
| 2026-11-20 | **KIRA is run with the harness only, no KIRA baseline of our own** (owner; `11` §11.1): `kirasrvc-run1` on SARA with Qwen3.5-35B-A3B gives numeric 18/35 at 5.78 / 4.40 cents per task (no cache / with cache) and binary 26/30 at 3.37 / 2.77, on the code with the `write_file` fix. | The owner asked for the harness architecture on KIRA and no baseline run. The result is the evidence that the architecture carries to a second base agent: same accuracy range and cost as on terminus-2 (17/35 at 4.74, 24/30 at 3.04). |
| 2026-11-20 | **Names of the two versions of the harness**: the *solver-reader-verifier-compaction terminus-2-harness v0.1* (`AGENT=t2srvc`) and the *solver-reader-verifier-compaction terminus-kira-harness v0.1* (`AGENT=kirasrvc`). Identifiers in code and logs stay as they are (`t2srvc`, `kirasrvc`, `srvc-v0.1`). | Owner's wording. With the harness running on two base agents (`11` §11.1) a name without the base agent no longer says which run is meant. |
| 2026-11-20 | **BrowseComp-Plus: baseline and BCP-harness v0.1** (`12`): the model is Qwen3.5-9B zero-shot; the solver is the main loop of the CLM agent and compaction is CLM's context-file editing; the reader has a context of its own without a harness window, its work does not enter the solver's context, and it returns only what is useful, as verbatim excerpts or as its own summary (both versions are tried); development runs on a subset (150 questions, proposed in `12` §3.5); a baseline with the CLM agent's own harness is run first on that subset, as close to the paper as the released material allows; the method is called the *solver-reader-verifier-compaction BCP-harness v0.1* (`bcpsrvc`). `12` is a design proposal: retriever, judge, the verifier's rubrics and the limits in its §10 are not decided | Owner's decisions. The reader departs from the 2026-11-19 decision (a branch of the solver's context): the solver is held to a 26.6K window on this benchmark and cannot carry the reader's searches. The RL checkpoint of the CLM paper is not released, and neither are its BCP task, search tools and judge, so the baseline is a reconstruction and its number is our own. |
| 2026-11-21 | **BrowseComp-Plus: retriever, judge, order of work, development set** (`12` §1, §3.5): the retriever is Qwen3-Embedding-8B with BCP's pre-built index; the judge is Qwen3.5-35B-A3B from disk; the baseline (`clm-base`) is brought up first and the construction of v0.1 is discussed further after it; the development set is `dev50` instead of 150 questions, as the first 50 of one committed order of the 830 ids (`smoke5` ⊂ `dev50` ⊂ `dev150`), with the number fixed after the smoke run so that one run stays under about 6 hours; `dev150` is kept for one confirmation of the baseline against the best v0.1 configuration | Owner's decisions; 150 questions per run are too many when 35 SARA numeric cases take 6 hours. 50 questions separate two arms only when they differ by roughly 20 points 🔶, so `dev50` is read through the process measures and the accuracy claim waits for `dev150`. |
| 2026-11-21 | **BrowseComp-Plus baseline built; choices made while building it** (`12` §3, §4, §11; for the owner to review): the sandbox has no network except the tools server (Harbor's allowlist mode); retrieval is an exact matrix product with `torch` instead of FAISS; the tools server encodes queries with a real newline in the prefix, as BCP's search tool does, although the paper's Table 2 is reproduced only with `\\n` as two characters; the judge prompt is the template of BCP's `evaluate_run.py`, not `GRADER_TEMPLATE` of `prompts.py`; the baseline keeps the released `command_timeout` of 120 s; 16 concurrent trials; all plain-text data, tasks and jobs live under `~/data/browsecomp-plus/`, outside the repository | BCP is a fixed-corpus benchmark, so the open web must not be reachable. The `evaluate_run.py` template is the one BCP wrote for an open-weight judge. A baseline is not tuned: the smoke run wrote no answer file in 5 of 5 questions and the configuration was left as released. |
| 2026-11-21 | **BCP-harness v0.1 confirmed** (`12` §5): the solver searches itself; every document of the top 10 that the question has not seen is read by the reader, once, up to 8,192 tokens, one call per document, and the solver receives excerpts (v0.1) or a summary (v0.2); `read <docid> "<what to look for>"` has a document read again; the solver keeps a state table (goal, found, conclusions, next, best answer); the verifier is one model call in one round; **the harness carries text and does not judge**: no evidence ledger written by the harness, no harness checks of citations; if a run ends without an answer file, the answer is taken from the state table. This replaces the 2026-11-20 sketch in which the solver had no search and the reader searched for it | Owner's decisions. An evidence ledger and checks coded into the harness would fit this benchmark and not be a method (owner: "not research enough"). Nobody chooses which documents are read because only 40% of a search's results are new to the question, so reading every new one costs about 11,500 tokens per search, about as much as choosing from the 5,000 tokens of snippets, and no document is judged by its first 512 tokens. The fallback answer is the rule already used on SARA. |
| 2026-11-21 | **BCP v0.1 built; four choices made while building it, for the owner to review** (`12` §12): the reader runs **without thinking** and writes one visible scan line first; the reader **extracts and grades** (strong, weak, none) instead of deciding relevant or not; the second-reading command is `read_document`, not `read`; a document's excerpt text is shown once, later searches show its line ranges only. **Baseline `clm-base-dev50`: 14 of 50, 28.0%** (`12` §11.4; paper 28.8%), 36 questions without an answer | Measured on 20 questions outside `dev150`: with thinking 43 of 54 reading calls were cut at 2,000 output tokens, and a question needs about 100 reading calls; a filtering reader passed on 34 to 36% of the gold documents, the extracting reader 81%. `read` is a shell builtin. The solver repeats near-identical searches and repeated excerpt text filled its context. |
| 2026-11-23 | **BCP-harness v0.2: the reader sees the first 512 tokens of a document and decides itself whether to open more, how much and which part** (`12` §13). It replaces the v0.2 planned before (a summary instead of excerpts). A small loss of accuracy against v0.1 is accepted for a lower cost | Owner's decision. v0.1's accuracy (54.0% on `dev50`) is wanted, its cost (11.3 PFLOPs per question, 3.5 times the baseline) is not; the reader is 85% of that cost and 87% of its input goes to documents it grades `none`. The summary variant would not have saved any reading |
| 2026-11-23 | **v0.2 built; choices made while building it, for the owner to review** (`12` §13.1, §13.2): the reader gets two actions, `OPEN: a-b` (lines, at most 2,000 tokens) and `FIND: phrases` (a text lookup by the harness, at most 800 tokens), at most 3 per document; **every reply carries a grade and lines, and the result of a document accumulates** (the highest grade given with lines; a later reply does not take back earlier lines); only lines shown to the reader can be passed on; `read_document` uses the same reader; the solver's skill text is changed to say what the reader does (`bcp_solver_v2`); the roles' compute is reported by v0.1's rule and with a conversation's repeated prefix counted once; every sandbox has a 4 GB memory limit | Measured before the run on 120 questions outside `dev150`: with a reader that either asked for more or gave its result, gold documents passed on fell from 91.7% (v0.1) to 68.3%, because after its own FINDs the reader graded like a verifier of the whole question; with a grade in every reply it is 90.0%, at about half of v0.1's reader tokens per document. The memory limit follows the run that was stopped on 2026-11-22 by a 32 GB command of the solver (`13` §6) |
| 2026-11-24 | **The terminus-2-harness v0.1 (`AGENT=t2srvc`) is run on Airline and USCIS-AAO as it is, without a baseline on them** (owner: run them, no baseline, the rest left to the session). Decided in the session, for the owner to review: the skills and parameters are frozen, since two smoke tasks per subset showed that the reader and the section table find usable units in both kinds of document (`11` §12.1). **SARA is not run again** (owner, the same day): its rows stay those of `srvc-run1` | The two subsets are then tasks the skills were not written against, which is the test of whether the architecture carries over. `srvc-run1` ran before the `write_file` fix, which 7 of 65 trials met (6 ended right); a rerun costs about 6 hours and moves the numbers by sampling noise more than by the fix, so the table gets a note instead |
| 2026-11-29 | **The terminus-kira-harness v0.1 (`AGENT=kirasrvc`) is also run on Airline and USCIS-AAO** (owner), frozen like the terminus-2 version and without a baseline (`11` §12.3) | Both versions of the harness then have a result on all four DAR subsets |
| 2026-11-30 | **v0.2 of the solver-reader-verifier-compaction harness** (`AGENT=t2srvc2`, `AGENT=kirasrvc2`; owner: start from USCIS-AAO on the terminus-kira version, call it v0.2, target better than the DAR paper; the content was left to the session, for the owner to review). v0.2 = v0.1 with two skills changed (`11` §13.2): **report format v4**, in which silence of the case or of the rule document no longer proves a finding and every finding is labelled with its ground (`rests_on`: stated or silence) and its effect (`affects_answer`); **solver skill v6**, in which the answer value changes only on a finding that holds and rests on stated text. The harness prints the labels and does not act on them. Also in the code: a terminus-kira reply that ends inside a tool call is handled as a cut reply. The closed-world ground rule of 2026-11-17 is thereby narrowed to a shield for the answer file. Not included, left to the owner: a line for the solver on keeping stated facts apart from what a party claims. The v0.1 numbers on USCIS-AAO stay the held-out ones | On USCIS-AAO the verifier round of v0.1 lost 4 tasks in the terminus-kira run and won none; 3 of the 4 findings behind it rest on what a case summary or a statute excerpt does not say, which the v3 ground rule (written for SARA) licenses (`11` §13.1). Labels keep the decision with the solver, so the architecture stays usable on other benchmarks |
| 2026-11-30 | Solver skill v7 adds one line of reasoning guidance (step 2: what the case states as having happened is kept apart from what it reports someone as claiming, arguing or having decided), tried with the v0.2 agents on USCIS-AAO and SARA binary. | Owner's approval ("可以这么加，试试吧"). The verifier round of v0.2 no longer loses on USCIS-AAO but cannot lift the first answers, and nine tasks are wrong in every run; this line is the only identified lever on the first answers. It is derived from reading test-set errors, so the numbers are not held-out (`11` §13.4). |
