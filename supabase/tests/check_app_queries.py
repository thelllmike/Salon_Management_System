#!/usr/bin/env python3
"""Checks every Supabase call in the Flutter app against the real database.

For each  db.from('table')...  chain it verifies that:
  * the table exists,
  * every selected column exists, and every embedded relation resolves to
    exactly one foreign key (as PostgREST requires; ambiguity is an error),
  * every column used in filters / order exists,
  * every key in insert / update / upsert maps is a real column.
For each rpc('fn', {...}) it verifies the function and its parameter names.

Usage: python3 check_app_queries.py <path-to-app/lib> "<psql connection args>"
"""
import json
import re
import subprocess
import sys
from pathlib import Path

LIB = Path(sys.argv[1])
PSQL = sys.argv[2].split()


def sql(q):
    out = subprocess.run(PSQL + ["-At", "-c", q], capture_output=True, text=True, check=True).stdout.strip()
    return json.loads(out) if out else None


cols = {}
for r in sql("""select json_agg(json_build_array(table_name, column_name)) from information_schema.columns
               where table_schema='public'"""):
    cols.setdefault(r[0], set()).add(r[1])

fks = sql("""select json_agg(json_build_array(c.conrelid::regclass::text, a.attname, c.confrelid::regclass::text))
             from pg_constraint c join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
             where c.contype='f' and c.connamespace='public'::regnamespace""")
fks = [(t.replace('public.', ''), col, ref.replace('public.', '')) for t, col, ref in fks]

funcs = {}
for name, args in sql("""select json_agg(json_build_array(p.proname, coalesce(p.proargnames, '{}')))
                         from pg_proc p where p.pronamespace='public'::regnamespace and p.proname like 'cp\\_%'"""):
    funcs[name] = set(args)

errors = []


def relation(base, name):
    """PostgREST-style embed resolution. Returns the target table or reports an error."""
    if name not in cols:
        return None, f"embed '{name}' is not a table"
    paths = [f for f in fks if f[0] == base and f[2] == name] + [f for f in fks if f[0] == name and f[2] == base]
    if len(paths) == 0:
        return None, f"no relationship between '{base}' and '{name}'"
    if len(paths) > 1:
        return None, f"ambiguous relationship between '{base}' and '{name}': {paths}"
    return name, None


def split_top(s):
    parts, depth, cur = [], 0, ''
    for ch in s:
        if ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur)
            cur = ''
        else:
            cur += ch
    if cur:
        parts.append(cur)
    return [p.strip() for p in parts if p.strip()]


def check_select(table, sel, where):
    for part in split_top(sel):
        if '(' in part:
            name, inner = part.split('(', 1)
            inner = inner[:-1]
            name = name.split('!')[0].split(':')[-1].strip()
            target, err = relation(table, name)
            if err:
                errors.append(f"{where}: {err}")
                continue
            check_select(target, inner, where)
        else:
            c = part.split(':')[-1].split('::')[0].strip()
            if c != '*' and c not in cols.get(table, ()):
                errors.append(f"{where}: column '{c}' not in '{table}'")


count = {'select': 0, 'filter': 0, 'write': 0, 'rpc': 0}
for f in sorted(LIB.rglob('*.dart')):
    src = f.read_text()
    flat = re.sub(r"'\s*\n\s*'", '', src)          # join adjacent string literals
    for m in re.finditer(r"\.from\('(\w+)'\)", flat):
        table = m.group(1)
        line = flat[:m.start()].count('\n') + 1
        where = f"{f.relative_to(LIB)}:{line}"
        if table not in cols:
            errors.append(f"{where}: table '{table}' does not exist")
            continue
        nxt = flat.find(".from('", m.end())
        end = min(x for x in [flat.find(';', m.end()), nxt if nxt != -1 else len(flat), len(flat)] if x != -1)
        chain = flat[m.end():end]
        s = re.match(r"\s*\.select\('([^']*)'\)", chain)
        if s:
            count['select'] += 1
            check_select(table, s.group(1), where)
        for fm in re.finditer(r"\.(eq|neq|gte|gt|lte|lt|like|ilike|inFilter|not|order|is_)\('([\w.]+)'", chain):
            count['filter'] += 1
            c = fm.group(2)
            if '.' not in c and c not in cols[table]:
                errors.append(f"{where}: filter column '{c}' not in '{table}'")
        for orm in re.finditer(r"\.or\('([^']*)'", chain):
            for cond in orm.group(1).split(','):
                c = cond.split('.')[0]
                if c.startswith('$'):
                    continue
                if c not in cols[table]:
                    errors.append(f"{where}: or() column '{c}' not in '{table}'")
        for wm in re.finditer(r"\.(insert|update|upsert)\(", chain):
            count['write'] += 1
            after = chain[wm.end():]
            if after.lstrip().startswith(('{', '[')):
                body = after[: after.find('})') + 1] if '})' in after else after[:400]
            else:
                var = re.match(r"\s*(\w+)", after).group(1)
                pos = flat.rfind(f"{var} = {{", 0, m.start())
                if pos == -1:
                    errors.append(f"{where}: could not find map '{var}' to check")
                    continue
                depth, i = 0, flat.index('{', pos)
                start = i
                while True:
                    if flat[i] == '{':
                        depth += 1
                    elif flat[i] == '}':
                        depth -= 1
                        if depth == 0:
                            break
                    i += 1
                body = flat[start:i + 1]
            for k in re.findall(r"'(\w+)':", body):
                if k not in cols[table]:
                    errors.append(f"{where}: {wm.group(1)} key '{k}' not in '{table}'")
    for m in re.finditer(r"rpc<[^>]*>\('(\w+)'(,\s*\{)?", flat):
        count['rpc'] += 1
        line = flat[:m.start()].count('\n') + 1
        where = f"{f.relative_to(LIB)}:{line}"
        fn, args = m.group(1), ''
        if m.group(2):  # keep only top-level keys of the argument map
            depth, i = 1, m.end()
            while depth and i < len(flat):
                ch = flat[i]
                if ch in '{[(':
                    depth += 1
                elif ch in '}])':
                    depth -= 1
                if depth == 1:
                    args += ch
                i += 1
        if fn not in funcs:
            errors.append(f"{where}: function '{fn}' does not exist")
            continue
        for k in re.findall(r"'(\w+)':", args):
            if k not in funcs[fn]:
                errors.append(f"{where}: function '{fn}' has no parameter '{k}' (has {sorted(funcs[fn])})")

print(f"Checked {count['select']} selects, {count['filter']} filters, {count['write']} writes, {count['rpc']} rpc calls.")
if errors:
    print(f"{len(errors)} problem(s):")
    for e in errors:
        print("  -", e)
    sys.exit(1)
print("ALL APP QUERIES MATCH THE DATABASE")
