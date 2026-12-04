# 11 · Solver-reader-verifier-compaction harness: design of v0.1

**Status (2026-11-20): implemented as `AGENT=t2srvc`** (`tools/dar_terminus2_srvc.py`; §9
describes the implementation and where it differs from this design), **run in full on SARA
numeric and binary (§10) and put on KIRA's loop as `AGENT=kirasrvc` (§11; full SARA runs in §11.1)**. §1 records what the owner
has decided (2026-11-19 the frame, 2026-11-20 the verifier, the window, the cost column). The
owner confirmed all six points of §8 on 2026-11-20 and asked for SARA numeric and binary in
full, then the KIRA adapter. The numbers in §2 are measured on finished runs with
`tools/sc_check_stats.py`.

**Names of the two versions (owner, 2026-11-20).** The harness on the terminus-2 loop is the
**solver-reader-verifier-compaction terminus-2-harness v0.1** (`AGENT=t2srvc`); the harness on
KIRA's loop is the **solver-reader-verifier-compaction terminus-kira-harness v0.1**
(`AGENT=kirasrvc`). Where this document says "the harness" or "v0.1" without a base agent it
means the architecture common to both. The identifiers in code and logs are unchanged
(`t2srvc`, `kirasrvc`, and `"harness": "srvc-v0.1"` in a trial's summary, which
`tools/sc_run_report.py` reads).

**Naming.** From v0.1 on a check of the verifier is called a **rubric**, and the table it fills
is its **rubric table** (owner, 2026-11-20). §2 keeps the word *check* because it describes the
runs of the solver-checks harness.

The harness that exists today is the solver-checks harness (`10`, `AGENT=t2sc`): a solver with the
rule document in its first message and a verifier made of three independent checks. v0.1 is the
complete harness: solver, reader, verifier and compaction.

## 1. Decisions that fix the frame (owner, 2026-11-19)

- The complete harness has four roles: **solver, reader, verifier, compaction**. The role that
  manages the context is called *compaction*, not *compactor*.
- **Reader and compaction are built on the solver's context**: the request is the solver's
  messages so far plus one appended user message, the way Claude Code and Codex compact. The
  prefix is then read from the prompt cache. A new context with its own system prompt cannot do that.
- **The verifier stays independent** of the solver's context.
- The reader stays in the harness although no DAR rule document needs one for its size (`03`: SARA
  6,097 tokens, Airline 3,597, USCIS under 1,000). Its job is to keep the solver's context clean.
  The benchmark where this matters is BrowseComp-Plus, which is planned next.
- Compaction is worth studying at our context sizes. The CLM work on BrowseComp-Plus forces a
  32K harness window on a model with a 256K native window, against an average task context of
  about 97K, to study compaction. Tens of thousands of tokens with much repetition is a fair
  setting for it.
- The harness is to be carried over to KIRA after terminus-2.
- The cost of the verifier is to come down (§4).

Added on 2026-11-20:

- **Thinking of a rubric is never thrown away** (§4.1).
- **The verifier runs one round per task** (§4.2).
- **All three rubrics stay**: section table, fact table, grounded reasoning (§4.3).
- **Compaction: a 32K window, and the solver may call it itself** (§3.3).
- **The price with cache is the headline cost** (§5).

## 2. What the finished runs say (2026-11-19) ✅

`tools/sc_check_stats.py <job dir>`, on `sc-run1-numeric` with Qwen3.5-35B-A3B unless a column
says otherwise. "Right" compares the answer line of the checked file with the expected value
(offline analysis only).

**Where the money goes** (cents per task, `10` §7.1): no cache 9.40 = solver 3.89 + checks 5.51;
with cache 7.20 = solver 2.54 + checks 4.66. Output tokens are 5.43 of the 7.20. The checks
produce 73% of all output tokens.

| Measure | Qwen3.5 numeric | Qwen3.8-27B numeric | Qwen3.5 binary |
|---|---|---|---|
| Check runs: finished with thinking / cut at 8,000 and sent again without thinking | 145 / 90 | 36 / 89 | 108 / 33 |
| Output tokens thrown away at the cap | 720,000 (2.06 cents per task) | 712,000 | 264,000 |
| Check output tokens in round 1 / 2 / 3 | 622k / 518k / 247k | 864k / 142k / 15k | 432k / 189k / 75k |
| Thinking replies that finished: p50 / p75 / p90 tokens | 2,304 / 3,497 / 6,760 | 5,405 / 6,546 / 7,214 | 2,715 / 5,643 / 6,739 |
| Share of those within 4,000 tokens | 79% | 38% | 59% |
| Round 1, answer file right: report not passed | 7 of 12 | 6 of 24 | 10 of 25 |
| Round 1, answer file wrong: report not passed | 21 of 23 | 4 of 11 | 2 of 5 |
| Solver context, largest prompt: mean / p90 / max tokens | 22,980 / 30,219 / 31,879 | 16,675 / 19,297 / 25,323 | not computed |

**Round 1 does the work; rounds 2 and 3 mostly cost.** In the Qwen3.5 numeric run, 8 answers went
from wrong to right and 1 from right to wrong (12/35 before the checks, 19/35 at the end). All 8
corrections were made after the round-1 report. None of the 13 answers that were still wrong in
round 2 ended right. Rounds 2 and 3 hold 55% of the check output (2.19 cents per task), and on
answer files that were already right their report did not pass in 15 of 21 cases (8 of 13 in
round 2, 7 of 8 in round 3).

**The three checks do not separate right from wrong equally.** FAIL in round 1, over the three runs:

| Check | Right answer files (61) | Wrong answer files (39) |
|---|---|---|
| Section table | 19 (31%) | 15 (38%) |
| Fact table | 4 (7%) | 14 (36%) |
| Grounded reasoning | 6 (10%) | 15 (38%) |

The section table fails a right file about as often as a wrong one. It is also the check that
makes a right file fail most often (7 of the 7 not-passed right files in Qwen3.5 numeric round 1
carry a section-table FAIL, 9 of 10 in binary). 🔶 A FAIL on a wrong file is not proof that the
finding concerns the actual error, and a FAIL on a right file can be a true defect of the
`## Sections` list that does not change the answer. The counts say what a FAIL is worth as a
signal, not whether each finding is true.

**Reports written without thinking carry less signal.** Qwen3.5 numeric, all rounds: a report
made with thinking fails 28% of right files (16 of 57) and 42% of wrong ones (37 of 88). A report
made after the cap, without thinking, fails 48% of right files (19 of 40) and 42% of wrong ones
(21 of 50). 🔶 The runs that hit the cap may be the harder cases, so this is not a clean comparison.

**The solver's context is repetitive.** Last solver prompt of a trial, Qwen3.5 numeric: first
message (task, rule document, skill) 47% of the characters, terminal output 27%, the solver's own
replies 19%, verifier reports 7%. The answer file is written 2.6 times per trial and shown again
in terminal output 4.6 times, so about 7 copies of it are in the context. No trial reaches 32,000
tokens; 30 of 35 pass 16,000 and 24 pass 20,000.

## 3. Architecture

    main line (solver):   [first message] [turn 1] [turn 2] ... [turn n]
                                                                   |
    branch (reader or compaction):   same messages, byte for byte  + [role message] + branch turns
                                                                   |
    back on the main line:                                         + [result message built by the harness]

    verifier:   [task + source + report format] [check skill] [packet]      one context per check

### 3.1 Branches

A branch is a request whose messages are the main line as it stands plus one appended user
message. That message suspends the solver's reply format, states the role and its own reply
format, and carries the role's skill. Replies and tool output of the branch stay in the branch.
When it ends, the harness builds one result message and appends it to the main line as the
solver's next observation. The main line never contains the branch's work, only its result.

- **Cache.** The branch prefix is the main line, so it is billed as a cache read. The main line
  keeps its own cache, because nothing in it was rewritten.
- **Knowledge.** The branch knows the case and everything the solver has done. A query can be one
  line.
- **Ledger.** Branch calls are logged under their role (`reader`, `compaction`), as today.
- **Risk.** The branch inherits the solver's system prompt and may go on solving. The harness
  validates the shape of the branch reply and asks once for a repair, as it does for the checks.

### 3.2 Reader

- **Calls.** The harness makes one *survey* call before the solver's first step when the source
  is not printed in the first message. Later calls come from the solver with a query
  (`"subagent": {"name": "reader", "query": "..."}`).
- **Access to the source.** A source up to `reader_inline_max_chars` is printed with line numbers
  in the branch message. A larger one is read with tools inside the branch (grep and sed on a
  file; a search tool on BrowseComp-Plus), up to `reader_max_steps`.
- **Reply.** Pointers, never text: an outline (survey call only: one line per top-level unit with
  its line range and whether the case engages it) and line ranges with a label and a note. The
  harness copies the lines verbatim, drops ranges it has already delivered and applies the
  character limit.
- **Result on the main line.** The outline and the verbatim excerpts. The solver can read any
  range of the outline directly with a shell command, without a model call.
- **Known risk.** In `rvc-run1-numeric` about 9 wrong answers came from provisions the reader
  never delivered (`09` §10.11). Two things answer it in v0.1: the outline lists every unit, so
  an omission is visible and can be fetched; and the verifier works from the full source in its
  own context (§3.5), so a missing provision can be found by an agent that did not depend on the
  reader.
- **SARA.** The rule document is 6,097 tokens, so the reader adds calls without relieving the
  context much. Its case on DAR has to be measured (`rule_inline_max_chars=0` forces it).

### 3.3 Compaction

- **Trigger.** The harness, when the next solver prompt would pass `context_window` tokens
  (32,000 in v0.1). The solver may also call it (`"subagent": {"name": "compaction"}`); the
  solver skill says when that is worth it (the context holds work that is finished and no longer
  needed word for word). No call is made otherwise, so an unused compaction costs nothing.
- **Step 1, branch call.** The compaction skill asks for a state page: what is established, what
  is open, which decisions were taken and why. Sources are named by line range and earlier work
  by step number; rule text and the answer file are not restated. Output limit
  `compaction_max_output_tokens` (1,500).
- **Step 2, harness, no model.** The main line is rebuilt as: the first message unchanged (still
  a cache read), then one message with the state page and the pinned items read from where they
  live (source lines for the ranges the state page names, the answer file from disk, the latest
  verifier report, rounds and budget left), then the last `keep_last_turns` turns verbatim.
- **Guards.** A state page that does not parse or passes its limit is rejected. A rebuild that is
  not clearly smaller than what it replaces is dropped and the old context kept.
- **Cost of one compaction** at a 16K window: 16,000 tokens read from cache (0.08 cents) plus
  1,500 output tokens (0.15 cents), plus one prompt after it whose new part is not cached (about
  0.05 cents). About 0.3 cents.
- **What it buys.** Under cache prices a shorter prompt saves little (10,000 tokens less is 0.05
  cents per later call), so compaction about pays for itself and no more. Its case is the window
  and, possibly, accuracy from a cleaner context. 🔶 The second is unproven: compactor v1 gave no
  gain (`09` §10.10).
- **SARA.** The 32K window does not fire there (largest prompt 31,879 tokens with the rule
  document inline, and one verifier round makes the context shorter). On SARA compaction
  therefore happens only when the solver calls it, which is what v0.1 tries out. A 16K window
  would fire in most trials and remains the setting for a forced study.

### 3.4 The answer file in the context

In the Qwen3.5 numeric run the solver's last prompt holds about 7 copies of the answer file per
trial: 2.7 in the solver's own replies (the heredoc that writes it), 2.5 as the terminal's echo
of that heredoc, 2.5 as later displays (a `cat`, or the screen still showing it). Together that
is roughly 19,000 of 80,000 characters. v0.1 removes the copies it can:

- **Writes go through the harness, not the terminal.** The solver's reply gets a field
  `"write_file": {"path": "...", "content": "..."}` (a tool in the KIRA adapter). The harness
  writes the file and answers with one line (path, number of lines, the last line). The terminal
  never echoes the content, and there is nothing to check with `cat`.
