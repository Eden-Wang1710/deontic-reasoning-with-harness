"""First-answer proxy on SARA binary (doc 11 §13.6): one chat completion per sample, no harness.

The statute is put inline in place of the pointer line of the task instruction, an optional
guidance text is appended, and the reply ends with `Answer: Entailment|Contradiction`. Used to screen
solver guidance cheaply before a full run. Appends one row per sample to <out dir>/<cond>.jsonl;
samples already there are skipped, failed calls are not written, so a rerun resumes.

    python3 tools/sara_binary_first_answer_proxy.py <cond> <guidance file or -> <samples per task> <workers> [out dir]

Needs the vLLM server of tools/serve_qwen35_35b.sh on port 9009.
"""
import json, sys, re, os, urllib.request, concurrent.futures as cf
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = R + "/harbor-deonticbench/datasets/deonticbench-direct"
cond, gfile, n, workers = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
out = os.path.join(sys.argv[5] if len(sys.argv) > 5 else ".", f"{cond}.jsonl")
guid = open(gfile).read().strip() if gfile != "-" else ""
done = set()
if os.path.exists(out):
    for l in open(out):
        x = json.loads(l); done.add((x["task"], x["k"]))
tasks = sorted(d for d in os.listdir(D) if "sara-binary" in d)
def one(job):
    t, k = job
    ins = open(f"{D}/{t}/instruction.md").read(); st = open(f"{D}/{t}/environment/statute.txt").read()
    ins = ins.replace("The relevant statute is available at `/app/statute.txt`.", "**Rule document (the relevant statute):**\n" + st)
    ins = ins.split("Write your final answer to")[0].strip()
    msg = ins + ("\n\n" + guid if guid else "") + "\n\nReason step by step, then end with one line in exactly this form: `Answer: Entailment` or `Answer: Contradiction`."
    body = json.dumps({"model": "qwen3.5-35b-a3b", "messages": [{"role": "user", "content": msg}], "temperature": 0.7, "max_tokens": 16384}).encode()
    req = urllib.request.Request("http://127.0.0.1:9009/v1/chat/completions", body, {"Content-Type": "application/json", "Authorization": "Bearer " + os.environ.get("HOSTED_VLLM_API_KEY", "token-abc123")})
    try:
        r = json.load(urllib.request.urlopen(req, timeout=3600))
        c = r["choices"][0]; txt = c["message"].get("content") or ""
        m = re.findall(r"Answer:\s*\**\s*(Entailment|Contradiction)", txt, re.I)
        return {"task": t.split("sara-binary-")[-1], "k": k, "answer": m[-1].capitalize() if m else None, "finish": c.get("finish_reason"), "out_tokens": r["usage"]["completion_tokens"], "tail": txt[-600:]}
    except Exception as e:
        return {"task": t.split("sara-binary-")[-1], "k": k, "error": repr(e)[:200]}
jobs = [(t, k) for k in range(n) for t in tasks if (t.split("sara-binary-")[-1], k) not in done]
with cf.ThreadPoolExecutor(workers) as ex, open(out, "a") as f:
    for x in ex.map(one, jobs):
        if "error" not in x:
            f.write(json.dumps(x) + "\n"); f.flush()
print(cond, "done", len(jobs))
