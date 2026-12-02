BEGIN {matrix_source_begin(base)}
# platform: host-agnostic
# spec: tests/policy-workflow-matrix-test.sh -- source models and explicit context facts are data; expansion is not job execution evidence.
function matrix_context_node( path,id,parent,key,pid) {
 path=decode($2);id=make($1=="scalar"?$3:$1,$1=="scalar"?decode($4):"");matrix_context_path[path]=id
 if(path=="$")root=id
 else {parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=matrix_context_path[parent];if((pid SUBSEP fold(key)) in members)fail("case-insensitive matrix context collision");put(pid,key,id)}
}
FILENAME==context {if($1~/^(map|list|scalar)$/)matrix_context_node();next}
FILENAME==model {
 if($1!~/^(map|list|scalar)$/)next
 path=decode($2)
 if(path=="$/jobs/" job && $1=="map")matrix_job_exists=1
 matrix_source_add($1,path,$3,decode($4))
}
END {
 if(failed)exit 2
 if(!matrix_job_exists || types[root]!="map")fail("matrix requires a declared job and object context")
 for(i=0;i<sizes[root];i++)if(order[root,i]!~/^(github|needs|vars|inputs)$/ || types[members[root,order[root,i]]]!="map")fail("unsupported matrix context fact namespace or shape")
 if(matrix_definition)matrix_expand(matrix_definition)
 else {matrix_tuple_count=1;matrix_tuple[0]=make("map","")}
 print "declaration\t" (matrix_definition?"matrix":"single-job")
 for(i=0;i<matrix_tuple_count;i++) {print "tuple\t" i;matrix_emit_node(matrix_tuple[i],"$",i,0)}
}
