#!/usr/bin/env python3
"""What the verifier's round did to the answers of a BCP-harness job (claude_docs/13 §11).

The verifier sees one answer file per trial (one round). The tools log holds the sha1 of that
file, not its text. This script finds the text again in the trial's own records (the solver's
commands and their outputs in agent/trajectory*.json and agent/context_snapshots/), accepting
a candidate only when its sha1 equals the logged one, so a recovered answer is exact. An
answer that differs from the final answer file is graded by the judge (bcp/judge.py: the same
template, model and temperature as the run's own grading); an identical one takes the final
file's grade. Two tables per job:
  verdict of the verifier (ACCEPT / REVISE)  x  the verified answer was correct / wrong
  the verified answer was correct / wrong    x  the final answer is correct / wrong

Needs the judge server for the answers that changed (bcp/servers.sh judge-start).
The judge's replies are plain text and go to <data>/analysis/; --json gets ids and counts.

  python3 -I bcp/analysis/verifier_matrix.py bcpsrvc-dev50 bcpsrvc2-dev50 [--json OUT]
"""
import argparse, collections, hashlib, json, re, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from judge import GRADER_TEMPLATE, chat, parse_judge  # noqa: E402

DATA = Path.home() / "data/browsecomp-plus"
sha = lambda s: hashlib.sha1(s.encode()).hexdigest()[:10]  # noqa: E731


def strings(o):
    if isinstance(o, str):
        yield o
    elif isinstance(o, dict):
        for v in o.values():
            yield from strings(v)
    elif isinstance(o, list):
        for v in o:
            yield from strings(v)


def candidates(trial: Path) -> dict:
    """sha -> text, for every text of the trial's records that can be an answer file."""
    out = set()
    files = [trial / "agent/trajectory.json", trial / "agent/trajectory.ctx.json"]
    files += sorted((trial / "agent/context_snapshots").glob("*.json"))
    for f in files:
        try:
            o = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for s in strings(o):
            if "answer" not in s and "Explanation" not in s:
                continue
            out.add(s)
            for m in re.finditer(r'"command":\s*"((?:[^"\\]|\\.)*)"', s):
                try:
                    out.add(json.loads('"' + m.group(1) + '"'))
                except ValueError:
                    pass
    more = set()
    for s in out:
        for m in re.finditer(r"<<-?\s*['\"]?(\w+)['\"]?\n(.*?)\n\1", s, re.S):   # a here-document
            more.update((m.group(2) + "\n", m.group(2)))
        i = s.find("Explanation:")                                               # the output of cat
        if i >= 0:
            more.update((s[i:], s[i:] + "\n", s[i:].rstrip() + "\n"))
    return {sha(x): x for x in out | more}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("jobs", nargs="+")
    ap.add_argument("--api-base", default="http://127.0.0.1:9009/v1")
    ap.add_argument("--model", default="qwen3.5-35b-a3b")
    ap.add_argument("--json")
    a = ap.parse_args()
    truth = {}
    for line in open(DATA / "prepared/queries.jsonl", encoding="utf-8"):
        x = json.loads(line); truth[str(x["query_id"])] = x

    out, plain = {}, []
    for job in a.jobs:
        score = {str(r["qid"]): r for r in json.loads((DATA / "jobs" / job / "judge/scores.json").read_text())["rows"]}
        report = {str(r["qid"]): r for r in json.loads((DATA / "jobs" / job / "report.json").read_text())["rows"]}
        rounds = {}
        for line in open(DATA / "jobs" / f"{job}.tools.jsonl", encoding="utf-8"):
            if '"op": "verify"' in line:
                r = json.loads(line)
                if not r.get("stored"):
                    rounds.setdefault(str(r["qid"]), r)
        rows = []
        for q, r in sorted(rounds.items(), key=lambda kv: int(kv[0])):
            trial = next((DATA / "jobs" / job).glob(f"bcp-q{q}__*"))
            fin = trial / "verifier/answer.md"
            final = fin.read_text(encoding="utf-8", errors="replace") if fin.exists() else ""
            row = dict(qid=q, verdict=r.get("verdict") or "NONE", end=report[q]["end"],
                       final_correct=bool(score[q]["correct"]), changed=sha(final) != r["answer_sha"])
            if row["changed"]:
                row["_text"] = candidates(trial).get(r["answer_sha"])
                row["recovered"] = row["_text"] is not None
            rows.append(row)

        def grade(row):
            if not row["changed"]:
                row["verified_correct"] = row["final_correct"]
            elif row["recovered"]:
                t = truth[row["qid"]]
                prompt = GRADER_TEMPLATE.format(question=t["query"], response=row["_text"].strip(), correct_answer=t["answer"])
                reply, parsed = "", {"correct": None}
                for thinking in (True, False):
                    try:
                        reply = chat(a.api_base, "token-abc123", a.model, prompt, 8192, thinking)
                    except Exception as exc:  # noqa: BLE001
                        reply = f"[judge call failed: {exc}]"
                    parsed = parse_judge(reply)
                    if parsed["correct"] is not None:
                        break
                row["verified_correct"] = parsed["correct"]
                plain.append(dict(job=job, qid=row["qid"], response=row["_text"], judge_reply=reply))
            else:
                row["verified_correct"] = None
            row.pop("_text", None)
            return row

        with ThreadPoolExecutor(8) as ex:
            rows = list(ex.map(grade, rows))
        name = lambda b: "unknown" if b is None else ("correct" if b else "wrong")  # noqa: E731
        by_verdict = collections.Counter(f"{r['verdict']} / verified answer {name(r['verified_correct'])}" for r in rows)
        change = collections.Counter(f"verified {name(r['verified_correct'])} -> final {name(r['final_correct'])}"
                                     + (" (answer changed)" if r["changed"] else " (answer kept)") for r in rows)
        by_end = collections.Counter(f"{r['verdict']} / {r['end']} / final {name(r['final_correct'])}" for r in rows)
        out[job] = dict(trials=len(report), verified=len(rows), verdict_by_verified_answer=dict(sorted(by_verdict.items())),
                        verified_to_final=dict(sorted(change.items())), verdict_end_final=dict(sorted(by_end.items())), rows=rows)
    (DATA / "analysis").mkdir(exist_ok=True)
    with open(DATA / "analysis/verifier_matrix_judgments.jsonl", "w", encoding="utf-8") as fh:
        for p in plain:
            fh.write(json.dumps(p, ensure_ascii=False) + "\n")
    print(json.dumps({j: {k: v for k, v in x.items() if k != "rows"} for j, x in out.items()}, indent=1))
    if a.json:
        Path(a.json).write_text(json.dumps(out, indent=1) + "\n")


if __name__ == "__main__":
    main()
