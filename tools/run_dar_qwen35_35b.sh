#!/usr/bin/env bash
# Run the DAR harness (harbor-deonticbench) against the local vLLM server started by
# tools/serve_qwen35_35b.sh. Run from the repo root.
#
#   tools/run_dar_qwen35_35b.sh <framing> [extra harbor args...]
#   framing: direct | zeroshot | fewshot
#
# AGENT (default "t2") selects the harness:
#   t2   = Harbor's built-in terminus-2 (DAR main line), jobs under jobs/<model>/<framing>/
#   t2fix = terminus-2 with a truthful output-truncation marker (tools/dar_terminus2_local.py;
#          same 10,000-byte limit, but the "N interior bytes omitted" count is no longer
#          overwritten by a second truncation pass; decision 2026-10-16 in claude_docs/04 §8),
#          jobs under jobs/<model>/t2fix-<framing>/.
#   kira = meta-harness baseline_kira (terminus-2 subclass with native tool calling, the agent
#          behind the paper's KIRA numbers) via tools/dar_kira_local.py, which only normalises
#          the shape of the `commands` tool argument; jobs under jobs/<model>/kira-<framing>/.
#          Needs the vLLM server started with tool calling enabled (tools/serve_qwen35_35b.sh
#          does this). baseline_kira calls litellm directly and ignores llm_kwargs, so the api key
#          goes through HOSTED_VLLM_API_KEY instead.
#   t2verify = t2fix plus a rubric-based verifier sub-agent consulted at every completion claim
#          (tools/dar_terminus2_verifier.py + tools/skills/rubric_verifier/SKILL.md; design in
#          claude_docs/08_solver_verifier_harness.md), jobs under jobs/<model>/t2verify-<framing>/.
#          Tunables via --ak: max_verify_rounds=3 verifier_max_steps=8 include_reasoning=false.
#   t2verify2 = run-2 configuration of the same agent (claude_docs/08 §8): solver writes a
#          three-section answer file (derivation_record=true, tools/templates/), no confidence
#          field (report_confidence=false), verifier gets a trajectory index and reads the full
#          trajectory from a file in the container (packet_mode=index), skill v2
#          (tools/skills/rubric_verifier_v2/SKILL.md). Jobs under the same t2verify-<framing>/.
#   t2verify3 = run-3 configuration (claude_docs/08 §9): answer file lists section numbers only
#          (tools/templates/terminus-json-plain-derivation-v2.txt), skill v3 with a fixed
#          four-step plan (verifier_max_steps=4), N_CONCURRENT defaults to 2.
#   t2rv = reader-verifier harness (claude_docs/09_reader_verifier_harness.md): the run-3 solver
#          calls a reader sub-agent (tools/skills/reader_v1/SKILL.md; returns verbatim rule-file
#          lines chosen by line range) and the verifier (skill v4) through a "subagent" field in
#          its JSON response; task_complete is accepted only for an answer file the verifier has
#          seen (tools/dar_terminus2_multiagent.py). Jobs under jobs/<model>/t2rv-<framing>/.
#          Solver prompt = templates/terminus-json-multiagent-v2.txt + skills/solver_v2/SKILL.md
#          (v1 of both = rv-smoke1 only; --ak solver_skill_path=... derivation_template=... to swap).
#          Tunables via --ak: reader_max_steps=3 reader_max_chars=16000 max_unverified_claims=2
#          verifier_max_steps=4 verifier_max_tokens=<none> (rv-run1-numeric: 3 and 6000).
#          Output-token limits per sub-agent run (since 2026-11-11, claude_docs/09 §10.12; at
#          the limit the model call is sent again without thinking, once):
#          reader_max_output_tokens=8000 reader_thinking=true reader_fallback=true
#          verifier_max_output_tokens=12000 verifier_thinking=true verifier_fallback=true
#          (none = no limit). The wall-clock limits of 2026-11-10 (§10.9) are off; they were
#          --ak reader_timeout_sec=180 --ak verifier_timeout_sec=300, used by rvc-run1-numeric.
#   t2rvc = reader-verifier-compactor harness (claude_docs/09 §10): t2rv plus a compactor
#          sub-agent ("subagent": {"name": "compactor"}, tools/skills/compactor_v1/SKILL.md) that
#          selects rule-file line ranges and solver steps; the harness then rebuilds the solver's
#          context as task + one state page (tools/dar_terminus2_compactor.py). Solver prompt =
#          templates/terminus-json-multiagent-v3.txt + skills/solver_v3/SKILL.md. Verifier:
#          verifier_max_steps=3, the t2rv limits. Jobs under
#          jobs/<model>/t2rvc-<framing>/.
#          Tunables via --ak: compact_after_report=hint|auto|off compactor_max_chars=14000
#          compactor_min_tokens=8000 compactor_hint_tokens=16000 compactor_force_tokens=30000
#          max_compactions=3 compactor_max_steps=1 compactor_keep_steps=4
#          compactor_max_output_tokens=4000 compactor_thinking=true compactor_fallback=true
#          (compactor_timeout_sec=180 until 2026-11-10, now off).
#   t2sc = solver-checks harness (claude_docs/10_solver_checks_harness.md): no compactor; the
#          rule document is in the solver's first message when it has at most
#          rule_inline_max_chars characters (otherwise the reader is used), and the verifier is
#          a list of skill-defined checks, each an independent sub-agent call with the task and
#          the rule document first in its prompt (tools/dar_terminus2_checks.py). Solver prompt
#          = templates/terminus-json-multiagent-v4.txt + skills/solver_v4/SKILL.md; checks =
#          skills/check_<name>_v1/SKILL.md with the shared skills/check_report_v1/FORMAT.md.
#          Jobs under jobs/<model>/t2sc-<framing>/.
#          Tunables via --ak: checks=section_table,fact_table,grounded_reasoning (add "process"
#          for the optional process check) rule_inline_max_chars=60000 check_max_steps=1
#          check_max_steps_file=6 check_max_output_tokens=8000 check_thinking=true
#          check_fallback=true max_verify_rounds=3 max_unverified_claims=2
#          answer_headings="## Sections,## Facts,## Reasoning,## Answer" max_format_rejections=2.
#   t2srvc = solver-reader-verifier-compaction harness v0.1
#          (claude_docs/11_srvc_harness_design.md, tools/dar_terminus2_srvc.py): the rule
#          document is not in the solver's first message; the reader surveys it before the
#          first step and answers later queries as a branch of the solver's conversation;
#          compaction is a branch too (32K window, or called by the solver); the verifier is
#          independent, runs one round of the rubric table; files are written through the
#          "write_file" field; the budget is counted at the with-cache price. Solver prompt =
#          templates/terminus-json-multiagent-v5.txt + skills/solver_v5/SKILL.md; reader =
#          skills/reader_v2; compaction = skills/compaction_v1; rubrics =
#          skills/rubric_<name>_v1 with skills/rubric_report_v3/FORMAT.md.
#          Jobs under jobs/<model>/t2srvc-<framing>/.
#          Tunables via --ak: rubrics=rubric_section_table_v1,rubric_fact_table_v1,rubric_grounded_reasoning_v1
#          rubric_max_output_tokens=8000 solver_rule_inline_max_chars=0 reader_survey=true
#          reader_survey_max_chars=20000 reader_inline_max_chars=60000 reader_direct_ranges=true
#          context_window=32000 compaction_keep_turns=2 compaction_min_tokens=16000
#          compaction_max_output_tokens=2000 compaction_min_saving=0.2 keep_thinking=true
#          max_verify_rounds=1 max_unverified_claims=2 cost_budget_basis=cache.
#   kirasrvc = the same harness on KIRA's loop (tools/dar_kira_srvc.py): the solver replies
#          with native tool calls (execute_commands, task_complete, write_file, reader,
#          verifier, compaction) instead of one JSON object; reader and compaction branches
#          are sent with the same tool definitions and tool_choice="none" so that the
#          solver's prefix is still a cache read. Solver prompt =
#          templates/terminus-kira-srvc.txt + skills/solver_v5_tools/SKILL.md; the other
#          skills and all --ak tunables are those of t2srvc.
#          Jobs under jobs/<model>/kirasrvc-<framing>/.
#   t2srvc2 / kirasrvc2 = the two versions of the harness at v0.2 (claude_docs/11 §13): the
#          code path of v0.1 with report format rubric_report_v4 (a finding names what it
#          rests on, stated text or silence, and whether it affects the answer) and solver
#          skill solver_v6 / solver_v6_tools (the answer value changes only on a finding
#          that holds and rests on stated text). Jobs under jobs/<model>/<agent>-<framing>/.
#
# Examples:
#   tools/run_dar_qwen35_35b.sh direct --n-tasks 2 --job-name smoke   # smoke test
#   AGENT=kira tools/run_dar_qwen35_35b.sh direct                       # baseline_kira harness
#   AGENT=t2fix tools/run_dar_qwen35_35b.sh direct                      # terminus-2, truthful marker
#   AGENT=t2verify tools/run_dar_qwen35_35b.sh direct                   # t2fix + rubric verifier
#   AGENT=t2rv tools/run_dar_qwen35_35b.sh direct                        # reader-verifier harness
#   AGENT=t2rvc SUBSET=numeric tools/run_dar_qwen35_35b.sh direct        # + compactor
#   AGENT=t2sc SUBSET=binary tools/run_dar_qwen35_35b.sh direct          # solver-checks harness
#   AGENT=t2srvc SUBSET=numeric tools/run_dar_qwen35_35b.sh direct      # SRVC harness v0.1
#   AGENT=kirasrvc SUBSET=numeric tools/run_dar_qwen35_35b.sh direct    # SRVC harness on KIRA's loop
#   tools/run_dar_qwen35_35b.sh direct                                  # SARA numeric + binary (65 tasks)
#   SUBSET=all tools/run_dar_qwen35_35b.sh direct                       # all 173 tasks
#
# SUBSET (default "sara") selects subdomains by task-name glob:
#   sara = sara-numeric + sara-binary (decision 2026-10-15: only SARA for now), numeric / binary =
#   one SARA subdomain (smoke tests), airline = the 80 Airline tasks, uscis = the 28 USCIS-AAO
#   tasks, all = no filter
#
# MODEL (default qwen3.5-35b-a3b) is the served model name (SERVED_NAME of
#   serve_qwen35_35b.sh); jobs go under jobs/$MODEL/. Example for another local model:
#   MODEL=qwen3.8-27b AGENT=t2sc SUBSET=numeric tools/run_dar_qwen35_35b.sh direct
#
# Settings (decided 2026-10-15, see claude_docs/04 decision log):
#   agent terminus-2, 4 concurrent trials,
#   64k context split as 49,152 input + 16,384 output tokens per turn.
#
# Stopping (decided 2026-11-11, claude_docs/04 decision log and claude_docs/09 §10.12): no
# wall-clock limit decides a result; the second metric is inference cost
# (tools/inference_cost.py, price card in tools/pricing/).
#   COST_BUDGET_USD (default 0.15): a trial stops before its next solver step once its model
#       calls cost this much at the no-cache price; the answer file is graded as it is.
#       Applies to t2fix, t2verify*, t2rv, t2rvc (tools/dar_cost_ledger.py); "none" = no budget.
#   MAX_TOKENS (default 16384): output-token cap of every model call, the per-turn limit above,
#       now sent with each request. Until 2026-11-11 it was only the server's default
#       (serve_qwen35_35b.sh, max_new_tokens), and the bound that fired first was the 600 s
#       request timeout of litellm: at 17-25 output tokens/s that is 10k-15k tokens.
#   REQUEST_TIMEOUT (default 7200 s) and AGENT_TIMEOUT_MULT (default 24, i.e. 600 s x 24 = 4 h
#       per trial) are safety nets against a hung server. A trial that reaches one is an
#       infrastructure failure and is run again, not scored.
#   Runs before 2026-11-11 used agent timeout 600 s x 3, litellm's 600 s request timeout,
#   no output cap and no budget.
set -euo pipefail

