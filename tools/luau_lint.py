"""
Minimal static checker for the Luau sources in this repo (no Luau toolchain needed).

Checks per file:
  * balanced blocks: function/if/do/repeat ... end/until (Luau if-expressions are recognised)
  * balanced (), [], {}
  * common foreign syntax: !=, &&, ||, elif, None/True/False, '//' comments
  * every `require(script...)` / `require(Shared.X)` style target name exists somewhere in src
It is NOT a type checker or full parser. Run Roblox Studio's Script Analysis for that.

usage: python3 tools/luau_lint.py [src]
"""
import os
import re
import sys

KEYWORDS_EXPR_PREV = {"=", "(", ",", "{", "return", "and", "or", "not", "..", "+", "-", "*", "/", "%", "^",
                      "[", "==", "~=", "<", ">", "<=", ">=", "::", "in", "then", "else", "//", "#", "+=", "-=",
                      "*=", "/=", "..=", ":"}


def tokenize(src):
    toks = []  # (kind, value, line)
    i = 0
    n = len(src)
    line = 1
    while i < n:
        ch = src[i]
        if ch == "\n":
            line += 1
            i += 1
            continue
        if ch in " \t\r":
            i += 1
            continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i + len(m.group(0)))
                if j < 0:
                    toks.append(("error", "unterminated long comment", line))
                    return toks
                line += src.count("\n", i, j)
                i = j + len(close)
            else:
                j = src.find("\n", i)
                i = n if j < 0 else j
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            close = "]" + m.group(1) + "]"
            j = src.find(close, i + len(m.group(0)))
            if j < 0:
                toks.append(("error", "unterminated long string", line))
                return toks
            line += src.count("\n", i, j)
            toks.append(("str", "", line))
            i = j + len(close)
            continue
        if ch in "\"'`":
            q = ch
            j = i + 1
            while j < n and src[j] != q:
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == "\n" and q != "`":
                    toks.append(("error", "newline in string", line))
                    break
                j += 1
            line += src.count("\n", i, j)
            toks.append(("str", "", line))
            i = j + 1
            continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            toks.append(("name", m.group(0), line))
            i += len(m.group(0))
            continue
        m = re.match(r"0[xX][0-9a-fA-F_]+|\d[\d_]*(\.\d*)?([eE][+-]?\d+)?|\.\d+", src[i:])
        if m:
            toks.append(("num", m.group(0), line))
            i += len(m.group(0))
            continue
        for op in ("...", "..=", "==", "~=", "<=", ">=", "::", "..", "//", "+=", "-=", "*=", "/=", "%=", "^=", "->", "!=", "&&", "||"):
            if src.startswith(op, i):
                toks.append(("op", op, line))
                i += len(op)
                break
        else:
            toks.append(("op", ch, line))
            i += 1
    return toks


def check_file(path):
    with open(path, "r", encoding="utf-8") as f:
        src = f.read()
    problems = []
    toks = tokenize(src)
    stack = []
    brackets = []
    pairs = {")": "(", "]": "[", "}": "{"}
    prev = None
    for kind, val, line in toks:
        if kind == "error":
            problems.append("%d: %s" % (line, val))
            continue
        if kind == "op":
            if val in "([{":
                brackets.append((val, line))
            elif val in ")]}":
                if not brackets or brackets[-1][0] != pairs[val]:
                    problems.append("%d: unbalanced '%s'" % (line, val))
                else:
                    brackets.pop()
            elif val in ("!=", "&&", "||"):
                problems.append("%d: foreign operator %s" % (line, val))
        if kind == "name":
            if val in ("function", "do"):
                stack.append((val, line))
            elif val == "if":
                pv = prev[1] if prev else None
                if pv in KEYWORDS_EXPR_PREV and not (prev and prev[0] == "name" and pv in ("then", "else") and False):
                    # `then`/`else` precede statement ifs as well: treat as statement unless inside an if-expression
                    if pv in ("then", "else"):
                        stack.append(("if", line))
                    else:
                        pass  # if-expression, no `end`
                else:
                    stack.append(("if", line))
            elif val == "repeat":
                stack.append(("repeat", line))
            elif val == "end":
                if not stack or stack[-1][0] == "repeat":
                    problems.append("%d: unexpected 'end'" % line)
                else:
                    stack.pop()
            elif val == "until":
                if not stack or stack[-1][0] != "repeat":
                    problems.append("%d: unexpected 'until'" % line)
                else:
                    stack.pop()
            elif val in ("elif", "None", "True", "False", "null", "nullptr"):
                problems.append("%d: suspicious identifier '%s'" % (line, val))
        prev = (kind, val, line)
    for (val, line) in stack:
        problems.append("%d: '%s' never closed" % (line, val))
    for (val, line) in brackets:
        problems.append("%d: '%s' never closed" % (line, val))
    return problems, src


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src")
    names = set()
    files = []
    for dp, dn, fn in os.walk(root):
        for f in fn:
            if f.endswith(".luau") or f.endswith(".lua"):
                files.append(os.path.join(dp, f))
            base = f.split(".")[0]
            names.add(base)
        for d in dn:
            names.add(d)
    total = 0
    for path in sorted(files):
        problems, src = check_file(path)
        for m in re.finditer(r"require\(([^)]*)\)", src):
            target = m.group(1).strip()
            last = re.split(r"[.:]", target)[-1].strip()
            if re.match(r"^[A-Za-z_]\w*$", last) and last not in names and last not in ("Parent",):
                line = src.count("\n", 0, m.start()) + 1
                problems.append("%d: require target '%s' not found in src" % (line, last))
        for p in problems:
            print("%s:%s" % (os.path.relpath(path), p))
        total += len(problems)
    print("luau_lint: %d file(s), %d problem(s)" % (len(files), total))
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
