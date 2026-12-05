#!/usr/bin/env python3
"""What the verifier's one round did to the answers of a DAR job of the harness (doc 14 §3.2).

The answer file the verifier saw is logged whole in agent/rubric_verifier/summary.json
(rounds[0].answer). It is graded here by the rule of the task's own tests/test.sh (last
`Answer:` line, blanks removed; decimals cut when the expected label is an integer, else
compared without case) against tests/expected_label.txt, and set against the trial's reward.
Two tables per job, as bcp/analysis/verifier_matrix.py gives for BrowseComp-Plus:
  report of the verifier (passed / not passed)  x  the verified answer was right / wrong
  the verified answer was right / wrong         x  the final answer is right / wrong

Offline; no model call. Gold labels are read for grading only.

    python3 tools/srvc_verifier_matrix.py <job dir> [<job dir> ...] [--json OUT]
"""
import argparse, collections, glob, json, os, re

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = R + "/harbor-deonticbench/datasets/deonticbench-direct"


def value(text):
    """The answer value as tests/test.sh reads it from an answer file."""
    ls = [l for l in (text or "").splitlines() if re.match(r"answer:", l, re.I)]
    return re.sub(r"\s", "", re.sub(r"^answer:\s*", "", ls[-1], flags=re.I)) if ls else ""


def right(val, exp):
    if re.fullmatch(r"-?[0-9]+", exp):
        return re.sub(r"\..*", "", val) == exp
    return val.lower() == exp.lower()


def matrix(job):
    rows = []
    for d in sorted(glob.glob(job + "/*__*")):
        r = json.load(open(d + "/result.json"))
        exp = re.sub(r"\s", "", open(f"{D}/{r['task_name']}/tests/expected_label.txt").read())
        rew = ((r.get("verifier_result") or {}).get("rewards") or {}).get("reward")
        row = dict(task=r["task_name"].split("deonticbench-direct-")[-1], expected=exp,
                   final_right=rew == 1.0, exception=bool(r.get("exception_info")), round=False)
        try:
            s = json.load(open(d + "/agent/rubric_verifier/summary.json"))
        except Exception:
            s = {}
        rd = (s.get("rounds") or [None])[0]
        if rd:
            v, f = value(rd["answer"]), value(s.get("final_answer"))
            row.update(round=True, verified=v, final=f, verified_right=right(v, exp),
                       passed=bool(rd["passed"]), value_changed=v != f,
                       file_changed=s.get("verified_hash") != s.get("final_answer_hash"),
                       failed=[c["check"] for c in rd["checks"] if c["status"] != "PASS"],
                       graded_as_reward=right(f, exp) == row["final_right"])
        rows.append(row)
    v = [x for x in rows if x["round"]]
    n = lambda vr, fr: sum(x["verified_right"] == vr and x["final_right"] == fr for x in v)  # noqa: E731
    p = lambda ps, vr: sum(x["passed"] == ps and x["verified_right"] == vr for x in v)  # noqa: E731
    c = collections.OrderedDict(
        trials=len(rows), with_round=len(v), exceptions=sum(x["exception"] for x in rows),
        verified_right=sum(x["verified_right"] for x in v), final_right=sum(x["final_right"] for x in rows),
        right_right=n(True, True), right_wrong=n(True, False), wrong_right=n(False, True), wrong_wrong=n(False, False),
        right_right_file_changed=sum(x["verified_right"] and x["final_right"] and x["file_changed"] for x in v),
        wrong_wrong_value_changed=sum(not x["verified_right"] and not x["final_right"] and x["value_changed"] for x in v),
        net=n(False, True) - n(True, False),
        passed_right=p(True, True), passed_wrong=p(True, False), not_passed_right=p(False, True), not_passed_wrong=p(False, False),
        passed_then_value_changed=sum(x["passed"] and x["value_changed"] for x in v),
        not_passed_right_kept=sum(not x["passed"] and x["verified_right"] and x["final_right"] for x in v),
        not_passed_wrong_repaired=sum(not x["passed"] and not x["verified_right"] and x["final_right"] for x in v),
        regraded_unlike_reward=sum(not x["graded_as_reward"] for x in v))
    for k in sorted({k for x in v for k in x["failed"]}):
        c["failed_" + k] = [sum(k in x["failed"] and x["verified_right"] for x in v),
                            sum(k in x["failed"] and not x["verified_right"] for x in v)]
    return dict(job=os.path.basename(job.rstrip("/")), counts=c, trials=rows)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("jobs", nargs="+")
    ap.add_argument("--json")
    a = ap.parse_args()
    out = [matrix(j) for j in a.jobs]
    w = max(len(k) for o in out for k in o["counts"])
    print(" " * w, *(o["job"][-24:].rjust(24) for o in out))
    for k in out[0]["counts"]:
        print(k.ljust(w), *(str(o["counts"].get(k, "")).rjust(24) for o in out))
    if a.json:
        json.dump(out, open(a.json, "w"), indent=1)