- **One verifier round** leaves at most two writes: the first file and one correction.
- **The verifier's result message** does not print the file back (as today).
- **Compaction** keeps one copy, read from disk.

What stays is one copy per write in the solver's own reply. 🔶 A new reply field is one more
thing the model can misplace (the `subagent` field needed a guard for that, `09` §5).

### 3.5 Verifier

Independent contexts, as today: each rubric sees the task, the source, the report format, its
own skill and the packet (the answer file). It never sees the solver's reasoning. The prefix
(task, source, format) is the same for every rubric, so it is a cache read after the first call.

The verifier keeps the full source even when the solver works from reader excerpts. Where the
source is too large for that (BrowseComp-Plus), a rubric reads it through its own tool steps.

## 4. The verifier in v0.1 (owner, 2026-11-20)

### 4.1 Thinking is kept

A rubric call runs with thinking and an output limit (`rubric_max_output_tokens`, 8,000 as
today). When the reply ends inside its thinking, the second call gets that thinking as "your
notes so far" in an appended message and writes the report without thinking again. Nothing that
was paid for is discarded, and no report is written from nothing. The second call reads the
notes as input (8,000 tokens, about 0.11 cents at the uncached price).

The limit is a separate setting. 4,000 would cover 79% of Qwen3.5's finished thinking replies
and 38% of Qwen3.8's (§2); v0.1 keeps 8,000 so that the only change is that thinking is kept.

### 4.2 One round

- The solver calls the verifier once, on an answer file with the required sections. Every rubric
  runs once.
- The report goes to the solver. For each finding it reads the quoted text and either corrects
  the file or leaves it. Then it finishes. The corrected file is not checked again.
- `task_complete` is accepted once the verifier has run. A second call is answered with the
  report that exists, as today for an unchanged file.
- The rebuttal exchange and the round budget are gone, with their text in the solver skill and
  the "later rounds" part of the report format.

✅ Looking back at the Qwen3.5 numeric run: taking each trial's answer file after its first
correction gives 18/35, against 19/35 with three rounds (paths over the rounds, right R and wrong
W: R 5, RR 3, RRR 2, RWR 1, RWW 1, W 2, WR 2, WRR 5, WRW 1, WW 5, WWW 8). Round 1 holds 622k of
the 1,387k check output tokens, so the rubric output per task falls from 3.96 to about 1.78
cents. 🔶 This assumes the solver corrects as it did when a second round was coming.

### 4.3 Three rubrics

Section table, fact table and grounded reasoning stay, each with its rubric table. The section
table fails right and wrong files at a similar rate (§2), and with one round a FAIL no longer
costs another round; what it costs is a correction the solver may make to a right answer (1 of
the 7 right files that did not pass round 1 ended wrong). The solver skill keeps the rule that a
finding is a claim to be read against the quoted text, not an order.

Skill directories are renamed from `check_*` to `rubric_*` in the v0.1 skills
(`rubric_section_table_v1`, `rubric_fact_table_v1`, `rubric_grounded_reasoning_v1`,
`rubric_report_v3`); the `check_*` directories stay for `AGENT=t2sc`.

### 4.4 Rough cost 🔶

Estimate from the Qwen3.5 numeric run, not a result: rubric cost with cache falls from 4.66 to
about 2.2 cents per task, so about 4.7 cents per task with cache before the reader and
compaction are added. The old separate reader cost 1.43 cents per task with cache at 12.6 calls
per task; one compaction costs about 0.3 cents.

## 5. Cost columns

Branches resend the solver's context on every call. With cache that is cheap by design; without
cache it is the most expensive way to call a sub-agent. **The price with cache is the headline
cost from v0.1 on (owner, 2026-11-20); the no-cache price stays in the table.** 🔶 To confirm:
the budget per task (0.15 USD, `09` §10.12) is computed at the price with cache as well.

## 6. What is harness and what is skill

- **Harness (no benchmark-specific code):** main line and branches, the verifier's contexts,
  shape validation, the quote search, the completion gate, the file-write channel, the rebuild
  after compaction, the ledger and the budget.
- **Skills (per benchmark):** solver, reader, compaction, each rubric, the report format.
- **Source adapter (per benchmark):** how a piece of the source is addressed and copied. File and
  line range for DAR; document and passage for BrowseComp-Plus.
- **Agent adapter:** terminus-2 calls sub-agents through the `subagent` field of its JSON reply.
  KIRA uses native tool calling, so `reader`, `verifier`, `compaction` and the file write become
  tools. The core is written once and the two adapters stay thin.

## 7. Order of work

1. Core and terminus-2 adapter (`AGENT=t2srvc`), skills `solver_v5`, `reader_v2`,
   `compaction_v1`, the three `rubric_*_v1` and `rubric_report_v3`.
2. Smoke runs, then SARA numeric and binary with Qwen3.5-35B-A3B. This gives the row
   "solver-reader-verifier-compaction" of the paper table; the 19/35 at 9.40 cents printed there
   now comes from a run in which the reader was never called.
3. KIRA adapter. Then BrowseComp-Plus.

## 8. Confirmed before the implementation (owner, 2026-11-20) ✅

