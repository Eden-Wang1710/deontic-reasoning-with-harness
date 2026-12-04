"""The BCP-harness v0.2 without its reader (ablation, claude_docs/13 §11): `--reader-mode none`.

Everything except the reader is the code of v0.1/v0.2: state table, verifier, completion
gate, numbered lines, and the rule that a search shows the text of a document once. What a
reader call produced is replaced by the document's own text, as in the baseline:

  search         the first --snippet-tokens (512) tokens of each of the 10 documents, as
                 numbered lines; a document returned again shows one line (its text was shown)
  read_document  the document from a line on, up to --doc-tokens (8,192) tokens, as numbered lines

No model call is made for a search or a read_document.
"""
from __future__ import annotations

from roles_v01 import Card, Roles, doc_title, numbered


class RolesNoReader(Roles):
    def search(self, qid: str, query: str, state: str) -> str:
        self.note_state(qid, state, "search")
        t = self.trial(qid)
        hits = self.retriever.search([query], self.args.k)[0]
        new = [d for d, _ in hits if d not in t.cards]
        parts = [f"Top {len(hits)} results for: {query}",
                 f"New: {len(new)} document(s). Shown earlier in this task: {len(hits) - len(new)}."]
        for n, (d, _) in enumerate(hits, 1):
            lines = self.lines(d) or []
            if d in new:
                end = self.window_end(lines, 1, self.args.snippet_tokens) if lines else 0
                with t.lock:
                    t.cards.setdefault(d, Card(docid=d, title=doc_title(lines), n_lines=len(lines), read_to=end))
                parts.append(f"[{n}] docid {d} | {doc_title(lines)} | lines 1-{end} of {len(lines)}\n"
                             + "\n".join("  " + row for row in numbered(lines, 1, end).split("\n")))
            else:
                c = t.cards[d]
                parts.append(f"[{n}] docid {d} | {c.title} | shown earlier: lines 1-{c.read_to} of {c.n_lines}")
        if len(new) < len(hits):
            parts.append("Where no text is shown, it was shown before: read_document <docid> shows it.")
        self.log({"op": "search", "qid": qid, "query": query, "docids": [d for d, _ in hits],
                  "scores": [round(s, 4) for _, s in hits], "new": new})
        return "\n".join(parts)

    def read(self, qid: str, docid: str, what: str, from_line: int, state: str) -> str:
        self.note_state(qid, state, "read")
        docid = docid.strip().strip("[]")
        lines = self.lines(docid)
        if lines is None:
            self.log({"op": "read", "qid": qid, "docid": docid, "found": False})
            return f"read_document: no document with docid {docid!r}."
        start = max(1, from_line)
        if start > len(lines):
            return f"read_document: document {docid} has {len(lines)} lines."
        end = self.window_end(lines, start, self.args.doc_tokens)
        self.log({"op": "read", "qid": qid, "docid": docid, "found": True, "from_line": start, "to_line": end,
                  "n_lines": len(lines)})
        tail = f"\n(lines {end + 1}-{len(lines)} not shown: read_document {docid} {end + 1})" if end < len(lines) else ""
        return f"docid {docid} | {doc_title(lines)} | lines {start}-{end} of {len(lines)}\n{numbered(lines, start, end)}{tail}"
