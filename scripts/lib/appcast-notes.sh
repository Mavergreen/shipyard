# platform: host-agnostic
# spec: tests/artifact-conformance-test.sh and tests/policy-notes-boundaries-test.sh -- compare the same measured Markdown render and Sparkle description facts.
shipyard_appcast_notes_check() {
  notes_facts=$1
  notes_finding=$2
  notes_render="$(sed -n 's/^notes-render [^ ]* \(..*\)$/\1/p' "$notes_facts" | head -1)"
  notes_appcasts="$(grep '^appcast-notes ' "$notes_facts" || true)"
  if [ -n "$notes_render" ]; then
    notes_compared=0
    while read -r notes_kind notes_file notes_digest; do
      [ -n "$notes_file" ] || continue
      notes_compared=$((notes_compared + 1))
      if [ -z "$notes_digest" ]; then
        "$notes_finding" notes "$notes_file carries no <description>; that is what a 10.9 user reads in the update dialog" "$notes_file"
      elif [ "$notes_digest" != "$notes_render" ]; then
        "$notes_finding" notes "$notes_file's <description> is not the release body; Sparkle users and the Release page would read different notes" "$notes_file"
      fi
    done <<EOF_NOTES
$notes_appcasts
EOF_NOTES
    if [ "$notes_compared" -gt 0 ]; then
      echo "conformance: notes: compared $notes_compared appcast description(s) against the rendered release body"
    else
      echo "conformance: notes: no appcast in this release (nothing to compare)"
    fi
  elif [ -n "$notes_appcasts" ]; then
    while read -r notes_kind notes_file notes_digest; do
      [ -n "$notes_file" ] || continue
      "$notes_finding" notes "$notes_file carries a description, but no notes-render fact exists to compare it against -- the notes file may be staged under a name this check does not recognize" "$notes_file"
    done <<EOF_NOTES
$notes_appcasts
EOF_NOTES
  else
    echo "conformance: notes: no notes file staged (nothing to compare)"
  fi
}
