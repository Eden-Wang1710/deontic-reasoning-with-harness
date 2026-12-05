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

## Licensing

`harbor-deonticbench` is Apache-2.0. `DeonticBench` ships no LICENSE file (only the
HuggingFace dataset is CC-BY-4.0); it is vendored here as in-group code with the author's
knowledge, not as a redistribution.
