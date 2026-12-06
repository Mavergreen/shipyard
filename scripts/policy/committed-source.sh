#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-committed-source-test.sh -- original commit contents, link bytes and executable kinds match an unchanged complete source snapshot, independent of index stat hints.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
root=;snapshot=;revision=;tracked_only=no
while [ $# -gt 0 ];do
 if [ "$1" = --tracked-only ];then tracked_only=yes;shift;continue;fi
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--revision)revision=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] && [ ! -L "$snapshot" ] || exit 2
case "${#revision}" in 40|64);;*)exit 2;;esac
case "$revision" in *[!0-9a-f]*)exit 2;;esac
root=$(CDPATH='' cd "$root" && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/committed-source.XXXXXX");finished=0
trap 'rc=$?;rm -rf "$w";if [ "$finished" != 1 ];then exit 2;fi;exit "$rc"' EXIT
cp "$snapshot" "$w/provided";tr -d '\000' < "$w/provided" > "$w/nonul";cmp -s "$w/provided" "$w/nonul" || exit 2
sh "$SELF/format.sh" validate "$w/provided" || exit 2
# spec: tests/packaged-release-preflight-test.sh -- both observations use the selected tracked-only or complete working checkout scope.
snapshot_current() {
 set -- --root "$root" --out "$1"
 [ "$tracked_only" != yes ] || set -- "$@" --tracked-only
 sh "$SELF/snapshot.sh" "$@"
}
snapshot_current "$w/before" || exit 2
cmp -s "$w/provided" "$w/before" || exit 2
sh "$SELF/git-read.sh" "$root" ls-tree -r --full-tree "$revision" > "$w/tree" 2> "$w/error" || exit 2
[ ! -s "$w/error" ] || { cat "$w/error" >&2;exit 2; }
status=0
awk -f "$SELF/committed-source.awk" "$w/tree" "$w/provided" > "$w/subjects" || status=$?
case "$status" in 0|1);;*)exit 2;;esac
if [ "$status" = 0 ];then
 cut -f1 "$w/subjects" > "$w/objects"
 # spec: tests/policy-committed-source-test.sh -- compare the frozen content hashes against a complete original Git blob stream.
 perl - "$SELF/git-read.sh" "$root" "$w/objects" "$w/subjects" <<'PERL' 2> "$w/error" || status=$?
use strict;
use warnings;
use Digest::SHA;

my ($reader, $root, $objects, $subjects_path) = @ARGV;
open my $subjects, '<:raw', $subjects_path or exit 2;
my $pid = open my $blobs, '-|';
defined $pid or exit 2;
if (!$pid) {
    open STDIN, '<:raw', $objects or exit 2;
    exec 'sh', $reader, $root, 'original-blobs' or exit 2;
}
binmode $blobs, ':raw';

my $different = 0;
while (my $subject = <$subjects>) {
    $subject =~ /\A([a-f0-9]+)\t([a-f0-9]{64})\n\z/ or exit 2;
    my ($object, $expected) = ($1, $2);
    my $header = <$blobs>;
    defined $header && $header =~ /\A\Q$object\E blob ([0-9]+)\n\z/ or exit 2;
    my $remaining = $1;
    my $digest = Digest::SHA->new(256);
    while ($remaining > 0) {
        my $limit = $remaining > 65536 ? 65536 : $remaining;
        my $count = read($blobs, my $bytes, $limit);
        defined $count && $count > 0 or exit 2;
        $digest->add($bytes);
        $remaining -= $count;
    }
    my $separator_size = read($blobs, my $separator, 1);
    defined $separator_size && $separator_size == 1 && $separator eq "\n" or exit 2;
    $different = 1 if $digest->hexdigest ne $expected;
}
my $trailing = read($blobs, my $unused, 1);
defined $trailing && $trailing == 0 or exit 2;
close $blobs or exit 2;
exit $different;
PERL
 case "$status" in 0|1);;*)exit 2;;esac
 [ ! -s "$w/error" ] || { cat "$w/error" >&2;exit 2; }
fi
snapshot_current "$w/after" || exit 2
cmp -s "$w/provided" "$w/after" || exit 2
finished=1
exit "$status"
