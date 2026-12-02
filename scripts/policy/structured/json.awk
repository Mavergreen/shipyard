# platform: host-agnostic
# spec: tests/policy-json-reader-test.sh -- source-located node renderer over the shared strict JSON parser.
function fail(message) {print "json-reader: " source ": " message > "/dev/stderr";exit 2}
function encode(s) {gsub(/%/,"%25",s);gsub(/\t/,"%09",s);gsub(/\n/,"%0A",s);gsub(/\r/,"%0D",s);return s}
function json_emit(kind,path,type,value,line) {
 if(kind=="scalar")print kind "\t" encode(path) "\t" type "\t" encode(value) "\t" line
 else print kind "\t" encode(path) "\t" line
}
{text=text $0 "\n"}
END {json_parse(text)}
