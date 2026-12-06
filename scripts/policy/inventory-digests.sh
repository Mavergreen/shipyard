#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-registry-test.sh and tests/policy-inventory-review-test.sh -- hash exact source spans and ledger records in a single native Perl process.
set -eu
case "$#:${1-}" in 3:source|2:ledger);;*)exit 2;;esac
exec perl - "$@" <<'PERL'
use strict;
use warnings;
use Digest::SHA qw(sha256_hex);

sub input_file {
    my ($path) = @_;
    open my $input, '<:raw', $path or die "inventory-digests: cannot read $path: $!\n";
    return $input;
}

my ($mode, $input_path, $span_path) = @ARGV;
my $input = input_file($input_path);
if ($mode eq 'ledger') {
    while (my $row = <$input>) {
        next if $row =~ /\A(?:#|\n)/ || $row !~ /\n\z/;
        my ($key, $source_digest) = split /\t/, $row, 3;
        die "inventory-digests: malformed ledger row\n" unless defined $source_digest;
        print join("\t", $key, $source_digest, sha256_hex($row)), "\n";
    }
    exit 0;
}

my $spans = input_file($span_path);
my $line_number = 0;
while (my $record = <$spans>) {
    chomp $record;
    my ($key, $first, $last) = split /\t/, $record;
    die "inventory-digests: invalid source span\n"
        unless defined($last) && $first =~ /\A[0-9]+\z/ && $last =~ /\A[0-9]+\z/
        && $first > $line_number && $last >= $first;
    my $content = '';
    while ($line_number < $last) {
        my $line = <$input>;
        die "inventory-digests: source ended inside a recorded span\n" unless defined $line;
        $line_number++;
        $content .= $line if $line_number >= $first;
    }
    my $marker_text = "<!-- shipyard-policy retired $key -->";
    my $marker = $first == $last && ($content eq $marker_text || $content eq "$marker_text\n");
    my $rules = '';
    if ($first == $last && !$marker) {
        my $rule_id = qr/[a-z][a-z0-9-]*/;
        my $explain = qr/`shipyard-check --explain $rule_id`/;
        my $numbered = qr/\*\*[0-9]+[a-z]?(?:, [0-9]+[a-z]?)*\.\*\*/;
        my $code_label = qr/`[A-Za-z_][^|`\x00-\x1f\x7f]*`/;
        my $named = qr/[A-Za-z_][A-Za-z0-9_-]*|$code_label(?: \xC2\xB7 $code_label)*/;
        my $references = qr/$explain(?:<br>$explain)*/;
        my $visible = '';
        my $table_row = $content;
        $table_row =~ s/\\[|]/__/g unless $table_row =~ /\\\\[|]/;
        if ($table_row =~ m{\A\| (?:$numbered|$named) \| ($references) \Q$marker_text\E \|(?: \|){0,2}\n?\z}
            || $content =~ m{\A[ \t]*[0-9]+[.] ($references) \Q$marker_text\E\n?\z}) {
            $visible = $1;
        }
        if ($visible ne '') {
            my @ids = $visible =~ /`shipyard-check --explain ($rule_id)`/g;
            $rules = join ',', @ids;
            $marker = 1;
        }
    }
    print join("\t", $key, sha256_hex($content), $marker ? 'yes' : 'no', $rules), "\n";
}
PERL