The owner confirmed every point below on 2026-11-20 ("可以，先把 SARA numeric 和 binary 全量，
再接 KIRA").

- **The rule document leaves the solver's first message on SARA** and comes through the reader
  (outline plus excerpts). This is what "with a reader" means on a 6,097-token document, and it
  is the main accuracy risk of v0.1 (§3.2). The verifier keeps the complete text.
- **Naming**: check becomes rubric, its table a rubric table; the skill directories are
  `rubric_*`.
- **The file-write channel** of §3.4 (`"write_file"`) as the answer to the repeated answer file.
- **Rubric output limit** stays 8,000 (§4.1).
- **Budget** of 0.15 USD per task at the price with cache (§5).
- **Thinking in the branches**: the reader thinks, with the same keep-the-thinking rule as the
  rubrics; compaction writes the state page without thinking.

Still open from `10` §8 🔶: report format v2 (the case text read as complete), which the binary
run of the solver-checks harness used and the owner has not confirmed. `rubric_report_v3` carries
the same wording for both subsets; if the owner judges it beyond a harness-level hint, the bullet
is removed and both subsets are rerun.

## 9. Implementation and where it differs from this design (2026-11-20) ✅

`tools/dar_terminus2_srvc.py`, class `Terminus2SRVC`, on top of the solver-checks class
(`10`). Run with `AGENT=t2srvc` (`tools/run_dar_qwen35_35b.sh`); every number below is an
`--ak` argument. Skills: `tools/skills/solver_v5`, `reader_v2`, `compaction_v1`,
`rubric_section_table_v1`, `rubric_fact_table_v1`, `rubric_grounded_reasoning_v1`,
`rubric_report_v3`; solver template `tools/templates/terminus-json-multiagent-v5.txt`.

| Part | What the code does | Tunables (default) |
| --- | --- | --- |
| First message | Task and the solver skill. The rule document is replaced by a note that it comes through the reader, unless it is at most `solver_rule_inline_max_chars`. | `solver_rule_inline_max_chars` (0) |
| Survey | One reader call before the solver's first step, as a branch of the first message. Its outline and excerpts are appended to the first message. If it returns nothing, the first message says so and tells the solver to call the reader. | `reader_survey` (true), `reader_survey_max_chars` (20,000) |
| Reader call by the solver | A branch of the solver's messages. The source is printed with line numbers in the branch message up to `reader_inline_max_chars`; a larger one is read with commands. Ranges already in the solver's context are dropped. | `reader_inline_max_chars` (60,000), `reader_max_steps` |
| Direct range | A query that is only line ranges ("lines 40-80") is answered by the harness from the file, without a model call. | `reader_direct_ranges` (true) |
| File write | `"write_file": {"path", "content"}` in the solver's reply (a list for several files). The harness uploads the file and answers with one line: path, lines, characters, last line. | none |
| Verifier | One round, three rubrics in independent contexts, thinking kept on a cut reply. A second call returns the stored report and uses no model call. | `max_verify_rounds` (1), `rubric_max_output_tokens` (8,000) |
| Completion | After the round: accepted (`verified`, `revised_after_report` or `unrevised_not_passed`). Before a round: bounced up to `max_unverified_claims` times, then accepted as `unverified_accepted`. | `max_unverified_claims` |
| Compaction | Called by the solver, or by the harness when the next solver prompt is estimated above the window. A branch writes the state page without thinking; the harness rebuilds the context as first message, state page with pinned items, last turns. | `context_window` (32,000), `compaction_keep_turns` (2), `compaction_min_tokens` (window / 2), `compaction_max_output_tokens` (2,000), `compaction_min_saving` (0.2) |
| Kept thinking | A reply cut at its output limit is resent without thinking, with the cut reply's reasoning and partial content as "your notes so far". | `keep_thinking` (true), `keep_thinking_max_chars` (40,000) |
| Cost | Ledger per call and role; the budget counts the with-cache price. | `cost_budget_usd` (0.15), `cost_budget_basis` (`cache`) |

Logs per trial under `agent/`: `llm_calls.jsonl`, `reader/call-N.json`,
`compaction/call-N.json` (with the context before and after and the state page),
`write_file/NNN.txt`, `rubric_verifier/round-1.json`, `rubric_verifier/summary.json`
(`"harness": "srvc-v0.1"`). `tools/sc_run_report.py` prints the SRVC lines when it sees that
field; `tools/inference_cost.py` reports cost per role.

Differences from §3 and §4:

- **Compaction output limit** is 2,000 tokens, not 1,500, as a margin for the JSON wrapping of
  the state page. 🔶 Not tuned.
- **Direct line ranges** are new. The outline gives the solver line ranges; fetching one is a
  lookup, so it does not need a model.
- **Outline coverage** is checked by the harness: the outline rows must cover the document's
  non-blank lines (up to 2% or 5 lines), else the reader is asked once to repair it.
- **Every message of a branch ends with the role and its reply format.** In the first smoke
  (`srvc-smoke1`, 2 tasks) one survey reply was cut at the output limit inside its thinking;
  the resend without thinking then answered in the solver's format three times and the survey
  returned nothing. The branch message ended with "as described in the skill", and the solver's
  own instructions are also a skill. The reader and compaction closing lines now name the role
  and the fields that do not belong in the reply, and the notes block is followed by the same
  line.
- **Reader skill, two additions after the first smoke** (generic, no task content): the reader
  does not work the case out in its reasoning; and when a unit sets out parallel alternatives
  and the choice depends on a determination about the case, it returns all of them. In the
  smoke the reader had returned one rate table of four and the solver used it without question;
  the rubrics caught it.
- **JSON decoder hint.** When a solver reply is not valid JSON, the stock message says only "No
  valid JSON found". The harness adds the decoder's position and the text around it. Three of
  the 11 solver replies of one smoke trial had a mismatched bracket in a long command.
- **Later reader calls are not cheap.** A reader branch after the survey carries the numbered
  source again (about 8,000 tokens not in the cache, about 0.11 cents), because the solver's
  context holds excerpts and not the document. 🔶 Putting the numbered source at a fixed place
  of the branch prefix would not help either: the prefix is the solver's context, which grows.
- The parent's messages for calls that use no round still say "check" in two places.

## 10. Smoke runs and the first full runs (2026-11-20)

All runs: Qwen3.5-35B-A3B on the local vLLM server, T 0.7, thinking on, no time-outs, cost
budget 0.15 USD per task at the with-cache price. Cost is in US cents per task on the price
card of `09` §10.12, written *no cache / with cache*; the with-cache number is the headline
(§5). Reports: `tools/sc_run_report.py` and `tools/inference_cost.py`.

### 10.1 Smoke runs

| Job | Tasks | Settings | Correct | Cost | What it showed |
| --- | --- | --- | --- | --- | --- |
| `srvc-smoke1` | 2 | defaults | 2/2 | 7.19 / 5.84 | ✅ Survey, `write_file`, one verifier round with three rubrics, completion gate. |
| `srvc-smoke2` | 4 | `context_window=12000` | 2/4 | 5.51 / 4.51 | ✅ 13.2 model calls per task. Five compaction calls, all declined (2 `nothing_to_remove`, 3 `not_smaller`): the decline paths work, the applied path was not reached. |
| `srvc-smoke3` | 2 | `context_window=12000 compaction_min_saving=0.03`, turn-based compaction | 1/2 | 4.79 / 4.15 | Two compaction calls, both `nothing_to_remove` (three turns). The applied path was first reached in `kirasrvc-smoke2` (§11) and once in the full numeric run (§10.4). |

### 10.2 Full runs: accuracy and cost ✅

`srvc-run1-numeric` (35 tasks) and `srvc-run1-binary` (30 tasks), started 05:09 UTC from commit
`b158eddd`, 8 trials at a time each on one server, default 32K window. No trial ended with an
exception, none was stopped by the cost budget. Binary ended 10:12 UTC, numeric 11:22 UTC.
Cost detail per trial and role: `outputs/srvc_run1_{numeric,binary}_inference_cost.json`.

| Run | Correct | Wilson 95% | Calls per task | Cost no cache | Cost with cache |
| --- | --- | --- | --- | --- | --- |
| `srvc-run1-numeric` | 17/35 (48.6%) | 33.0-64.4% | 14.7 | 6.01 | **4.74** |
| `sc-run1-numeric` (solver-checks, `10` §7) | 19/35 (54.3%) | | | 9.40 | 7.20 |
| reader-verifier-compactor (`09` §10.12) | 17/35 | | | 6.51 | |
| solver-verifier (`08` §10) | 15/35 | | | 7.07 | |
| terminus-2, our rerun under the cost protocol | 2/35 | | | 1.75 | |
| `srvc-run1-binary` | 24/30 (80.0%) | 62.7-90.5% | 11.9 | 3.68 | **3.04** |
| `sc-run1-binary` | 23/30 (76.7%) | | | 5.59 | 4.17 |

- ✅ **Cost fell by about a third against the solver-checks harness**: numeric 7.20 to 4.74
  cents with cache (-34%; -36% without), binary 4.17 to 3.04 (-27%; -34% without).
- **Accuracy is not distinguishable from the solver-checks harness.** Task by task on numeric:
  15 correct in both runs, 4 only in `sc-run1`, 2 only in `srvc-run1`; on binary 21 / 2 / 3.
  With 35 and 30 tasks, one run each at T 0.7, a difference of two tasks is noise. 🔶 The claim
  the runs support is "same accuracy range at two thirds of the cost", not an accuracy gain or
  loss.

- ✅ **SARA binary macro-F1** (the DAR paper's metric for this subset; rule of
  `harbor-deonticbench/evaluate_deonticbench.py`): `srvc-run1-binary` **0.799** (contradiction
  P 0.812 / R 0.812, entailment P 0.786 / R 0.786; gold 16 contradiction, 14 entailment; every
  trial gave one of the two labels, so there is no abstention to map). `sc-run1-binary` by the
  same rule: 0.777.

Per role, mean per task (share of the no-cache cost):

| Role | Numeric: calls | no cache | with cache | Binary: calls | no cache | with cache |
| --- | --- | --- | --- | --- | --- | --- |
| solver | 7.7 | 2.65 (44%) | 1.87 | 6.0 | 1.11 (30%) | 0.79 |
| reader | 2.1 | 1.02 (17%) | 0.85 | 1.9 | 0.73 (20%) | 0.64 |
| rubric: section table | 1.7 | 0.86 (14%) | 0.80 | 1.3 | 0.66 (18%) | 0.64 |
| rubric: grounded reasoning | 1.8 | 0.78 (13%) | 0.65 | 1.5 | 0.57 (15%) | 0.46 |
| rubric: fact table | 1.4 | 0.67 (11%) | 0.56 | 1.3 | 0.61 (17%) | 0.51 |
| compaction | 0.03 | 0.02 (0%) | 0.01 | 0 | 0 | 0 |

### 10.3 What the verifier round did ✅

The answer in the file when the verifier was called, against the final answer:

| | Numeric | Binary |
| --- | --- | --- |
| Correct before the verifier | 13/35 | 26/30 |
| Correct at the end | 17/35 | 24/30 |
| Wrong before, right after | 7 | 1 |
| Right before, wrong after | 3 | 3 |
| First report passed: trials (correct before) | 9 (6) | 17 (15) |
| First report did not pass: trials (correct before) | 26 (7) | 13 (11) |

- ✅ **Same pattern as the solver-checks harness, smaller on numeric.** On numeric the one
  round is worth four tasks net (7 gained, 3 lost; 13 to 17). `sc-run1-numeric`, with up to
  three rounds and rebuttals, gained 8 and lost 1 (12 to 19, `10` §7.1). The solver before the
  verifier is at the same level in both (13 and 12 of 35): what differs is the round, at a
  third less cost.
- ✅ On binary the round costs two tasks net (1 gained, 3 lost; 26 to 24), as it did in
  `sc-run1-binary` (0 gained, 2 lost; 25 to 23, `10` §7.2). The solver is right before the verifier in
  26 of 30 cases, and the rubrics still report findings in 11 of those 26. A report that does
  not pass says little there: 11 of the 13 answers it was raised against were correct.
- 🔶 One round with no second look means a wrong revision is final. Whether the solver should
  be told how often findings are wrong, or the report should carry a severity, is a skill
  question and is open.

Finish reasons (trials, correct): numeric `revised_after_report` 25 (11), `verified` 9 (6),
`unrevised_not_passed` 1 (0); binary `verified` 17 (15), `revised_after_report` 10 (6),
`unrevised_not_passed` 3 (3).

### 10.4 How the parts were used ✅

- **Reader.** One survey per trial. The solver asked for more text in 11 of 35 numeric trials
  (18 calls, 2 served as direct ranges) and 9 of 30 binary trials (12 calls).
- **Compaction.** One call in 65 trials, applied (numeric): 7 steps removed, 102,596 to 55,730
  characters, solver prompt 31,541 to 19,200 tokens. The solver's prompt at the last step has
  a median of 15,925 tokens on numeric (max 27,980) and 8,534 on binary (max 14,207): with a
  32K window SARA does not need compaction. No solver called it by itself.
- **Kept thinking.** 40 cut replies on numeric and 11 on binary had their thinking handed to
  the next call (numeric: section table 16, grounded reasoning 10, fact table 8, reader 6).
  Under the solver-checks harness that output was paid for and thrown away (§2).
- **`write_file` is used by fewer than half of the solvers.** Numeric: 10 trials wrote the
  answer file only through the field, 21 only from the terminal (heredoc, then `cat`), 4 both
  ways; binary 11 / 16 / 3. Template and skill ask for the field in both runs, and all six
  smoke trials used it. 🔶 On numeric the terminal-only trials cost more (6.49 / 5.02 cents
  and 8.6 solver calls against 4.77 / 3.91 and 5.9) and were right as often or more (12 of 21
  against 4 of 10); on binary there is no cost difference (3.47 / 2.89 against 3.52 / 2.93).
  This is a comparison of self-selected groups, not an effect of the field. A generic note
  ("the answer file changed without `write_file`") was considered and not added.

### 10.5 A harness bug in these runs: a `write_file` lost without a note ✅

Found while the runs were going, fixed in commit `1eafe0a0`; **the runs above are on the code
before the fix.**

- **What happened.** A solver reply that never closes its `"write_file"` object
  (`"write_file": {"path": ..., "content": "...", "task_complete": false }`) is repaired by
  the stock terminus-2 parser, which appends the missing brace and runs the commands. Our
  reading of the same reply (`_extract_json_object`) returned the first balanced object, which
  is the inner one, so the harness saw no `write_file` field: the file was not written and the
  solver was not told. In one trial the inner object also held the `subagent` field, so the
  verifier was called while the write was dropped.
- **Fix.** `reply_object()` in `dar_terminus2_multiagent.py`: when objects are left open at
  the end of the reply, close them the way the stock parser does and read the top-level
  object. Checked against all 841 solver replies of the earlier jobs: 37 are read differently,
  each time the top-level object instead of an inner one.
- **Extent in the full runs.** 7 of 65 trials have at least one reply that the two readings
  disagree on: numeric 2 (1 correct, 1 wrong), binary 5 (all correct). Six of the seven wrote
  the file from the terminal afterwards, one with a later `write_file`. 🔶 The effect on the
  outcome is not established; the affected numeric trials cost 9.46 cents against a mean of
  6.01, which is two trials. The runs were not restarted: the fix landed 85 minutes into a
  six-hour run, and a rerun on the fixed code is the clean number (§10.6).

### 10.6 Not done, and run notes

- 🔶 **No rerun on the fixed code.** `srvc-run1` is one run per subset on the code before
  `1eafe0a0`. The table for the paper should come from a rerun (`srvc-run2-*`).
- 🔶 **Only SARA.** Airline and USCIS have not been run with this harness.
- **Server.** vLLM was started for these runs and stopped at 16:26 UTC, five hours after the
  last run ended at 11:22 UTC. The waiter that was to announce the end used
  `pgrep -f "job-name srvc-run1"`, which matched its own command line and never returned. The
  server held GPU memory idle for that time, against the rule for this machine.

### 10.7 Cost of the terminus-2 baseline on SARA binary (2026-11-22) 🔶

No terminus-2 baseline was run on binary under the cost protocol (`t2fix-cost1-numeric` is
numeric only). The two older baseline runs hold the 30 binary tasks; `tools/inference_cost.py`
prices them from the request logs with the same simulated cache as the ledger
(`--match sara-binary`):

| Run | Correct | Macro-F1 | Calls per task | Cost no cache | Cost with cache |
| --- | --- | --- | --- | --- | --- |
| `sara-t2fix-run1` (terminus-2 with the truthful marker, the baseline of `09` §10.12) | 27/30 | 0.900 | 6.0 | 0.80 | **0.59** |
| `sara-t2-run1` (stock terminus-2) | 26/30 | 0.867 | 6.2 | 0.82 | 0.59 |
| `srvc-run1-binary` (terminus-2-harness v0.1, §10.2) | 24/30 | 0.799 | 11.9 | 3.68 | 3.04 |
| `kirasrvc-run1-binary` (terminus-kira-harness v0.1, §11.1) | 26/30 | 0.866 | 11.4 | 3.37 | 2.77 |

- 🔶 **Older protocol**: these runs had the 1,800 s limit and no cost budget. All 30 binary
  trials of both finished without an exception or a time-out and no reply was cut, so the
  limit did not bind on binary; on numeric the same run and its rerun under the cost protocol
  differ in accuracy (7/35 and 2/35) but little in cost (1.38 and 1.54 cents with cache).
- **What it says.** On SARA binary the baseline is at or above the harness (26 or 27 of 30
  against 24 and 26) at about a fifth of the with-cache cost. The gain of the harness is on
  numeric; on binary it buys nothing with this model.

## 11. The harness on KIRA's loop (2026-11-20)

`tools/dar_kira_srvc.py`, class `KiraSRVC`, run with `AGENT=kirasrvc`. KIRA
(`agents.baseline_kira`, DAR's second harness) is a terminus-2 subclass with native tool
calls and its own agent loop. The adapter does not copy the harness: it puts KIRA *under* the
SRVC classes in the class order,

    KiraSRVC -> Terminus2SRVC -> ... -> CostLedgerMixin -> _KiraUnderSRVC
             -> dar_kira_local.AgentHarness -> baseline_kira.AgentHarness -> Terminus2

so the two hooks in which the harness lives (`_handle_llm_interaction`: what did the solver
ask for; `_execute_commands`: do it and build the next message) end in KIRA's versions, and
KIRA's loop, marker polling and tool-call history stay as they are. ✅ This is the evidence
for the claim of §6 that the harness is separate from the base agent: the adapter is about
300 lines, and the shared code needed two generic changes (below), none specific to KIRA.

| Part | What the adapter does |
| --- | --- |
| Tools | `write_file`, `reader`, `verifier`, `compaction` are added to `execute_commands` and `task_complete`. `image_read` is not offered: its path through KIRA's loop does not pass `_execute_commands`, where the completion gate is. |
| Reply | `_KiraUnderSRVC` takes the four tools out of the reply's tool calls and hands the classes above a JSON object of the shape they read from a terminus-2 reply (`commands`, `subagent`, `write_file`, `task_complete`). One sub-agent per response; a second one is not run and the solver is told. |
| Model calls | Through harbor's LLM object instead of KIRA's direct `litellm` call, so `max_tokens`, the request time-out and the cost ledger are those of the terminus-2 version. Tool calls are read from the raw reply. |
| Branches | The reader and compaction requests carry the same tool definitions with `tool_choice="none"`. ✅ vLLM keeps the definitions in the prompt in that case (26 prompt tokens without tools, 281 with tools, 281 with tools and `tool_choice="none"`), so the branch shares the solver's prefix. The rubrics have their own context and no tools. |
| Wording | The harness's messages name JSON fields (`"subagent": {"name": "verifier"}`). `tool_wording` and `branch_wording` rewrite those phrases for a solver that calls tools. 🔶 A phrase table, not parameterised messages: a message added to the harness later has to be checked against it. |
| Skill and template | `tools/skills/solver_v5_tools` (solver v5 with the calls as tools) and `tools/templates/terminus-kira-srvc.txt` (KIRA's own text plus the rule and skill slots). Reader, compaction and rubric skills are the same files. |
| Time limits | KIRA's 600 s limit per step is switched off: a verifier round takes longer, and the protocol has no wall-clock limits. |
| Cut solver reply | KIRA asks once for a shorter reply. A second cut reply in the same step would end the trial with an exception in KIRA; the adapter passes it on as a reply without tool calls. |

Generic changes to shared code that the adapter needed:

- **Compaction counts turns, not message pairs** (`split_turns` in `dar_terminus2_srvc.py`).
  A turn is a user message, the assistant's reply and the tool messages that close its calls.
  For a terminus-2 context (strict user/assistant alternation) the result is the same.
- **The ledger's prompt text includes tool definitions and tool calls** (`prompt_text` in
  `dar_cost_ledger.py`), so that the simulated cache does not count a request with tools and
  one without as sharing a prefix. Unchanged for requests without tools.
- **Misplaced calls**: the patterns for a sub-agent call typed as a keystroke are a class
  attribute; the adapter adds "a keystroke that starts with a tool name".

Smoke runs (Qwen3.5-35B-A3B, SARA numeric; cost in US cents per task, no cache / with cache):

| Job | Tasks | Settings | Correct | Cost | What it showed |
| --- | --- | --- | --- | --- | --- |
| `kirasrvc-smoke1` | 1 | defaults | 0/1 | 12.27 / 8.82 | ✅ The loop runs end to end: survey, tool calls, reader branches that share the solver's prefix (9,137 of 20,452 prompt tokens read from the cache), verifier round, completion. The reader took 54% of the cost: five queries, 13 model calls, no line inserted, because the solver asked for units the survey had already put in its context ("lines 95-179 of /app/statute.txt · §152. Dependent defined"). With nothing to return, the branch went on as the solver in two of the calls (worked the case out, wrote tool calls as text). The calls reached nothing, but they cost. |
| `kirasrvc-smoke2` | 2 | `context_window=12000 compaction_min_tokens=4000 compaction_min_saving=-1` (compaction forced) | 2/2 | 6.30 / 4.82 | ✅ After the two reader fixes below: two queries that began with a line range were answered by the harness without a model call, one query went to a branch. ✅ Compaction applied three times on a tool-call conversation (15 messages to 9; the rebuilt context keeps each assistant message with its tool message) and the solver went on after each one. |

Changes after `kirasrvc-smoke1`, all in the shared reader code and none specific to KIRA:

- **A query that begins with line ranges is a direct range** (`direct_range_text`): the
  outline prints "lines a-b" next to each unit and the solver copies the row. Text after the
  ranges is ignored unless it names another file.
- **A reader result that inserts nothing says why**: "The reader leaves out lines that are
  already in your context: ...", with the ranges. Before, the result said only "No rule text
  was inserted" and the solver asked again in other words.

One of the three applied compactions in `kirasrvc-smoke2` made the solver's prompt longer
(14,748 to 14,848 tokens): the run switched the saving guard off (`compaction_min_saving=-1`)
to force the applied path. With the default guard (0.2) that call is declined.

### 11.1 Full runs on SARA (2026-11-20) ✅

`kirasrvc-run1-numeric` (35 tasks) and `kirasrvc-run1-binary` (30 tasks), started 16:35 UTC
from commit `46499edd` (with the `reply_object` fix of §10.5 and the two reader fixes above),
8 trials at a time each on one server, default settings, same protocol as §10. No trial ended
with an exception, none was stopped by the cost budget. Binary ended 20:53 UTC, numeric 22:13
UTC; the waiter stopped the server in the same command (22:14 UTC, no vLLM process, no GPU
process). No KIRA baseline was run (owner, 2026-11-20: the harness only). Cost detail:
`outputs/kirasrvc_run1_{numeric,binary}_inference_cost.json`.

| Run | Correct | Wilson 95% | Calls per task | Cost no cache | Cost with cache |
| --- | --- | --- | --- | --- | --- |
| `kirasrvc-run1-numeric` | 18/35 (51.4%) | 35.6-67.0% | 16.0 | 5.78 | **4.40** |
| `srvc-run1-numeric` (terminus-2 loop, §10) | 17/35 (48.6%) | 33.0-64.4% | 14.7 | 6.01 | 4.74 |
| `kirasrvc-run1-binary` | 26/30 (86.7%) | 70.3-94.7% | 11.4 | 3.37 | **2.77** |
| `srvc-run1-binary` (terminus-2 loop, §10) | 24/30 (80.0%) | 62.7-90.5% | 11.9 | 3.68 | 3.04 |

- ✅ **The harness gives the same result on the second base agent**: accuracy within one or
  two tasks of the terminus-2 version on both subsets, cost 7% and 9% lower with cache. Task
  by task against `srvc-run1`: numeric 14 correct in both, 3 only on terminus-2, 4 only on
  KIRA; binary 22 / 2 / 4. 🔶 One run each; the differences between the two base agents are
  not significant, and `srvc-run1` carries the bug of §10.5 while this run does not.
- ✅ **SARA binary macro-F1**, same rule as in §10.2: `kirasrvc-run1-binary` **0.866**
  (contradiction P 0.875 / R 0.875, entailment P 0.857 / R 0.857; no abstention), against
  0.799 on the terminus-2 loop.
- **The hard tasks are the same ones.** On numeric, 12 tasks are right in all three runs
  (`sc-run1`, `srvc-run1`, `kirasrvc-run1`) and 12 in none; on binary 20 and 2.

What the verifier round did (the answer in the file when the verifier was called, against the
final answer):

| | Numeric | Binary |
| --- | --- | --- |
| Correct before the verifier | 13/35 | 24/30 |
| Correct at the end | 18/35 | 26/30 |
| Wrong before, right after | 9 | 3 |
| Right before, wrong after | 4 | 1 |
| First report passed: trials (correct before) | 8 (4) | 19 (16) |
| First report did not pass: trials (correct before) | 27 (9) | 11 (8) |

- ✅ Numeric: five tasks net (13 to 18), the same direction and size as on terminus-2 (13 to
  17). The solver before the verifier is at 13 of 35 on both base agents.
- 🔶 Binary: two tasks net *gained* (24 to 26), where both terminus-2 runs lost two (§10.3).
  With three or four changed answers per run this is not a difference between base agents;
  taken together the three binary runs (`sc-run1` -2, `srvc-run1` -2, this run +2) say that
  the verifier changes the outcome of two to four answers and that no gain on binary is shown.

How the parts were used:

- ✅ **`write_file` as a tool is used by almost every solver**: 35 of 35 numeric trials and 29
  of 30 binary trials wrote the answer file through it (66 and 42 files); 4 and 5 trials also
  wrote it from the terminal at some point. On the terminus-2 loop, where it is a field of the
  JSON reply, fewer than half did (§10.4). A native tool is a stronger signal to this model
  than a field described in the prompt.
- **Reader.** One survey per trial. The solver called the reader in 19 of 35 numeric trials
  (43 calls: 35 direct ranges, 8 model branches) and 16 of 30 binary trials (27 calls: 24
  direct, 3 branches). 22 and 16 of those calls inserted nothing because the lines were
  already in the solver's context: the solver still asks for what it has, but since the fix
  after `kirasrvc-smoke1` such a call costs a solver step and no reader branch. The reader's
  share of the cost is 14% and 16% (17% and 20% on terminus-2).
- **Compaction** was not called in either run (solver prompt at the last step: median 14,753
  tokens on numeric, max 25,550; median 7,843 on binary). The applied path on a tool-call
  conversation is covered by `kirasrvc-smoke2` only.
- **Kept thinking.** 33 cut replies on numeric and 15 on binary were handed to the next call.

### 11.2 Cost of the KIRA baseline from the runs of 2026-10-16 (estimate, 2026-11-22) 🔶

No KIRA baseline was run under the cost protocol. The only baseline KIRA trials with this model
are `sara-kira-run1` plus `sara-kira-rerun9` (`06` §1, wrapper-repaired set: 56 finished trials
and the 9 that were rerun after the crash fix). Priced on the same price card:

| Run | Correct | Calls per task | Input / output tokens | Cost no cache | Cost with cache |
| --- | --- | --- | --- | --- | --- |
| KIRA baseline, numeric | 11/35 | 8.9 | 83,052 / 8,556 | 2.02 | 1.37 |
| terminus-kira-harness v0.1, numeric (§11.1) | 18/35 | 16.0 | 201,184 / 29,618 | 5.78 | 4.40 |
| KIRA baseline, binary | 26/30 | 7.3 | 63,172 / 3,646 | 1.25 | 0.78 |
| terminus-kira-harness v0.1, binary (§11.1) | 26/30 | 11.4 | 101,699 / 19,449 | 3.37 | 2.77 |

- **How it was computed.** `tools/inference_cost.py` does not read these trials (KIRA calls the
  model outside harbor's LLM object, so there is no ledger and no `debug.json`). The token
  counts are the per-step `metrics` of `agent/trajectory.json`, whose sums equal the totals in
  `result.json` in all 65 trials ✅. The no-cache cost is exact. The with-cache cost assumes
  that each request reads the previous request's prompt from the cache; the prompts grow
  strictly in all 65 trials, so this is the same rule the ledger applies to an append-only
  conversation, but it was not computed by the ledger.
- 🔶 **Not the same protocol.** These trials ran with the 1,800 s limit (none timed out) and
  before the cost budget existed; nine tasks are a second draw. For terminus-2 the rerun under
  the cost protocol moved the baseline from 7/35 to 2/35 (`09` §10.12), so a number from an
  older run is an estimate, not the baseline row of a table.
- **What it says if it holds.** On numeric the harness is worth seven tasks (11 to 18) at 3.2
  times the with-cache cost. On binary the baseline is already at 26/30 and the harness costs
  3.6 times as much for the same count.

### 11.3 Which rubric failed in the trials that flipped (2026-11-24) 🔶

Read from `agent/rubric_verifier/summary.json` of the four v0.1 runs (round 1 status per rubric;
the answer before the round against the final answer and the gold label). Numeric is
`srvc-run1-numeric` plus `kirasrvc-run1-numeric` (70 trials), binary the two binary runs (60).

| Rubric | Numeric: FAIL on answers right before / wrong before | Numeric: FAIL in the 16 wrong-to-right / 7 right-to-wrong trials | Binary: FAIL in the 4 wrong-to-right / 4 right-to-wrong trials |
| --- | --- | --- | --- |
| Section table | 10/26, 26/44 | 13 / 5 | 3 / 1 |
| Fact table | 8/26, 20/44 | 9 / 5 | 1 / 4 |
| Grounded reasoning | 10/26, 27/44 | 14 / 5 | 4 / 1 |

- 🔶 Co-occurrence, not attribution: the rubrics mostly fail together (a rubric was the only one
  to fail in 3 of the 16 wrong-to-right trials), and the counts are small.
- On numeric the section table and grounded reasoning are present in most corrections; the fact
  table in about half. No rubric separates right from wrong answers well (it fails 31 to 38% of
  right answers and 45 to 61% of wrong ones).
- On binary the fact table failed in all 4 trials that went from right to wrong and in 1 of the
  4 that went from wrong to right. It is the first candidate to drop or to tighten on
  two-valued tasks; 4 trials do not decide that.
- **Other DAR subsets.** Grounded reasoning has no wording tied to the shape of the document.
  The section table, the reader's outline and the solver's `## Sections` all rest on "every
  top-level unit of the rule document": SARA has 9, the Airline document has one first-level
  heading with five levels below it, the USCIS-AAO documents are unheaded prose of 574 to 3,231
  characters. Whether the model picks a useful level there by itself is not tested.

## 12. Airline and USCIS-AAO (2026-11-24)

The other two subsets of the DAR Harbor dataset, run with the terminus-2 version
(`AGENT=t2srvc`, `SUBSET=airline` and `SUBSET=uscis`). No baseline is run on them (owner).

| | Airline | USCIS-AAO |
| --- | --- | --- |
| Tasks | 80 | 28 |
| Answer | whole number of dollars, exact match | `Accepted` or `Dismissed` (14 and 14) |
| Rule document | one for all tasks, 19,624 characters, markdown with one first-level heading and five levels below | one per task, 574 to 3,231 characters, unheaded prose |
| DAR paper, Qwen3.5-35B-A3B: direct, terminus-2, KIRA | 0.14, 0.01, 0.01 (accuracy) | 0.48, 0.61, 0.72 (macro-F1) |

**v0.1 is frozen for these runs**: the skills, the rubric table and every parameter are the
ones of §9, so the two subsets are tasks the skills were not written against. The harness code
is the current one (with the `write_file` fix of §10.5). The only change is in the tooling: the
two `SUBSET` values, macro-F1 for `uscis-aao` in `dar_job_summary.py`, short task names in
`sc_run_report.py`.

### 12.1 Smoke runs ✅

Two tasks of each subset (`airline-smoke1`, `uscis-smoke1`), read for whether the parts work
on these documents, not for accuracy.

| | `airline-smoke1` | `uscis-smoke1` |
| --- | --- | --- |
| Correct | 1/2 | 1/2 |
| Rows in the reader's outline | 8 and 11 | 1 and 2 |
| Characters of rule text the survey delivered | 16,025 and 18,718 of 19,624 | the whole document |
| Rows in the section table of the verifier | 8 and 13 | 4 and 6 |
| Rubrics that did not pass | 5 of 6, 13 findings, every quote found | 0 of 6 |
| Finish | both revised after the report (one right, one wrong) | both verified |
| Cost per task, no cache / with cache (cents) | 9.94 / 7.94 | 3.06 / 2.75 |

- ✅ **"Top-level unit" needs no change.** On the Airline document the reader and the verifier
  take the second and third heading levels as units by themselves; on the USCIS documents the
  verifier splits the prose into its requirements. The question of §11.3 is answered for the
  smoke tasks, and no skill was changed.
- 🔶 On USCIS the reader has nothing to select: its outline has one or two rows and the survey
  hands over the whole document. It costs one call per task.
- 🔶 Airline costs more than SARA numeric in these two tasks (about 60,000 output tokens per
  task against 33,000), so the full run is estimated at 15 hours or more.
- As on SARA with the terminus-2 version, the solver wrote the answer file from the terminal in
  all four trials and did not use `write_file`.

### 12.2 Full runs (2026-11-25) ✅

`srvc-airline-run1` (80 tasks, 8 at a time) and `srvc-uscis-run1` (28 tasks, 4 at a time) ran
together from 2026-11-24 20:53 UTC; USCIS-AAO ended at 05:27 and Airline at 14:44 on the 25th.
Every trial finished without an exception, and the server was stopped when the second run ended.

| | Airline | USCIS-AAO |
| --- | --- | --- |
| Correct | 9/80 (11.3%, Wilson 95% 6.0% to 20.0%) | 17/28 (60.7%, 42.4% to 76.4%) |
| Macro-F1 | | 0.607 |
| DAR paper: direct, terminus-2, KIRA | 0.14, 0.01, 0.01 | 0.48, 0.61, 0.72 |
| Correct before the verifier's report | 5/80 | 17/28 |
| Calls per task | 17.3 | 11.7 |
| Output tokens per task | 56,386 | 28,213 |
| Cost per task, no cache / with cache (cents) | 9.03 / 7.38 | 3.86 / 3.44 |
| Dearest trial, no cache (cents) | 19.23 | 5.86 |

The paper's numbers are single runs of other harness code with a time limit; ours are single
runs at temperature 0.7. On USCIS-AAO one task is 3.6 points.

- ✅ **Airline: the result is the paper's direct number, not its terminus-2 number.** 9/80 lies
  within sampling distance of the 0.14 of direct reasoning and well above the 0.01 the paper
  reports for both agent harnesses. The set stays unsolved: no task of complexity 2 is right.

  | Complexity | Tasks | Right before the report | Right at the end |
  | --- | --- | --- | --- |
  | 0 | 23 | 1 | 7 |
  | 1 | 23 | 4 | 2 |
  | 2 | 34 | 0 | 0 |

- ✅ **Airline: the verifier round carries the gain, as on SARA numeric.** 76 of 80 first reports
  did not pass. After them 7 wrong answers became right and 3 right answers became wrong (5 to
  9 right). The answers that stay wrong also move toward the label: the median relative error
  goes from 9.1% to 4.9%, and the share of answers within 5% of the label from 28% to 51%
  (within 10%: 55% to 76%).
- 🔶 **Airline: the rubrics do not tell right from wrong answers.** Each rubric failed on 4 of
  the 5 answers that were right before the report and on 50 to 59 of the 75 that were wrong.
  The round helps because almost every answer is wrong and a second pass with findings repairs
  some, not because a FAIL marks the wrong ones (the same reading as §11.3).
- ✅ **USCIS-AAO: the verifier changed nothing.** 16 reports passed and 12 did not; after the
  12 the solver kept its answer every time (8 right, 4 wrong). A FAIL was no more frequent on
  wrong answers than on right ones (section table 1/11 against 4/17, fact table 2/11 against
  5/17, grounded reasoning 2/11 against 2/17). The verifier is 2.07 of the 3.44 cents.
  The errors are balanced: 6 `Dismissed` cases answered `Accepted`, 5 the other way.
- 🔶 **USCIS-AAO equals the paper's terminus-2 number (0.61) and is below its KIRA number
  (0.72).** With 28 tasks the interval covers both. Without a baseline of our own on this set
  the run does not show a gain from the harness.
- ✅ **Compaction is used on Airline**: 13 automatic calls (the solver's prompt goes from about
  31,000 to about 17,000 tokens), against one call in all 65 SARA trials. None on USCIS-AAO.
- 🔶 **Half of the verifier's calls on Airline reach the output limit.** 124 of 240 rubric runs
  (and 35 of 84 on USCIS-AAO) had a reply cut at its output limit and the report was then
  written without thinking from the cut reply's notes ("kept thinking", §9). The rubric tables are still built
  (median 11 rows for the section table and 10 for the fact table on Airline; 3 and 10 on
  USCIS-AAO), but the cut replies are paid for: the verifier is 2.76 of the 7.38 cents on Airline.
- One Airline trial was stopped by the cost budget of 0.15 USD before it finished and is
  counted as wrong.
- The solver asked the reader again in 12 of 80 Airline trials and in 1 of 28 USCIS-AAO trials.
  `write_file` was used in 26 of 80 Airline trials (52 files, none failed) and 4 of 28 USCIS-AAO
  trials; elsewhere the answer file was written from the terminal.

Cost per task by role, with cache (cents):

| | Solver | Reader | Section table | Fact table | Grounded reasoning | Compaction |
| --- | --- | --- | --- | --- | --- | --- |
| Airline | 3.75 | 0.83 | 0.97 | 0.87 | 0.92 | 0.04 |
| USCIS-AAO | 1.11 | 0.26 | 0.62 | 0.79 | 0.66 | 0 |

Files: `outputs/srvc_airline_run1_inference_cost.json`, `outputs/srvc_uscis_run1_inference_cost.json`.

SARA is not run again (owner, 2026-11-24): the SARA rows of the terminus-2 version stay those of
`srvc-run1`, which ran before the `write_file` fix (§10.5: 7 of 65 trials met the bug, 6 of them
ended right), while Airline and USCIS-AAO run on the fixed code. A table that holds both needs a
note saying so.

### 12.3 The terminus-kira version on the two subsets (2026-11-29)

The owner asked for the terminus-kira-harness v0.1 (`AGENT=kirasrvc`) on Airline and USCIS-AAO
as well. Skills and parameters are frozen as in §12; no baseline is run.

Smoke runs, two tasks of each subset (`kirasrvc-airline-smoke1`, `kirasrvc-uscis-smoke1`), read
for whether the parts work ✅:

| | `kirasrvc-airline-smoke1` | `kirasrvc-uscis-smoke1` |
| --- | --- | --- |
| Correct | 0/2 | 1/2 |
| Rows in the reader's outline (median) | 14.5 | 1.5 |
| Rubrics that did not pass | 6 of 6 | 1 of 6 |
| Finish | both revised after the report, both wrong | one verified (right), one revised (wrong) |
| Calls per task | 22.5 | 16.5 |
| Cost per task, no cache / with cache (cents) | 9.60 / 7.27 | 4.25 / 3.53 |

No trial had an exception, every trial has a verifier round, the answer file was written with
`write_file` in all four trials (no failed write), and the cost per task is close to that of the
terminus-2 version (§12.1). The full runs `kirasrvc-airline-run1` and `kirasrvc-uscis-run1`
started on 2026-11-29, 20:53 UTC (§12.4).

### 12.4 Full runs of the terminus-kira version (2026-11-30) ✅

`kirasrvc-airline-run1` (80 tasks, 8 at a time) and `kirasrvc-uscis-run1` (28 tasks, 4 at a
time) ran together; USCIS-AAO ended at 04:57 UTC and Airline at 13:21 on the 30th, and the server
was stopped when the second run ended. Two Airline trials ended with an exception (below) and are
counted as wrong.

| | Airline | USCIS-AAO |
| --- | --- | --- |
| Correct | 11/80 (13.8%, Wilson 95% 7.9% to 23.0%) | 13/28 (46.4%, 29.5% to 64.2%) |
| Macro-F1 | | 0.464 |
| terminus-2 version (§12.2) | 9/80 | 17/28, macro-F1 0.607 |
| DAR paper: direct, terminus-2, KIRA | 0.14, 0.01, 0.01 | 0.48, 0.61, 0.72 |
| Correct before the verifier's report | 5/80 | 17/28 |
| Calls per task | 19.4 | 12.6 |
| Output tokens per task | 52,122 | 26,428 |
| Cost per task, no cache / with cache (cents) | 8.90 / 7.01 | 3.70 / 3.25 |
| Dearest trial, no cache (cents) | 21.94 | 7.96 |

- ✅ **Airline: the same picture as the terminus-2 version.** 11/80 against 9/80, both at the
  paper's direct number and above the 0.01 of the paper's agent harnesses. Before the report 5
  answers were right in both versions. After it 8 wrong answers became right and 2 right ones
  wrong. The median relative error of the 78 graded answers goes from 10.7% to 4.8%, and the
  share within 5% of the label from 27% to 51% (within 10%: 47% to 83%).

  | Complexity | Tasks | Right before the report | Right at the end |
  | --- | --- | --- | --- |
  | 0 | 23 | 1 | 7 |
  | 1 | 23 | 4 | 3 |
  | 2 | 34 | 0 | 1 |

- 🔶 On Airline the rubrics separate a little better here than in the terminus-2 version, on
  five right answers only: FAIL on 2, 1 and 2 of the 5 answers that were right before the report
  (section table, fact table, grounded reasoning) and on 57, 48 and 63 of the 73 wrong ones.
- ✅ **USCIS-AAO: the verifier round lowered the result from 17/28 to 13/28.** 16 first reports
  did not pass. After them 4 right answers were changed to wrong ones and no wrong answer became
  right (7 right answers and 5 wrong ones were kept). The section table failed 9 of the 17
  right answers and 3 of the 11 wrong ones; all 4 answers that flipped had a section table
  FAIL. In the terminus-2 version the same reports changed no answer (§12.2): the two versions
  have the same 17/28 before the report and differ in whether the solver gives way.
- 🔶 **USCIS-AAO at macro-F1 0.464 is below every number of the paper** (0.48, 0.61, 0.72),
  with an interval of 28 tasks that reaches 0.64. Final errors: 8 `Dismissed` cases answered
  `Accepted`, 7 the other way.
- 🔶 **Two Airline trials ended with `BadRequestError`** (`airline-cases-12` and
  `airline-cases-49`, both complexity 2). In both, a solver reply was cut at the output limit of
  16,384 tokens and the next request was rejected by the server with a JSON error
  (`Unterminated string`, `Expecting value`). The likely cause is a tool call cut in the middle
  of its arguments and sent back in the history; this is not confirmed, and about 19 other cut
  solver replies in the run went through. No such exception in the other three runs of this
  version (93 trials). Not fixed and not run again; the trials are in the denominator.
- Two other Airline trials were stopped by the cost budget of 0.15 USD.
- As in §12.2, more than half of the verifier's rubric runs on Airline had a reply cut at the
  output limit (130 of 237; 30 of 84 on USCIS-AAO).
- How the parts were used: the solver asked the reader again in 37 of 80 Airline trials and 17 of
  28 USCIS-AAO trials (terminus-2 version: 12 and 1); the answer file was written with
  `write_file` in 79 of 80 and 25 of 28 trials, no write failed; compaction ran 5 times on
  Airline and never on USCIS-AAO.

Cost per task by role, with cache (cents):

| | Solver | Reader | Section table | Fact table | Grounded reasoning | Compaction |
| --- | --- | --- | --- | --- | --- | --- |
| Airline | 3.66 | 0.69 | 0.93 | 0.88 | 0.83 | 0.02 |
| USCIS-AAO | 1.02 | 0.30 | 0.63 | 0.69 | 0.60 | 0 |

Files: `outputs/kirasrvc_airline_run1_inference_cost.json`,
`outputs/kirasrvc_uscis_run1_inference_cost.json`.

### 12.5 v0.1 on the four subsets

Single runs at temperature 0.7. Cost in cents per task, with cache.

| | SARA numeric | SARA binary | Airline | USCIS-AAO |
| --- | --- | --- | --- | --- |
| terminus-2-harness v0.1 | 17/35, 4.74 | 24/30 (macro-F1 0.799), 3.04 | 9/80, 7.38 | 17/28 (0.607), 3.44 |
| terminus-kira-harness v0.1 | 18/35, 4.40 | 26/30 (0.866), 2.77 | 11/80, 7.01 | 13/28 (0.464), 3.25 |
| Right before the report, terminus-2 / KIRA version (§10.3, §11.1, §12) | 13 / 13 | 26 / 24 | 5 / 5 | 17 / 17 |
| Change in the verifier round, terminus-2 / KIRA version | +4 / +5 | -2 / +2 | +4 / +6 | 0 / -4 |

🔶 Across the four subsets the verifier round gains in all four runs on the sets with a numeric
answer (most first answers are wrong, and a second pass with findings repairs some) and has no
net gain on the sets with a two-valued answer (-2, +2, 0, -4: 4 tasks lost over the four runs).

## 13. v0.2 (2026-11-30)

Owner, 2026-11-30: the one cell where v0.1 is behind the DAR paper by more than noise is
USCIS-AAO on the terminus-kira version (macro-F1 0.464 against 0.72); start there, call the
result v0.2, target: better than the paper. `AGENT=t2srvc2` and `AGENT=kirasrvc2`.

### 13.1 What v0.1 does on USCIS-AAO 🔶

From `srvc-uscis-run1` and `kirasrvc-uscis-run1` (§12.2, §12.4), read with the gold labels
offline:

- **The first answers are the same.** The two versions give the same answer before the report
  on 24 of 28 tasks and are both at 17/28. Nine tasks are wrong in both.
- **The verifier does not separate right from wrong answers.** In the terminus-kira run the
  section table fails 9 of 17 right first answers and 3 of 11 wrong ones. On 4 of the 9 tasks
  that both versions answer wrong, all three rubrics pass.
- **The four lost tasks of the terminus-kira run** (`3ea42a14`, `9cde868d`, `d9377ea9`,
  `fbfd1fe8`; right before the report, wrong after it): in three of them the finding that
  moved the solver rests on what the material does not say. One cites the ground rule itself
  ("facts not mentioned as previously submitted were not submitted, making them new facts"),
  one faults the answer for a requirement "not found in the rule document", one takes two
  words of the case summary literally.
- **Cause.** The ground rule of report format v3 reads the case as complete: what it does not
  mention did not happen (`10` §6.3, written for SARA, whose labels come from programs with
  negation as failure). A USCIS-AAO case is a summary of a proceeding and its statute file is
  an excerpt of 574 to 3,231 characters. There the rule licenses findings from what a summary
  leaves out, and the solver of v0.1 has no way to tell such a finding from one that rests on
  stated text.
- **The nine tasks wrong in both versions** go both ways (gold Accepted answered Dismissed 4,
  the reverse 5). They are judgments on the weight of evidence and on whether a party's
  argument is established. The verifier reads the same material with the same model, so it
  does not find them. **The verifier round cannot lift USCIS-AAO above the first answers**
  (17/28, macro-F1 0.607); v0.2 as defined below can only stop the loss.

### 13.2 What changes

| | v0.1 | v0.2 |
| --- | --- | --- |
| Report format | `rubric_report_v3`: the case is complete, a condition that requires an absence is met when the case is silent | `rubric_report_v4`: silence does not fault the answer file (as before) **and does not prove a finding**; a finding names its ground, `rests_on: stated \| silence`, and its effect, `affects_answer: yes \| no \| unclear` |
| Solver skill | `solver_v5`, `solver_v5_tools`: a finding holds or does not hold | `solver_v6`, `solver_v6_tools`: correcting the file and changing the answer value are two decisions; the value changes only on a finding that holds, rests on stated text and changes a step the value depends on |
| Harness code | findings have issue, rule text, basis | further one-line fields of a finding are logged and printed under it as labels (`_finding_labels`); the harness does not interpret them |
| terminus-kira adapter | a reply that ends inside a tool call is sent back in the history; the server then rejects every later request (2 Airline trials, §12.4) | such a reply is handled like any cut reply (`_arguments_complete`, `_cut_reply`) |

Unchanged: the architecture, the three rubrics, the reader, compaction, all parameters. The
decision on every finding stays with the solver; nothing is judged from the trajectory.

Not in v0.2:

- **No offline replay of the verifier.** It was the plan. The verifier writes 64% of the
  output tokens of a USCIS-AAO run (472K of 740K), so replaying it on the 56 stored first
  answers costs as much server time as a full run, and a full run also shows what the solver
  does with the labels.
- **Nothing that changes the first answer.** One candidate for the solver skill came out of
  reading the nine tasks: keep apart what the case states as having happened and what it
  reports someone as claiming or as having decided. It is guidance on reasoning, not on the
  harness, so it is left for the owner to decide.

🔶 v0.2 was designed after reading the USCIS-AAO results of v0.1. Its USCIS-AAO numbers are
therefore not held-out numbers; those of v0.1 in §12 remain the held-out ones. 28 tasks in one
run at temperature 0.7 have a 95% interval of about ±18 points.

### 13.3 Runs

Queue of 2026-11-30 (one script: server up, two smoke tasks per version on USCIS-AAO, a
mechanical gate, the runs, server down): `kirasrvc2-uscis-run1` and `kirasrvc2-binary-run1`,
then `srvc2-uscis-run1` and `srvc2-binary-run1`. SARA binary is the other two-valued subset
and the regression check for the ground rule that was written for it.

Run notes: the first two starts of the queue failed within seconds, every trial with `Failed
to start tmux session`. The agent name is used as the tmux session name and the names of the
two v0.2 classes had a period in them (`...-v0.2`); they are now `terminus-2-srvc-v02` and
`terminus-kira-srvc-v02`. The smoke runs of the third start (2 USCIS-AAO tasks on the
terminus-kira version, 2 SARA binary tasks on the terminus-2 version) ended without an
exception, 4 of 4 findings labelled.

#### The terminus-kira version (`kirasrvc2-uscis-run1`, `kirasrvc2-binary-run1`) ✅

Single runs, temperature 0.7, 8 trials at a time. No exception, no trial stopped by the budget.

| | USCIS-AAO v0.1 | USCIS-AAO v0.2 | SARA binary v0.1 | SARA binary v0.2 |
| --- | --- | --- | --- | --- |
| Right | 13/28 | **16/28** | 26/30 | **25/30** |
| Macro-F1 | 0.464 | **0.562** | 0.866 | **0.832** |
| DAR paper, KIRA | 0.72 | | 0.829 | |
| Right before the report | 17 | 16 | 24 | 24 |
| Right to wrong / wrong to right in the verifier round | 4 / 0 | 1 / 1 | 1 / 3 | 0 / 1 |
| Report not passed, on right / wrong first answers | 11 of 17 / 5 of 11 | 9 of 16 / 6 of 12 | 8 of 24 / 3 of 6 | 9 of 24 / 3 of 6 |
| Cost per task, no cache / with cache (cents) | 3.70 / 3.25 | 4.01 / 3.44 | 3.37 / 2.77 | 3.57 / 2.87 |

- ✅ **The loss in the verifier round on USCIS-AAO is gone** (-4 to 0), which is what v0.2
  was built for. The one task lost (`7710d382`) has two findings labelled stated / yes that
  say the answer does not take account of a discretion clause; the one won (`cbcadc1b`) has
  two findings labelled stated / yes as well.
- 🔶 **The target is not reached on USCIS-AAO**: 0.562 against 0.72. The verifier round is at
  zero and the first answers are where they were (16, 17 and 17 of 28 in the three runs).
- 🔶 **SARA binary: 25 against 26**, within what one draw moves. One mechanism is visible,
  though: `s151-b-pos`, the task for which the closed-world ground rule was written (`10`
  §6.3), is wrong again. The first answer is wrong, the verifier writes findings of the
  "cannot be determined" kind again (labelled stated / yes, against the format), and nothing
  tells the solver that the case is to be read as complete. In v0.1 this task went from wrong
  to right in the verifier round. **The two subsets pull the ground rule in opposite
  directions**: reading silence as absence is right for SARA and wrong for USCIS-AAO.
- **Labels.** USCIS-AAO, 40 findings: stated / no 25, stated / yes 7, stated / unclear 4,
  silence / yes 3, silence / unclear 1. SARA binary, 29 findings: stated / no 18, stated /
  yes 5, silence / yes 4, others 2. Most findings are, in the verifier's own view, about the
  file and not about the answer. 🔶 Over the two runs a finding labelled stated / yes is on 3
  of 40 right first answers and on 5 of 18 wrong ones: a weak signal in the right direction on
  small numbers. Few findings are labelled silence (9 of 69), so the stop of the loss comes
  more from the solver's two-decisions rule and the `affects_answer: no` label than from the
  silence label.
- **A majority vote would not help on USCIS-AAO** 🔶. Over the first answers of the three
  runs that exist (terminus-2 v0.1, terminus-kira v0.1 and v0.2; the part of the solver skill
  that leads to the first answer is the same in all three) 14 tasks are right three times, 9
  are wrong three times and 5 vary; the majority answer is right on 17 of 28. The nine are
  the same nine as in §13.1. They are stable errors of the model on this material, not
  noise, so neither sampling nor a verifier with the same model moves them.

Files: `outputs/kirasrvc2_uscis_run1_inference_cost.json`,
`outputs/kirasrvc2_binary_run1_inference_cost.json`.

#### The terminus-2 version (`srvc2-uscis-run1`, `srvc2-binary-run1`) ✅

Single runs, same settings, ended 2026-12-01 00:18 UTC. No exception, no trial stopped by the
budget. The server was stopped when the queue ended.

| | USCIS-AAO v0.1 | USCIS-AAO v0.2 | SARA binary v0.1 | SARA binary v0.2 |
| --- | --- | --- | --- | --- |
| Right | 17/28 | **13/28** | 24/30 | **24/30** |
| Macro-F1 | 0.607 | **0.464** | 0.799 | **0.796** |
| DAR paper, Terminus-2 | 0.61 | | 0.833 | |
| Right before the report | 17 | 13 | 26 | 23 |
| Right to wrong / wrong to right in the verifier round | 0 / 0 | 2 / 2 | 3 / 1 | 2 / 3 |
| Report not passed, on right / wrong first answers | 8 of 17 / 4 of 11 | 10 of 13 / 4 of 15 | 9 of 26 / 2 of 4 | 6 of 23 / 4 of 7 |
| Cost per task, no cache / with cache (cents) | 3.86 / 3.44 | 3.91 / 3.49 | 3.68 / 3.04 | 3.24 / 2.68 |

- 🔶 **USCIS-AAO is four tasks lower than in v0.1, and all four are lost before the report.**
  The first answers are right on 13 tasks against 17; the verifier round is at zero (2 lost,
  2 won). The part of the solver skill that leads to the first answer is the same in v5 and
  v6, so this is the spread of the first answers between runs, and it is larger than the
  three earlier runs suggested (17, 17, 16, now 13).
- **First answers over the four runs that exist**: 11 tasks right four times, 9 wrong four
  times (the same nine as in §13.1), 8 vary. The spread comes from those 8; the ceiling of a
  run with these first answers is 19/28.
- **SARA binary ends at 24/30 in both versions**, by different routes: v0.1 starts from 26
  right first answers and loses two in the verifier round, v0.2 starts from 23 and wins one.
- **Labels, terminus-2 version.** USCIS-AAO, 37 findings: stated / yes 16, stated / no 11,
  stated / unclear 7, silence / yes 3. SARA binary, 21 findings: stated / yes 11, stated / no
  9, silence / no 1. On SARA binary a stated / yes finding is on 2 of 23 right first answers
  and on 4 of 7 wrong ones; on USCIS-AAO on 3 of 13 and 3 of 15, which is no signal.

Files: `outputs/srvc2_uscis_run1_inference_cost.json`,
`outputs/srvc2_binary_run1_inference_cost.json`.

#### What the four v0.2 runs say 🔶

| | terminus-2 v0.1 | terminus-2 v0.2 | terminus-kira v0.1 | terminus-kira v0.2 | DAR paper T2 / KIRA |
| --- | --- | --- | --- | --- | --- |
| USCIS-AAO macro-F1 | 0.607 | 0.464 | 0.464 | 0.562 | 0.61 / 0.72 |
| SARA binary macro-F1 | 0.799 | 0.796 | 0.866 | 0.832 | 0.833 / 0.829 |
| USCIS-AAO, change in the verifier round (tasks) | 0 | 0 | -4 | 0 | |

- The verifier round of v0.2 is at zero on USCIS-AAO in both versions (v0.1: 0 and -4). With
  one run per cell this supports "the round no longer loses" for the terminus-kira version
  and nothing more.
- **Neither version beats the DAR paper on USCIS-AAO**, and the final numbers of the two
  versions have swapped places between v0.1 and v0.2 only because the first answers moved.
  A single run of 28 tasks cannot rank these configurations: what is needed is either several
  runs per cell or a change that moves the nine stable errors.

### 13.4 Solver skill v7: stated facts and reported claims (2026-11-30, owner's approval)

The owner approved one line of reasoning guidance in the solver skill as a trial for the first
answers on USCIS-AAO. `solver_v7` / `solver_v7_tools` are v6 with this addition to step 2 (go
through the case facts):

> Keep apart what the case states as having happened and what it reports someone as claiming,
> arguing or having decided. A reported claim or decision is a fact about what that person
> said or did, not about what it asserts: a condition that requires something to have happened
> or to have been shown is met by what the case states as fact, not by someone's saying that
> it is met, and it is not failed only because someone decided that it is not.

🔶 The line comes from reading the errors of v0.1 on USCIS-AAO with the gold labels. It names
no task, no provision and no answer, and it reads both ways (a party's claim does not meet a
condition, an earlier decision does not fail it), but the USCIS-AAO numbers of any run that
uses it are not held-out.

Runs (v0.2 agent of the terminus-kira version with `--ak solver_skill_path=...`, nothing else
changed): `kirasrvc2-s7-uscis-run1` and `kirasrvc2-s7-binary-run1`. The two terminus-2 runs
that were queued behind them were cancelled before they started (owner, 2026-12-01: only the
USCIS-AAO cell of the terminus-kira version is worked on).

| run (single run) | right | macro-F1 | first answer right | right to wrong / wrong to right | cents per task (no cache / with cache) |
|---|---|---|---|---|---|
| USCIS-AAO, v0.2 (§13.3) | 16 / 28 | 0.562 | 16 | 1 / 1 | 4.01 / 3.44 |
| USCIS-AAO, v0.2 + solver v7 | 9 / 28 | 0.337 | 14 | 7 / 1 | 4.49 / 3.83 |
| SARA binary, v0.2 (§13.3) | 25 / 30 | 0.832 | 24 | 0 / 1 | 3.57 / 2.87 |
| SARA binary, v0.2 + solver v7 | 23 / 30 | 0.760 | 24 | 4 / 3 | 3.53 / 2.81 |

- ✅ **v7 is not adopted.** First answers on USCIS-AAO are not better (14, inside the 13 to 17
  of the other runs) and the verifier round turned seven right answers into wrong ones. SARA
  binary has the same number of right first answers (24) and a lower final result, because
  four right answers were changed in the verifier round (none in the v0.2 run). One run per
  cell, so the size of the drop is not established; nothing in these runs speaks for the line.
- The USCIS-AAO run was stopped by hand with 26 of 28 trials finished: the last two trials had
  been running for more than two hours on a configuration that was already discarded. They
  count as wrong in the 9 / 28 (9 of the 26 finished ones are right).
- 🔶 In the v7 run the solver changed the answer value on findings labelled `stated` with
  `affects_answer: yes` or `unclear`: the two-decisions rule of solver v6 does not hold the
  value when the verifier, the same model reading the same record, weighs it differently.

### 13.5 The USCIS-AAO cell of the terminus-kira version (2026-12-01, owner's instruction)

Owner, 2026-12-01: of the v0.1 results only USCIS-AAO on the terminus-kira version is
unsatisfactory (macro-F1 0.464 against 0.72 for KIRA in the DAR paper). This one cell may be
optimised on its own, with the aim of a result near the paper's; every other cell keeps its
v0.1 result; nothing else is run. This section records everything that was tried.

🔶 **Nothing in this section is held-out.** USCIS-AAO has 28 test tasks and no development
set (the five smoke tasks are among the 28). The guidance texts below were written after
reading the wrong answers of earlier runs next to the gold labels, and the configurations
were compared on the same 28 tasks. The texts name no task, no provision and no answer, and
the gold labels never reach a prompt. A number from this section in the paper table needs a
note that this cell was tuned on its test tasks and uses a configuration the other cells do
not have (wording: owner).

**Where the errors are** (six runs of the harness on USCIS-AAO, both versions, §12 and §13.3
to §13.4; one more run is added below):

- First answers: 13 to 17 of 28 right. Seven tasks have a wrong first answer in all six runs
  (four with gold Accepted, three with gold Dismissed) and two more in five of six; fifteen
  are right in at least five of six.
- ✅ The verifier round changed 21 answers in these six runs: 17 from right to wrong, 4 from
  wrong to right. A failed rubric does not mark a wrong answer: in the four terminus-kira
  runs at least one rubric failed on 37 of 64 right first answers and on 23 of 47 wrong
  ones, and the reasoning rubric failed on 14 of the 64 and on 4 of the 47. The verifier is
  the same model reading the same short summary: where it differs from the solver it is a
  second sample of the same judgement, and a wrong answer that the model holds stably
  passes. On this subset the round carries no usable signal about correctness.

**First-answer proxy.** To compare guidance texts without a full run each time,
`tools/uscis_first_answer_proxy.py` asks the model once per sample, with no harness: the task
instruction with the statute inline, an optional guidance text, "reason step by step, then
`Answer: ...`"; T 0.7, thinking on, `max_tokens` 16384. Texts and per-task answers:
`outputs/uscis_first_answer_proxy/`.

| condition | what the guidance says | samples right |
|---|---|---|
| base | none | 18 / 28 (0.64) |
| g1 | five steps: name the ground of the decision under review, test the ground against the rule text, test the party's evidence against it (burden on the party), being heard is not succeeding, ask for what the rule asks | 34 / 55 (0.62) |
| g2 | write the strongest argument for the party and the strongest against, then decide which fails on the rule text | 30 / 55 (0.55) |
| g3 | g1 without the test of the ground: burden, weighing, form against substance | 32 / 56 (0.57) |
| g4 | only the grounds the office relied on are in dispute, each decided on the rule text and the stated facts; what does not meet the burden | 43 / 70 (0.61) |

- ✅ **No guidance text moves the share of right first answers.** All five conditions lie
  between 0.55 and 0.64, and with 28 to 70 samples the standard error of each is 0.06 to
  0.09. The texts do move single tasks, in both directions: g1, g3 and g4 turn three of the
  tasks that are wrong in every harness run to right in every sample (`4ffc62f6`,
  `cbcadc1b`, `e2ec2a0e`), and turn others to wrong (`0d94f1cb` in every sample; several
  tasks with gold Accepted under g3, which leans to Dismissed).
- 🔶 The four tasks with gold Accepted that are always dismissed stay dismissed under every
  text (0 of 40 samples). In each of them the case summary is short and the model asks for
  more than the summary shows (a formal finding the summary does not restate, a requirement
  the office did not rely on). One task with gold Dismissed (`0d94f1cb`) turns on a
  convention of the proceeding (the applicant no longer needs the waiver, so the appeal is
  dismissed as moot); a line for that would fit one known task and was not written.

**Full runs** (terminus-kira version, `AGENT=kirasrvc2`, `--ak solver_skill_path=...`, 28
tasks, one run each):

| configuration | run | right | macro-F1 | first answer right | right to wrong / wrong to right | cents per task (no cache / with cache) |
|---|---|---|---|---|---|---|
| v0.1 (§12.4) | `kirasrvc-uscis-run1` | 13 | 0.464 | 17 | 4 / 0 | 3.70 / 3.25 |
| v0.2 (§13.3) | `kirasrvc2-uscis-run1` | 16 | 0.562 | 16 | 1 / 1 | 4.01 / 3.44 |
| v0.2 + solver v7 (§13.4) | `kirasrvc2-s7-uscis-run1` | 9 | 0.337 | 14 | 7 / 1 | 4.49 / 3.83 |
| v0.2 + `solver_review_v1_tools` | `kirasrvc2-review1-uscis-run1` | 14 | 0.490 | 17 | 3 / 0 | 3.91 / 3.36 |
| v0.2 + `solver_review_v2_tools` | `kirasrvc2-review2-uscis-run1` | 17 | 0.603 | 19 | 3 / 1 | 4.30 / 3.72 |

- `solver_review_v1_tools`: solver v6 (tool calls) plus the g3 text as a section "When the
  case is a review of an earlier decision", and one paragraph in the report handling: in
  such a case a finding changes the value only if it quotes rule text or names a stated
  fact that the solver's steps did not use. Three right answers were still changed.
- `solver_review_v2_tools`: solver v6 (tool calls) plus the g4 text, and in the report
  handling: in a review of an earlier decision the verifier round corrects the file and
  leaves the value on the `Answer:` line. This takes the verifier round out of the answer
  for this subset, on the evidence above; the round still runs and still costs.

**Result.**

- ✅ **The target is not reached.** The best run of this cell is `kirasrvc2-review2-uscis-run1`
  with 17 of 28 right, macro-F1 0.603 (v0.1: 0.464; DAR paper: KIRA 0.72, Terminus-2 0.61,
  direct 0.48). No exception and no budget stop in either review run.
- 🔶 The solver did not keep to "the value stays": it changed four answers in the verifier
  round of the review v2 run (three right to wrong, one wrong to right). With the first
  answers the run would have 19 right. A rule in a skill does not hold the value; taking
  the verifier round out of the answer for certain would be a change to the harness (a
  switch that the solver cannot override), which was not made here.
- 🔶 **What the numbers support.** Seven full runs give first answers of 13 to 19 right, and
  no guidance text changes the share in the proxy. For 28 tasks at about 0.6 per task the
  standard deviation of a single run is about 2.6 tasks, about 0.09 in macro-F1: the 0.60
  of this cell, the 0.61 of the terminus-2 version (v0.1) and the paper's 0.72 for KIRA are
  one run each and lie within about one and a half such deviations of each other. The 0.603
  is the best of three configurations tried after v0.2, on the test tasks, so it is an
  optimistic estimate of what the configuration gives on a rerun.
- Not done, by decision: rerunning one configuration until a run reaches the target (that
  selects a sample, it does not improve the harness), and guidance written for a single
  known task.
- Open, for the owner: which number stands in the table for this cell (v0.1 0.464, v0.2
  0.562, or review v2 0.603 with a note that the cell was tuned on its test tasks), and
  whether a mean over several runs should replace single runs for this 28-task subset.

### 13.6 Two cells of the terminus-2 version: SARA binary and USCIS-AAO (2026-12-04, owner's instruction)

Owner, 2026-12-04: in the report table the terminus-2 version is below the paper's Terminus-2
on SARA binary (0.799 against 0.833) and level with it on USCIS-AAO (0.607 against 0.61, both
17 of 28). Both cells may be optimised on their own; the limit is that no skill or prompt
gives an answer ("只要不作弊（就是skill/prompt里面给答案啥的，就随便针对性优化）"). This
section records everything that was tried.

🔶 **Nothing in this section is held-out, and the SARA binary cell is no longer like for
like with the baseline.** SARA binary has 30 test tasks and no development set in the repo
(the five smoke tasks are among the 30). The reading rules below were written after reading
the wrong answers of five earlier runs next to the gold labels. They name no task, no
provision and no answer, and the gold labels never reach a prompt; but they state how this
benchmark words and labels its claims, which the paper's baselines are not told. A number
from this section in the table needs the same note as §13.5: tuned on the test tasks, with a
solver skill the other cells do not have (wording: owner).

#### SARA binary

**Where the errors are** (five runs of the harness on SARA binary: v0.1 and v0.2 on both
versions, and v0.2 with solver v7 on the terminus-kira version; 23 to 26 of 30 right):

- 21 tasks are right in all five runs, two are wrong in all five, seven change between runs.
- The verifier round is about neutral here: over the five runs 10 answers went from right to
  wrong and 11 from wrong to right. In the run of the table (`srvc-run1-binary`, 24 right) it
  was 3 and 1, with 26 first answers right.
- 🔶 The wrong answers, first answers and changed ones alike, come from how a claim is read,
  not from the law. Four patterns ((a), (c) and (d) on two tasks each, (b) on one): (a) the claim names one clause
  and the model answers for the outcome of the whole section (the named clause gives one
  amount, a sibling clause gives a lower one that prevails); (b) the persons of the claim
  are taken in exchanged roles; (c) the model or a verifier finding calls the claim false
  because the facts "do not establish" something the case does not mention (a joint return,
  a marriage); (d) a computed amount with cents is held against a claim in whole dollars
  ("the rule document has no rounding provision").

**Reading rules.** One section for the solver skill, "When the question is a claim to judge
true or false", five points:

1. the named provision is judged on its own text (its conditions, the amount or status it
   yields), not on the final outcome under the whole rule;
2. persons, year and amount are kept as the claim words them;
3. the case description is complete: what it does not mention did not happen;
4. amounts are whole dollars: a claim is true when the computed amount, rounded to the
   nearest dollar, equals it (the numeric tasks of the same benchmark state this in their
   instruction: "The answer is a whole number");
5. a provision of the form "X unless Y" applies when the facts are X and Y is not the case.

**First-answer proxy** (`tools/sara_binary_first_answer_proxy.py`, the proxy of §13.5 for
this subset: one call per sample, statute inline, no harness; texts and per-task answers in
`outputs/sara_binary_first_answer_proxy/`):

| condition | guidance | samples right | per 30 tasks (mean of per-task shares) |
|---|---|---|---|
| base | none | 57 / 70 (0.814) | 24.2 |
| c1 | points 1 to 4 | 56 / 63 (0.889) | 26.5 |
| c2 | points 1 to 5 | 55 / 60 (0.917) | 27.5 |

- ✅ The rules move first answers, unlike the guidance texts on USCIS-AAO (§13.5). Three
  tasks that base gets wrong in every sample are right in every sample under c2
  (`s68-a-2-pos`, `s152-c-2-neg`, `s3306-c-2-neg`), and `s63-f-3-pos` goes from one of two
  to two of two.
- 🔶 The size of the effect is not well measured: two to three samples per task, and the
  samples of one task are not independent. Base against c2 is 0.10 apart with a standard
  error near 0.06.
- c1 without point 5 turned `s3306-c-1-pos` from right to wrong in both samples (the model
  mixed "the exception applies" with "the service counts as employment"); point 5 was added
  for that form of provision and c2 has it right in one of two.
- Not addressed: `s2-a-2-b-neg` (0 of 6 samples, wrong in all five runs). Its label follows
  the opposite reading of an "unless" clause from the two section-3306 tasks; a line for it
  would fit one known task and contradict point 5. `s2-b-1-a-ii-pos` stays wrong in three
  of four samples under the rules.

**Full run** (terminus-2 version, 30 tasks, one run each; `AGENT=t2srvc2 SUBSET=binary
--ak solver_skill_path=.../tools/skills/solver_claim_v1/SKILL.md`):

| configuration | run | right | macro-F1 | first answer right | right to wrong / wrong to right | cents per task (no cache / with cache) |
|---|---|---|---|---|---|---|
| v0.1 (§10) | `srvc-run1-binary` | 24 | 0.799 | 26 | 3 / 1 | 3.68 / 3.04 |
| v0.2 (§13.3) | `srvc2-binary-run1` | 24 | 0.796 | 23 | 2 / 3 | 3.24 / 2.68 |
| v0.2 + `solver_claim_v1` | `srvc2-claim1-binary-run1` | 26 | 0.866 | 27 | 1 / 0 | 3.50 / 2.82 |

- `solver_claim_v1`: solver v6 plus the five points as a section before "Writing files", and
  one paragraph in the report handling: a finding that the facts do not establish what the
  complete description settles, that the rule document has no rounding provision, or that
  another clause governs the final outcome disputes the reading, not the application, and
  leaves the value.
- ✅ **26 of 30, macro-F1 0.866, against 0.833 for Terminus-2 in the DAR paper** (direct
  0.74, KIRA 0.829). No exception, no budget stop, most expensive task 11.3 cents without
  cache. This was the only full run of this configuration.
- The four wrong tasks: `s2-a-2-b-neg` and `s2-b-1-a-ii-pos` (see above), `s68-a-2-pos`
  (wrong first answer in the harness although right in the proxy), and `s3306-c-2-neg`, the
  one answer the verifier round changed from right to wrong.
- 🔶 **What the numbers support.** 26 of 30 is one run, and the terminus-kira version reached
  26 without the rules (v0.1, §11); earlier runs of the harness span 23 to 26. The evidence
  that the rules help is the proxy (24.2 to 27.5 per 30 on first answers) together with the
  27 right first answers of this run, the highest of the six runs; it is not the two tasks
  between 24 and 26. Against the paper's 0.833 the difference is one task.

#### USCIS-AAO

The configuration is the one of §13.5 carried to the terminus-2 version:
`tools/skills/solver_review_v2` is `solver_review_v2_tools` in the JSON-reply form (solver v6
plus the section on reviews of an earlier decision and "the value stays"). One full run,
`AGENT=t2srvc2 SUBSET=uscis --ak solver_skill_path=.../tools/skills/solver_review_v2/SKILL.md`.

| configuration | run | right | macro-F1 | first answer right | right to wrong / wrong to right | cents per task (no cache / with cache) |
|---|---|---|---|---|---|---|
| v0.1 (§12) | `srvc-uscis-run1` | 17 | 0.607 | 17 | 0 / 0 | 3.86 / 3.44 |
| v0.2 (§13.3) | `srvc2-uscis-run1` | 13 | 0.464 | 13 | 2 / 2 | 3.91 / 3.49 |
| v0.2 + `solver_review_v2` | `srvc2-review2-uscis-run1` | 17 | 0.607 | 18 | 2 / 1 | 4.20 / 3.69 |

- ✅ **17 of 28, macro-F1 0.607: the same count as v0.1 and as Terminus-2 in the DAR paper
  (0.61).** The cell stays level; it is not above the baseline. No exception, no budget stop.
- A first start of this run in parallel with the SARA binary run failed before any model
  call: docker could not create a network for 58 environments at once ("all predefined
  address pools have been fully subnetted"), all 28 trials ended with that error in nine
  seconds. That job folder is kept as `srvc2-review2-uscis-run1-docker-failed`; the run of
  the table is the first one that ran. On this machine two jobs cannot share a server when
  together they need more than about 30 environments.
- ✅ **The verifier round over all eight USCIS-AAO runs** (both versions, §12 to here; 223
  trials with a verifier round): 131 first answers right (0.59, 16.4 per 28), 21 answers
  changed from right to wrong and 6 from wrong to right, 116 right at the end (14.5 per 28).
  By what had failed in the report: reasoning rubric failed (alone or with a table rubric),
  14 right to wrong and 5 wrong to right; only table rubrics failed, 7 and 1; report passed,
  no change. The round costs about two tasks per run on this subset, and leaving out the
  reasoning rubric would remove about half of that, not all.
- 🔶 **What the numbers support.** First answers of the harness on USCIS-AAO average 16.4 of
  28 over eight runs (13 to 19), and no guidance text moved them in the proxy of §13.5. The
  paper's Terminus-2 has 17. A configuration in which the verifier round cannot change the
  value (a harness switch, not made, see §13.5) would be expected near 16, so a run above 17
  would be a draw of the run, not an effect of the configuration. No further run was made
  for this cell.
