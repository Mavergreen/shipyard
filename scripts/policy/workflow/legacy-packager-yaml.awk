# platform: host-agnostic
# spec: tests/check-family-conventions-7-test.sh -- suppress legacy token hits only on source-bound, single-field metadata lines.
BEGIN {FS="\t"}
FILENAME==ARGV[1] {
 if($1=="map" && $2=="$/jobs")workflow=1
 if($1=="scalar" && $2=="$/runs/using" && $3=="string" && $4=="composite")action=1
 if($1!="scalar" || $3!="string")next
 if($2=="$/name")metadata[$5]="name"
 if(role=="workflow" && $2~/^[$]\/jobs\/[^\/]+\/(steps\/[0-9]+\/)?name$/)metadata[$5]="name"
 if(role=="action" && $2~/^[$]\/runs\/steps\/[0-9]+\/name$/)metadata[$5]="name"
 if(role=="action" && $2=="$/description")metadata[$5]="description"
 next
}
/^[[:space:]]*#/ {next}
/(^|[^A-Za-z0-9_-])(pkgbuild|productbuild)([[:space:]]|$)/ {
 if(metadata[FNR]!="" && $0~("^[[:space:]]*(-[[:space:]]+)?" metadata[FNR] ":[[:space:]]"))next
 found=1
}
END {
 if((role=="workflow" && (!workflow || action)) || (role=="action" && (!action || workflow)))exit 2
 if(found)print "legacy"
}
