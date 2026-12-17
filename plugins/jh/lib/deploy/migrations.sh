#!/usr/bin/env bash
# Read-only. Lists the Ecto migrations added between two release tags, each labelled by what it
# means for running the older tag's code against the database afterwards (a rollback never undoes
# a migration):
#   safe    the older code doesn't notice: new tables, new nullable or defaulted columns, indexes,
#           a column made nullable
#   breaks  the older code fails: removes a column, renames, drops a table, or adds a NOT NULL column
#           with no default to an existing table
#   check   a person has to read it: raw SQL, data changes, other column changes, a new unique index
#           or constraint on an existing table
# Only each migration's up/change part is read; `def down` and after is ignored.
# Output: "<label>\t<file>\t<reason>" per migration, oldest first. Usage: migrations.sh <older> <newer>
set -u
older="${1:-}" newer="${2:-}"
[ -n "$older" ] && [ -n "$newer" ] || { echo "Usage: migrations.sh <older-tag> <newer-tag>" >&2; exit 2; }

git diff --name-only --diff-filter=A "$older" "$newer" -- 'apps/*/priv/repo/migrations/*.exs' | sort -t/ -k5 |
while read -r f; do
  git show "$newer:$f" | awk -v name="${f##*/}" '
    function lvl(l) { return l == "breaks" ? 2 : (l == "check" ? 1 : 0) }
    function mark(l, why) {
      if (lvl(l) > lvl(label)) { label = l; reason = why }
      else if (l == label && l != "safe" && index(reason, why) == 0) reason = reason "; " why
    }
    function table_of(s) { sub(/.*\(:/, "", s); sub(/[^a-z_0-9].*/, "", s); return s }
    BEGIN { label = "safe"; reason = "" }
    # Join statements that wrap onto the next line ("add :x, references(...),\n null: false").
    { line = $0; while (line ~ /,[[:space:]]*$/ && (getline nxt) > 0) line = line " " nxt; $0 = line }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*def down/ { exit }
    /(create|create_if_not_exists)[[:space:]]+table\(:/ { created[table_of($0)] = 1; ctx = "create"; next }
    /alter[[:space:]]+table\(:/ { ctx = "alter"; next }
    /^[[:space:]]*(remove|remove_if_exists)[[:space:](]/ { mark("breaks", "removes a column"); next }
    /^[[:space:]]*rename[[:space:](]/ { mark("breaks", "renames a table or column"); next }
    /^[[:space:]]*(drop|drop_if_exists)[[:space:](]+table\(/ { mark("breaks", "drops a table"); next }
    /^[[:space:]]*(add|add_if_not_exists)[[:space:](]/ {
      if (ctx == "alter" && $0 ~ /null:[[:space:]]*false/ && $0 !~ /default:/)
        mark("breaks", "adds a NOT NULL column with no default")
      next
    }
    /^[[:space:]]*modify[[:space:](]/ {
      # Safe only when it keeps the type and just allows NULL: modify :c, :t, null: true, from: {:t, ...}
      t = $0; sub(/^[[:space:]]*modify[[:space:](]+:[a-z_0-9]+,[[:space:]]*/, "", t); sub(/[,)[:space:]].*/, "", t)
      f = $0; if (sub(/.*from:[[:space:]]*\{?[[:space:]]*/, "", f)) sub(/[,})[:space:]].*/, "", f); else f = ""
      if ($0 ~ /null:[[:space:]]*true/ && f != "" && f == t) next
      mark("check", "changes a column"); next
    }
    /^[[:space:]]*execute[[:space:](]/ { mark("check", "runs raw SQL"); next }
    /^[[:space:]]*defmodule[[:space:]]/ { next }
    /repo\(\)\.|Repo\.(insert|update|delete|query|all|one|get|stream|transaction)|update_all|insert_all|delete_all/ { mark("check", "changes data"); next }
    /(create|create_if_not_exists)[[:space:]]+(unique_index|constraint)\(:/ || (/(create|create_if_not_exists)[[:space:]]+index\(:/ && /unique:[[:space:]]*true/) {
      if (!(table_of($0) in created)) mark("check", "adds a unique index or constraint to an existing table")
      next
    }
    END { printf "%s\t%s\t%s\n", label, name, reason }
  '
done
