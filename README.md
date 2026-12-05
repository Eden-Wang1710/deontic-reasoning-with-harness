# SRCV: An Enhanced Harness for Evidence-Grounded Agentic Reasoning

Zixuan Wang, Department of Computer Science, Johns Hopkins University

## Abstract

As LLM agents tackle increasingly complex, long-horizon tasks, managing growing contexts while
preserving critical evidence becomes a fundamental challenge for reliable agentic reasoning. We
propose **SRCV (Solver–Reader–Compaction–Verifier)**, an agent harness that integrates proactive
context management through selective evidence acquisition, reactive context management through
trajectory compaction, and rubric-based self-verification. SRCV enhances existing agent harnesses
without modifying model parameters. We evaluate SRCV on two complementary benchmarks:
DeonticBench with Qwen3.5-35B-A3B using Terminus-2 and Terminus-KIRA Harness, and
BrowseComp-Plus with Qwen3.5-9B using Mini-SWE-Agent Harness. SRCV achieves accuracy gains of up
to 40.0 percentage points on DeonticBench and improves accuracy from 28.0% to 52.0% on
BrowseComp-Plus, while substantially reducing context accumulation.

## Overview

![Overview of the SRCV (Solver–Reader–Compaction–Verifier) harness](claude_docs/figures/srcv_overview.png)

*The SRCV harness. The solver keeps the main context; the reader and the compaction agent work on
branches of it, and the verifier checks the candidate answer against the evidence in an
independent context.*

![Overview of the selective reader](claude_docs/figures/selective_reader.png)

*The selective reader on BrowseComp-Plus. It looks at the first 512 tokens of each retrieved
document, opens more of a document only when needed (`OPEN` a line range, `FIND` a phrase, at most
three actions), and passes selected source lines to the solver.*

## Background

The work is a study of **deontic reasoning** with LLMs (answering questions by applying explicit
rules and policies such as statutes, contracts and regulations to case-specific facts) and of
long-horizon search. It builds on two papers by Guangyao Dou (JHU, Van Durme group), both vendored
here as git subtrees:

- **DeonticBench** ([paper](https://arxiv.org/abs/2604.04443) · [code](https://github.com/guangyaodou/DeonticBench) · [data](https://huggingface.co/datasets/gydou/DeonticBench)) — the benchmark: statute in the prompt, one-shot answer or Prolog program.
- **DAR: Deontic Reasoning with Agentic Harnesses** ([paper](https://arxiv.org/abs/2606.05009) · [code](https://github.com/guangyaodou/harbor-deonticbench)) — the agentic follow-up: the statute is a file in a container and the agent reads it on demand.

The BrowseComp-Plus experiments ([paper](https://arxiv.org/abs/2508.06600)) run on the released
CLM agent ([paper](https://arxiv.org/abs/2609.37725)); the benchmark's questions and answers are
distributed encrypted and are not in this repository.

## Where things are

| Path | What it is |
|---|---|
| [`claude_docs/`](claude_docs/) | All project documentation, numbered |
| ├ [`01_project_overview.md`](claude_docs/01_project_overview.md) | What the thesis is, repo layout, references, visibility |
| ├ [`02_setup_and_sync.md`](claude_docs/02_setup_and_sync.md) | Per-machine setup, multi-machine sync, regenerating datasets, pulling upstream |
| ├ [`03_background_review.md`](claude_docs/03_background_review.md) | Background review: close readings of DeonticBench (Part I) and DAR / Harbor (Part II), measured data statistics (Part III) |
| ├ [`04_initial_proposal.md`](claude_docs/04_initial_proposal.md) | Initial thesis proposal (self-verification and confidence calibration in the DAR harness) and the decision log |
| ├ [`05_repo_additions.md`](claude_docs/05_repo_additions.md) | Map of every file we added outside the vendored subtrees |
| ├ [`06_native_trajectories.md`](claude_docs/06_native_trajectories.md) | Pass-1 DAR trajectories per model: serving, harness config, runs, scores, failure modes |
| ├ [`07_verbalized_confidence.md`](claude_docs/07_verbalized_confidence.md) | Self-verbalised confidence baseline and calibration metrics on those trajectories |
| ├ [`08_solver_verifier_harness.md`](claude_docs/08_solver_verifier_harness.md) | The solver-verifier harness: rubric verifier sub-agent on terminus-2, protocol, runs 1-3 and results |
| ├ [`09_reader_verifier_harness.md`](claude_docs/09_reader_verifier_harness.md) | The reader-verifier harness and its version with a compactor; the cost protocol |
| ├ [`10_solver_checks_harness.md`](claude_docs/10_solver_checks_harness.md) | The solver-checks harness: the verifier as a list of check skills |
| ├ [`11_srvc_harness_design.md`](claude_docs/11_srvc_harness_design.md) | SRCV on DeonticBench: design, implementation on terminus-2 and terminus-kira, runs on the four DAR subsets |
| ├ [`12_bcp_harness_design.md`](claude_docs/12_bcp_harness_design.md) | SRCV on BrowseComp-Plus: baseline, v0.1, and v0.2 with the selective reader |
| ├ [`13_bcp_results.md`](claude_docs/13_bcp_results.md) | All BrowseComp-Plus results, compute accounting, failure analysis |
| └ [`14_ablations_and_analysis.md`](claude_docs/14_ablations_and_analysis.md) | Ablations and analysis of the harness parts on both benchmarks |
| [`tools/`](tools/) | Project-owned scripts and skills for DeonticBench (outside the subtrees) |
| [`bcp/`](bcp/) | BrowseComp-Plus code: tools server, reader and verifier roles, skills, analysis scripts |
| [`outputs/`](outputs/) | Small run summaries (ids and numbers only) |
| [`CLAUDE.md`](CLAUDE.md) | Context auto-loaded by Claude Code; indexes `claude_docs/` |
| [`DeonticBench/`](DeonticBench/) | Upstream benchmark (prompt-based eval), git subtree |
| [`harbor-deonticbench/`](harbor-deonticbench/) | Upstream agentic harness (Harbor + meta-harness), git subtree |

Licensing: `harbor-deonticbench` is Apache-2.0. `DeonticBench` ships no LICENSE file (only the
HuggingFace dataset is CC-BY-4.0); it is vendored here as in-group code with the author's
knowledge, not as a redistribution.
