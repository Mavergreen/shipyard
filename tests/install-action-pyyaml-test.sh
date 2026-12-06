#!/bin/sh
# platform: host-agnostic
#   usage: install-action-pyyaml-test.sh
#          install@v1 makes PyYAML importable for the python3 already on PATH, on every runner and
#          for every source, so a product repo's own suite can run the conventions gate. Exit 0
#          clean, 1 on failure.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Cannot-verify is a FAILURE,
#       never a pass"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
t="$(mktemp -d "${TMPDIR:-/tmp}/pyyaml-test.XXXXXX")"
trap 'rm -rf "$t"' EXIT
fails=0
bad() { echo "FAIL: install-action-pyyaml: $1"; fails=1; }

action="$here/../.github/actions/install/action.yml"
policy="$here/../scripts/policy"
# spec: scripts/policy/workflow/model.sh -- preserve the installer compatibility proof using the native action reader.
sh "$policy/workflow/model.sh" read "$action" --out "$t/action.tsv"
sh "$policy/structured/bind-source.sh" "$t/action.tsv" "$action" yaml
awk -F '\t' '
  $1=="scalar" && $2~/^[$]\/runs\/steps\/[0-9]+\/(id|if|run|uses)$/ {
    step=$2
    field=step
    sub(/\/[^\/]+$/, "", step)
    sub(/^.*\//, "", field)
    if(field=="id" && $3=="string" && $4=="mav-pyyaml"){count++; selected=step}
    if(field=="if" && $4!="")conditions[step]=$4
    if(field=="run" && $3=="string")commands[step]=$4
    if(field=="uses" && index($4,"setup-python"))replacement=1
  }
  END {
    if(count!=1 || selected in conditions || !(selected in commands) || replacement)exit 1
    print commands[selected]
  }
' "$t/action.tsv" > "$t/run.encoded" ||
  { bad "expected one unconditional compatibility step without replacing the caller's Python"; exit 1; }
sh "$policy/format.sh" decode < "$t/run.encoded" > "$t/run.sh"

mkdir -p "$t/bin"
cat > "$t/bin/python3" <<'FAKE'
#!/bin/sh
printf '%s\n' "$*" >> "$T/py.log"
case "$*" in
  "-c import yaml") [ -f "$T/has-yaml" ] ;;
  "-m pip install"*) : > "$T/has-yaml" ;;
  "-c import yaml; print("*) [ -f "$T/has-yaml" ] && echo "PyYAML 9.9" ;;
  *) exit 2 ;;
esac
FAKE
chmod +x "$t/bin/python3"

: > "$t/py.log"; rm -f "$t/has-yaml"
out="$(T="$t" PATH="$t/bin:$PATH" bash "$t/run.sh" 2>&1)" || bad "without PyYAML, the step fails: $out"
grep -qx -- '-m pip install --quiet --user --break-system-packages pyyaml' "$t/py.log" \
  || bad "without PyYAML, it installs it with pip --user --break-system-packages into the python3 on PATH: $(cat "$t/py.log")"
case "$out" in *"PyYAML 9.9"*) ;; *) bad "after installing, it proves PyYAML imports: $out" ;; esac

: > "$t/py.log"; : > "$t/has-yaml"
out="$(T="$t" PATH="$t/bin:$PATH" bash "$t/run.sh" 2>&1)" || bad "with PyYAML, the step fails: $out"
grep -q 'pip' "$t/py.log" && bad "with PyYAML already importable, it installs nothing: $(cat "$t/py.log")"

cat > "$t/bin/python3" <<'FAKE'
#!/bin/sh
case "$*" in "-c import yaml") exit 1 ;; "-m pip install"*) exit 1 ;; *) exit 0 ;; esac
FAKE
if T="$t" PATH="$t/bin:$PATH" bash "$t/run.sh" >/dev/null 2>&1; then bad "a failed pip install fails the step"; fi

[ "$fails" -eq 0 ] || exit 1
echo "PASS: install-action-pyyaml"