FRAMING="${1:?framing: direct | zeroshot | fewshot}"; shift || true
SUBSET="${SUBSET:-sara}"
case "$SUBSET" in
  sara) INCLUDE="--include-task-name '*-sara-numeric-*' --include-task-name '*-sara-binary-*'" ;;
  numeric) INCLUDE="--include-task-name '*-sara-numeric-*'" ;;
  binary)  INCLUDE="--include-task-name '*-sara-binary-*'" ;;
  airline) INCLUDE="--include-task-name '*-airline-*'" ;;
  uscis)   INCLUDE="--include-task-name '*-uscis-aao-*'" ;;
  all)  INCLUDE="" ;;
  *) echo "unknown SUBSET=$SUBSET (sara|numeric|binary|airline|uscis|all)" >&2; exit 1 ;;
esac
MODEL_INFO='{"max_input_tokens": 49152, "max_output_tokens": 16384, "max_tokens": 65536, "input_cost_per_token": 0.0, "output_cost_per_token": 0.0}'
COST_BUDGET_USD="${COST_BUDGET_USD:-0.15}"
MAX_TOKENS="${MAX_TOKENS:-16384}"
REQUEST_TIMEOUT="${REQUEST_TIMEOUT:-7200}"
AGENT_TIMEOUT_MULT="${AGENT_TIMEOUT_MULT:-24}"
BUDGET_ARGS="--ak cost_budget_usd=$COST_BUDGET_USD"   # agents built on tools/dar_cost_ledger.py
MODEL="${MODEL:-qwen3.5-35b-a3b}"   # served model name; also the directory under jobs/
AGENT="${AGENT:-t2}"
case "$AGENT" in
  t2)   AGENT_ARGS="--agent terminus-2"; JOBS="jobs/$MODEL/$FRAMING"; BUDGET_ARGS="" ;;
  t2fix) AGENT_ARGS="--agent-import-path dar_terminus2_local:Terminus2TruthfulMarker"
        JOBS="jobs/$MODEL/t2fix-$FRAMING"
        TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2verify) AGENT_ARGS="--agent-import-path dar_terminus2_verifier:Terminus2RubricVerifier"
        JOBS="jobs/$MODEL/t2verify-$FRAMING"
        TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2verify2) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_verifier:Terminus2RubricVerifier \
          --ak derivation_record=true --ak report_confidence=false --ak packet_mode=index \
          --ak skill_path=$TOOLS_DIR/skills/rubric_verifier_v2/SKILL.md"
        JOBS="jobs/$MODEL/t2verify-direct"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2verify3) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_verifier:Terminus2RubricVerifier \
          --ak derivation_record=true --ak report_confidence=false --ak packet_mode=index \
          --ak derivation_template=$TOOLS_DIR/templates/terminus-json-plain-derivation-v2.txt \
          --ak skill_path=$TOOLS_DIR/skills/rubric_verifier_v3/SKILL.md --ak verifier_max_steps=4"
        JOBS="jobs/$MODEL/t2verify-direct"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2rv) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_multiagent:Terminus2ReaderVerifier"
        JOBS="jobs/$MODEL/t2rv-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2rvc) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_compactor:Terminus2ReaderVerifierCompactor \
          --ak verifier_max_steps=3"
        JOBS="jobs/$MODEL/t2rvc-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2sc) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_checks:Terminus2SolverChecks"
        JOBS="jobs/$MODEL/t2sc-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2srvc) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        AGENT_ARGS="--agent-import-path dar_terminus2_srvc:Terminus2SRVC"
        JOBS="jobs/$MODEL/t2srvc-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  kirasrvc) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"   # the SRVC harness on KIRA's loop (tool calls)
        AGENT_ARGS="--agent-import-path dar_kira_srvc:KiraSRVC"
        JOBS="jobs/$MODEL/kirasrvc-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR:meta-harness/reference_examples/terminal_bench_2${PYTHONPATH:+:$PYTHONPATH}" ;;
  t2srvc2) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"   # SRVC harness v0.2 (report format v4, solver v6)
        AGENT_ARGS="--agent-import-path dar_terminus2_srvc:Terminus2SRVCv02"
        JOBS="jobs/$MODEL/t2srvc2-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR${PYTHONPATH:+:$PYTHONPATH}" ;;
  kirasrvc2) TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"   # SRVC harness v0.2 on KIRA's loop
        AGENT_ARGS="--agent-import-path dar_kira_srvc:KiraSRVCv02"
        JOBS="jobs/$MODEL/kirasrvc2-$FRAMING"
        N_CONCURRENT="${N_CONCURRENT:-2}"
        export PYTHONPATH="$TOOLS_DIR:meta-harness/reference_examples/terminal_bench_2${PYTHONPATH:+:$PYTHONPATH}" ;;
  kira) AGENT_ARGS="--agent-import-path dar_kira_local:AgentHarness"   # tools/dar_kira_local.py wraps agents.baseline_kira
        JOBS="jobs/$MODEL/kira-$FRAMING"
        TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
        export PYTHONPATH="$TOOLS_DIR:meta-harness/reference_examples/terminal_bench_2${PYTHONPATH:+:$PYTHONPATH}"
        BUDGET_ARGS=""
        export HOSTED_VLLM_API_KEY=token-abc123 ;;
  *) echo "unknown AGENT=$AGENT (t2|t2fix|t2verify|t2verify2|t2verify3|t2rv|t2rvc|t2sc|t2srvc|kirasrvc|t2srvc2|kirasrvc2|kira)" >&2; exit 1 ;;
esac
N_CONCURRENT="${N_CONCURRENT:-4}"

cd "$(dirname "$0")/../harbor-deonticbench"
exec sg docker -c "$HOME/.local/bin/uv run harbor run \
  --path datasets/deonticbench-$FRAMING \
  $AGENT_ARGS $BUDGET_ARGS \
  --model hosted_vllm/$MODEL \
  --ak api_base=http://172.17.0.1:9009/v1 \
  --ak llm_kwargs='{\"api_key\": \"token-abc123\", \"timeout\": $REQUEST_TIMEOUT}' \
  --ak llm_call_kwargs='{\"max_tokens\": $MAX_TOKENS}' \
  --ak model_info='$MODEL_INFO' \
  --n-concurrent $N_CONCURRENT \
  --agent-timeout-multiplier $AGENT_TIMEOUT_MULT \
  --jobs-dir $JOBS \
  $INCLUDE \
  $*"
