# DeonticReasoningWithHarness

Master's thesis on LLM **deontic reasoning** (applying explicit rules and policies to case facts),
built on two papers by a senior PhD student in the same group, Guangyao Dou (JHU, Van Durme):
**DeonticBench** (arXiv 2604.04443, vendored at `DeonticBench/`) and **DAR: Deontic Reasoning with
Agentic Harnesses** (arXiv 2606.05009, vendored at `harbor-deonticbench/`).

The owner works on lab cluster machines (0238, a DGX Spark with Docker; 601-606, the
GPU nodes), so **this git repo is the only shared state** — anything worth keeping must be committed
and pushed. See `claude_docs/02_setup_and_sync.md` for per-machine status. **On BRTX (601–606) the
lab wiki is binding** (`02` §3.0): GPU work only through Slurm with a time limit, storage only on
`local1`/`nvme1` under the user's directory, nothing large in `$HOME`. Never start a GPU job or a
model server there unless the owner asks for it in that conversation.

## Docs: `claude_docs/`

All project documentation lives in `claude_docs/`. Read the relevant file before acting; do not rely
on this summary alone.

| File | What it contains | Read it when |
|---|---|---|
| **Orientation** | | |
| `claude_docs/01_project_overview.md` | What the thesis is and what it builds on, repo layout, references, repo visibility | Starting a session; unsure what belongs where |
| `claude_docs/02_setup_and_sync.md` | The cluster machines (0238 DGX Spark, 601-606 GPU nodes) and their verified state, project env setup, sync workflow between them, regenerating `datasets/`, pulling both subtrees | Setting up or running anything on either machine; syncing; updating either subtree |
| **Background review** | | |
| `claude_docs/03_background_review.md` | Background review in three parts. Part I (§1–4): close reading of DeonticBench — task/eval/training summary, headline results, verified problems (✅) vs. hypotheses (🔶), the reference-Prolog scan. Part II (§5–9): close reading of DAR — what the harness actually does, grading differences vs. DeonticBench, gaps in the released code, what DAR leaves open. Part III (§10–17): measured sizes — case counts per domain/split, label balance, statute and prompt token counts, exactly which data DAR uses | Designing experiments; before trusting any number from either paper; working with `harbor-deonticbench/`; sizing any experiment or choosing splits |
| **Proposal and repo** | | |
| `claude_docs/04_initial_proposal.md` | The initial thesis proposal (reviewed with the PhD senior and advisor): self-verification (rubric-based + Prolog symbolic) and confidence calibration inside the DAR harness, evaluated by accuracy, ECE/Kuiper and break-even price; data, models, extensions (probes, harness distillation), open items, and the decision log | Writing the thesis; designing or running any verification or confidence experiment; recording any project-level decision |
| `claude_docs/05_repo_additions.md` | File map of everything we added outside (and the two edits inside) the vendored subtrees: what each `tools/` script does, how they fit together, which paths are gitignored artifacts | Adding, renaming or looking for one of our own files; orienting in the repo |
| **Experiments** | | |
| `claude_docs/06_native_trajectories.md` | Log of pass-1 ("native") DAR trajectories per model: how each model was served (vLLM settings), harness configuration, runs, scores, and observed failure modes | Running or analysing a baseline trajectory; choosing serving/harness settings for a new model (§2: Qwen3.8-27B) |
| `claude_docs/07_verbalized_confidence.md` | Self-verbalised confidence baseline on the native trajectories: method (in-context vs. answer-only elicitation, plus the answer-step `lastturn` / direct `joint` variants), calibration results (ECE, Kuiper, Brier, AUROC, selective accuracy) per harness and subdomain, observations | Running or comparing any confidence estimate; before designing the rubric → confidence mapping |
| `claude_docs/08_solver_verifier_harness.md` | The **solver-verifier harness** (the method's name since 2026-10-28): rubric verifier sub-agent on terminus-2, why a separate context, the completion-claim protocol, what the verifier sees/returns, SKILL.md v1/v2 structure, per-trial logs, run-1, run-2 (derivation record, index packet) and run-3 (section-number record, skill v3, four-step verifier) settings and results; rerun without time-outs (§10, `sv-cost1-numeric`) | Running or changing the verifier (`AGENT=t2verify`), editing `tools/skills/rubric_verifier_v3/SKILL.md`, analysing its reports or the rubric → confidence mapping |
| `claude_docs/09_reader_verifier_harness.md` | The **reader-verifier harness** (2026-10-28) and its version 2, the **reader-verifier-compactor harness** (§10, 2026-11-10). v1: the solver calls a reader sub-agent (returns verbatim rule-file lines by line range) and the verifier through a `subagent` field in its JSON response; completion gate by answer-file hash; one skill per role (solver v2, reader v1, verifier v4 with four rubrics), protocol correction for misplaced calls, logs, smoke runs, `rv-run1-numeric`. v2 (§10): a compactor sub-agent that selects rule line ranges and solver steps, the harness rebuilds the solver context as task + one state page; triggers, guards, offline replay debugging, `rvc-smoke` runs; wall-clock limits with a no-thinking fallback for the reader and the verifier (§10.9); first full run `rvc-run1-numeric` (§10.10: 13/35, no gain over `rv-run1-numeric`, 14 timeouts); error attribution of that run, harness vs model (§10.11); the protocol without time-outs (§10.12, 2026-11-11): inference cost as the second metric (price card, simulated prompt cache, call ledger), cost budget per task, output-token limits for the sub-agents, and the three reruns under it (baseline 2/35, solver-verifier 15/35, reader-verifier-compactor 17/35, at 1.75 / 7.07 / 6.51 cents per task). Overview figures in `claude_docs/figures/` | Running or changing `AGENT=t2rv` or `AGENT=t2rvc`, editing `tools/skills/solver_v2/`, `solver_v3/`, `reader_v1/`, `compactor_v1/` or `rubric_verifier_v4/SKILL.md`, analysing compactions or failure causes; computing or reporting the cost of any run (`tools/inference_cost.py`) |
| `claude_docs/10_solver_checks_harness.md` | The **solver-checks harness** (working name, 2026-11-17, `AGENT=t2sc`): no compactor; the rule document goes into the solver's first message when it is small (reader only above the limit); the verifier is a list of check skills (section table, fact table, grounded reasoning; process optional) with one report format; the harness validates the shape, searches the rule document for every quote, merges reports, gates completion and handles rebuttals, and has no benchmark-specific code. Skills, kwargs, logs, how to run, `tools/sc_run_report.py`; smoke runs and what they changed (answer-format guard, check format v2 that reads the case text as complete); full runs under the cost protocol: SARA numeric 19/35 at 9.40 cents per task and SARA binary 23/30 at 5.59 with Qwen3.5-35B-A3B, SARA numeric with Qwen3.8-27B: 24/35 at 7.99 cents on the same price card, checks changed no outcome (§7.3); cost of prompt-based direct reasoning on the same price card (§7.4: 1.30 / 0.73 cents); rough error attribution of the numeric run (§7.5); open points | Running or changing `AGENT=t2sc`, editing `tools/skills/solver_v4/`, `check_*_v1/` or `check_report_v*/`, adding a check, taking the harness to another benchmark or model |
| `claude_docs/11_srvc_harness_design.md` | The complete solver-reader-verifier-compaction harness v0.1 in its two versions, named by the owner on 2026-11-20: the **solver-reader-verifier-compaction terminus-2-harness v0.1** (`AGENT=t2srvc`) and the **solver-reader-verifier-compaction terminus-kira-harness v0.1** (`AGENT=kirasrvc`). Design (§1-§8): the owner's frame (reader and compaction built on the solver's context as branches with one appended message so that the prefix is a cache read; verifier independent; the role is called compaction); what the earlier runs say about the checks; branch mechanism, reader with an outline, compaction with a harness window, the answer file written through the harness (`write_file`), the verifier of v0.1 (thinking kept, one round, three rubrics with rubric tables), cost with cache as the headline, harness vs skill vs adapters. Implementation and where it differs from the design (§9). Smoke runs and the first full runs with Qwen3.5-35B-A3B (§10): SARA numeric 17/35 at 6.01 cents per task without cache and 4.74 with, SARA binary 24/30 at 3.68 / 3.04, about a third cheaper than the solver-checks harness at the same accuracy range; what the one verifier round changed (numeric +4 net, binary -2 net); how reader, compaction, kept thinking and `write_file` were used; a harness bug in those runs (a `write_file` lost when the reply's object is not closed, fixed after the runs started, §10.5); no rerun on the fixed code yet. The KIRA adapter, its two smoke runs and its full SARA runs (§11, §11.1: numeric 18/35 at 5.78 / 4.40 cents, binary 26/30 at 3.37 / 2.77, the same range as on terminus-2; the verifier round nets +5 on numeric and +2 on binary; `write_file` as a native tool is used by almost every solver). **Airline and USCIS-AAO (§12, 2026-11-25)**: terminus-2 version with v0.1 frozen, no baseline of our own; Airline 9/80 at 9.03 / 7.38 cents (paper: direct 0.14, both agent harnesses 0.01; the verifier round takes 5 to 9 right and halves the median error; no complexity-2 task right), USCIS-AAO 17/28, macro-F1 0.607 at 3.86 / 3.44 cents (paper: 0.48, 0.61, 0.72; the verifier changed no answer); SARA not run again on the fixed code (owner). **Terminus-kira version on the two sets (§12.3-§12.5, 2026-11-30)**: Airline 11/80 at 8.90 / 7.01 cents (5 right before the report; two trials ended with a `BadRequestError` after a cut solver reply, counted as wrong, not fixed), USCIS-AAO 13/28, macro-F1 0.464 at 3.70 / 3.25 cents (17 right before the report, the verifier round turned 4 right answers wrong); §12.5 has both versions on all four subsets: the verifier round gains on the numeric sets and has no net gain on the two-valued ones | Running or changing `AGENT=t2srvc` or `AGENT=kirasrvc`, editing `tools/skills/solver_v5/`, `solver_v5_tools/`, `reader_v2/`, `compaction_v1/`, `rubric_*_v1/` or `rubric_report_v3/`; discussing verifier cost, the reader or compaction; taking the harness to another base agent or benchmark; before running `tools/sc_check_stats.py` **§13 (2026-11-30): v0.2** (`AGENT=t2srvc2`, `kirasrvc2`): why the verifier round of v0.1 loses on USCIS-AAO (findings that rest on the silence of a case summary), report format v4 (findings labelled `rests_on` and `affects_answer`), solver skill v6 (the answer value changes only on a finding that rests on stated text), the cut-tool-call fix of the terminus-kira adapter; results in §13.3 (USCIS-AAO macro-F1 0.464 terminus-2, 0.562 terminus-kira: the verifier round is at zero in both, the first answers decide, nine tasks are wrong in every run; DAR paper not beaten); §13.4 solver skill v7 (stated facts and reported claims kept apart): not adopted, USCIS-AAO 9/28 and SARA binary 23/30 on the terminus-kira version; §13.5 the USCIS-AAO cell of the terminus-kira version optimised on its own (owner, 2026-12-01; tuned on the test tasks, not held-out): four guidance texts leave the first answers at 0.55 to 0.64 per sample, the verifier round changes right answers to wrong 17 times against 4 in six runs, best run 17/28 macro-F1 0.603 with `solver_review_v2_tools`, target 0.72 not reached, table number open; §13.6 two cells of the terminus-2 version optimised on their own (owner, 2026-12-04; tuned on the test tasks, not held-out): SARA binary 26/30 macro-F1 0.866 with `solver_claim_v1` (five reading rules for claims; first answers 0.814 to 0.917 per sample in the proxy; paper 0.833), USCIS-AAO 17/28 macro-F1 0.607 with `solver_review_v2` (level with v0.1 and the paper; over eight USCIS-AAO runs the verifier round turns 21 right answers wrong and 6 wrong ones right) |
| `claude_docs/12_bcp_harness_design.md` | BrowseComp-Plus with Qwen3.5-9B zero-shot (2026-11-21: baseline built in `bcp/` and run on `dev50`, 28.0%, §11; v0.1 confirmed by the owner, §5, and built, §12; `bcpsrvc-dev50` 54.0% at 11.3 PFLOPs per question against the baseline's 28.0% at 3.2, §12.4; the baseline on all 830 questions is 24.0%, `13` §6; **v0.2** of 2026-11-23, §13, the **selective reader** (one-page overview with the flow and a schematic reading in §13.0): the reader sees the first 512 tokens of a document and opens more itself with `OPEN`/`FIND`, built in `bcp/roles_v02.py`, measured offline and run on `dev50`: 52.0% at 9.21 PFLOPs by v0.1's counting, 6.79 with a reader conversation's repeated prefix counted once, §13.4): the **baseline** (`clm-base`: the released CLM agent with its `bcp.yaml`, on a BCP task, search tools and judge that we rebuild, since the CLM repository does not ship them) and the **solver-reader-verifier-compaction BCP-harness v0.1** (`bcpsrvc`): the solver is the `ClmAgent` loop and compaction is CLM's file editing; the reader has its own context without a harness window and returns verbatim excerpts or a summary with quotes (two modes); one verifier round of harness checks plus three rubrics (clue coverage, quote support, grounded reasoning) on windows around the quotes; roles attached as sandbox commands served by a host tools server. Owner's decisions (§1), what CLM and BCP release and what is missing (§2), shared setup with retriever (Qwen3-Embedding-8B), judge (Qwen3.5-35B-A3B) and the `dev50` development set inside one committed order of ids (§3), metrics, run order, risks, and the points still to confirm (§10). Data rule: decrypted BCP questions and answers never go into git | Building or running anything on BrowseComp-Plus; changing the BCP reader, verifier or skills; comparing with CLM numbers |
| `claude_docs/13_bcp_results.md` | All BrowseComp-Plus results so far (2026-11-23): `dev50` baseline 28.0% against v0.1 54.0% at 3.5 times the compute, the paired table, where the gain comes from (the solver no longer dies at the context limit), cost at list prices with and without cache, trajectory sizes against SARA, the baseline on all 830 questions (24.0%, 199/830, at 3.23 PFLOPs; the paper reports 28.8% at 1.52), the memory shortage that stopped the run and the 4 GB sandbox limit, open points; **v0.2 on `dev50`** (§10, 2026-11-23): 52.0% against v0.1's 54.0%, compute under three counting rules (9.21 / 6.79 / 3.87 PFLOPs against v0.1's 11.32 / 11.32 / 9.56), the reader in the run, the failures by gold documents; **ablations of v0.2** (§11, 2026-12-04): without its reader 44.0% at 3.70 PFLOPs with 17 trials ending at the context limit, and the verifier round's before/after table (no net effect on accuracy) | Quoting a BCP number; deciding the next BCP run |
| `claude_docs/14_ablations_and_analysis.md` | What each harness part contributes, on both benchmarks, in one place (2026-12-04): current BrowseComp-Plus results on `dev50` (baseline 28.0%, v0.2 without reader 44.0%, v0.1 54.0%, v0.2 52.0%, compute under three counting rules); the reader ablation run (17 trials end at the context limit without it, none with it; +8 points, not significant); the verifier's before/after tables on BrowseComp-Plus (no net effect, 48 of 50 verified answers already right) and on the four DAR subsets (gain on numeric answers, none on two-valued ones), with the full matrix on SARA numeric (§3.2.1: a passed report is right 10 of 17 times, repairs follow failed reports); use counts of reader and compaction; what no run separates. Owner's frame: reader and verifier are ours, compaction on BCP is CLM's and gets no ablation | Writing the ablation or analysis part of the report or thesis; before claiming what the reader or the verifier contributes |
| `paper_review_gpt/11_selfcompact.md` | GPT-written Chinese review of SelfCompact: rubric-gated context compaction, execution flow, evaluation budgets, and limits | Reviewing context management; verify technical claims against the linked paper/code |

### Doc conventions

- Every new markdown doc goes in `claude_docs/`, named `NN_snake_case.md` with a two-digit prefix.
  Use the next free number; do not renumber existing files (links depend on them) unless the
  owner asks. Reorganised once on 2026-10-28 (one background review `03`, proposal `04`, repo map `05`,
  experiments `06`-`08`); the cross-references were rewritten in the same commit.
- When you add, rename or substantially change a doc, update the table above in the same change.
- **All docs are written in English**, with a `# NN · Title` heading. `README.md` and `CLAUDE.md`
  stay at the repo root and are the only markdown files there. (The owner's working language is
  Chinese — respond in Chinese in conversation, but write every file in English.)
- Mark claims as verified (✅) or hypothesis (🔶) when recording findings, and date them.
- Project-level decisions go in the decision log in `04`, not scattered across docs.

## Our code: `tools/`

Small project-owned scripts live in `tools/` at the repo root (e.g. `tools/deonticbench_stats.py`),
outside both subtrees. Larger thesis code gets its own top-level directory when it exists.

## Paper summaries: `paper_review_gpt/`

`paper_review_gpt/` holds summaries of related papers that the owner generates **with GPT**, one
file per paper, named `NN_snake_case.md` with a two-digit reading-order prefix (e.g. `03_trustworthy_tax_reasoning.md`,
`04_calibrating_llm_judges.md`). They are Chinese technical reports written by GPT, not Claude-authored docs.

- Read them for background on related work, but treat their claims as secondary — check the
  original paper before relying on a number or a detail.
- Do not edit, translate, rename or move them unless asked; they are an exception to the
  "English only" and "docs go in `claude_docs/`" rules above.
- Findings about a paper that matter to the thesis still go in `claude_docs/` (e.g. `04`), in English.

## Repo facts

- `DeonticBench/` (prompt-based eval) and `harbor-deonticbench/` (agentic eval) are both upstream
  repos vendored as squashed **git subtrees**. Plain files; editing them is fine. Never clone into
  them or convert them to submodules. Keep our own code **out** of both, or every `git subtree pull`
  will conflict.
- `harbor-deonticbench/datasets/` **is tracked here**, deliberately against upstream, which
  gitignores it. The `/datasets/` line in `harbor-deonticbench/.gitignore` is commented out with a
  note; expect a conflict there on `subtree pull` and keep our version. See `02`.
- `harbor-deonticbench/meta-harness/` is documented upstream as a submodule but is committed as
  plain files on `main`; there is no `.gitmodules`, so `--recurse-submodules` is a no-op here.
- Prolog eval needs `swipl` on PATH; the Harbor side needs Python ≥3.12, `uv` and a Docker daemon
  the user can reach. Check the per-machine tables in `02` first; the Sparks are ARM (aarch64).
- API keys come from environment variables. Never write keys into files.

## Easy to get wrong (evidence in `claude_docs/03`)

- **The two papers grade numeric answers differently.** DeonticBench allows ±$1; DAR's `test.sh`
  does exact integer match. SARA Numeric / Airline numbers are not comparable across them without
  re-scoring.
- `DeonticBench/scripts/bootstrap_outputs.py` reports **accuracy only**. The paper's SARA Binary /
  Housing / USCIS numbers are macro-F1 with abstentions mapped to the opposite class, so the released
  script cannot reproduce them. `harbor-deonticbench/evaluate_deonticbench.py` *does* implement
  macro-F1 — port from there.
- Airline few-shot takes its exemplar from the evaluated cases file itself (another test case's
  reference program, same cabin class) unless `--airline-exemplar-pool` is passed.
- Reference Prolog programs were kept only if their output matched the gold label; some hardcode or
  rationalize the answer. Do not treat them as ground-truth reasoning, or as clean SFT targets,
  without filtering.
- Housing `hard` is balanced yes/no, yet every model scores below chance. Suspected label-convention
  mismatch — a hypothesis, not yet verified. **DAR drops Housing entirely**: 4 subdomains, 173 tasks.
- `kira_deontic_grounded` and `kira_compute_then_answer` are referenced by DAR's README and run
  scripts but **are not in the released code**; neither are the `deonticbench-cc-*` adapters.
- Hard sets are small (28–80 cases); always report confidence intervals.

## Conventions

- The owner writes in Chinese: **respond in Chinese** unless asked otherwise. All files — docs, code,
  comments, commit messages — are in English.
- Small run summaries (`outputs/`, `DeonticBench/outputs/`) **are committed**. Full Harbor job
  dirs (`harbor-deonticbench/jobs/`, hundreds of MB) are **gitignored again since 2026-10-31**; they
  were tracked only for the 2026-10-27 machine switch and the old ones remain in git history. Do not
  commit `bootstrap_results/`, `wandb/`, model weights, or `whole` splits. `datasets/` is tracked (see above).
- The GitHub repo is **public** (owner's decision, 2026-10-14). Never commit API keys, run
  artifacts or anything the author of the vendored repos has not released.
