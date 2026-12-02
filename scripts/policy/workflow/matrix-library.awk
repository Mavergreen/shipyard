# platform: host-agnostic
# spec: tests/policy-workflow-matrix-test.sh -- finite typed combinations share one expansion authority; include changes only compatible original combinations.
# spec: https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/run-job-variations
function matrix_copy(object, id,i,key) {
 id=make("map","");for(i=0;i<sizes[object];i++) {key=order[object,i];put(id,labels[object,key],members[object,key])};return id
}
function matrix_same(a,b, i,key) {
 if(types[a]!=types[b]) {
  if(types[a]!~/^(map|list)$/ && types[b]!~/^(map|list)$/ && equal(a,b))fail("matrix match requires an explicit cross-type comparison adapter")
  return 0
 }
 if(types[a]=="string") {
  if(values[a]!=values[b] && fold(values[a])==fold(values[b]))fail("matrix match requires an explicit case-folding adapter")
  return values[a]==values[b]
 }
 if(types[a]=="number") {
  if(values[a]+0>9007199254740991 || values[a]+0< -9007199254740991 || values[b]+0>9007199254740991 || values[b]+0< -9007199254740991)fail("matrix numeric comparison exceeds exact supported range")
  return values[a]+0==values[b]+0
 }
 if(types[a]~/^(boolean|null)$/)return values[a]==values[b]
 if(types[a]!~/^(map|list)$/)return 0
 if(sizes[a]!=sizes[b])fail("nested matrix shape matching requires an explicit adapter")
 for(i=0;i<sizes[a];i++) {
  key=order[a,i];if(!((b SUBSEP key) in members))return 0
  if(types[a]=="map" && labels[a,key]!=labels[b,key])fail("matrix object matching requires an explicit key-case adapter")
  if(!matrix_same(members[a,key],members[b,key]))return 0
 }
 return 1
}
function matrix_field_same(object,pattern,key) {
 if(labels[object,key]!=labels[pattern,key])fail("matrix matching requires an explicit axis-key-case adapter")
 return matrix_same(members[object,key],members[pattern,key])
}
function matrix_matches(object,pattern, i,key) {
 for(i=0;i<sizes[pattern];i++) {key=order[pattern,i];if(!((object SUBSEP key) in members) || !matrix_field_same(object,pattern,key))return 0}
 return 1
}
function matrix_cartesian(axis,row, list,i,nextrow) {
 if(axis==matrix_axis_count) {
  if(matrix_original_count>=256)fail("matrix original expansion exceeds supported 256 combinations")
  matrix_original[matrix_original_count]=row;matrix_current[matrix_original_count]=matrix_copy(row);matrix_alive[matrix_original_count++]=1;return
 }
 list=matrix_axis_list[axis]
 for(i=0;i<sizes[list];i++) {nextrow=matrix_copy(row);put(nextrow,matrix_axis_name[axis],members[list,i]);matrix_cartesian(axis+1,nextrow)}
}
function matrix_expand(definition, i,key,list,j,entry,k,compatible,applied,axis,value) {
 if(types[definition]!="map")fail("matrix definition must resolve to an object")
 for(key in matrix_original)delete matrix_original[key];for(key in matrix_current)delete matrix_current[key]
 for(key in matrix_alive)delete matrix_alive[key];for(key in matrix_tuple)delete matrix_tuple[key]
 matrix_axis_count=0;matrix_original_count=0;matrix_tuple_count=0
 for(i=0;i<sizes[definition];i++) {
  key=order[definition,i]
  if(key=="include" || key=="exclude") {if(labels[definition,key]!=key)fail("unsupported matrix keyword case");continue}
  if(labels[definition,key]!~/^[A-Za-z_][A-Za-z_0-9-]*$/)fail("unsupported matrix axis identity")
  list=members[definition,key]
  if(types[list]!="list" || !sizes[list])fail("matrix axis must be a nonempty list")
  if(matrix_axis_count>=64)fail("matrix axis count exceeds supported bound")
  matrix_axis_name[matrix_axis_count]=labels[definition,key];matrix_axis_list[matrix_axis_count++]=list
 }
 if(matrix_axis_count)matrix_cartesian(0,make("map",""))
 if((definition SUBSEP "exclude") in members) {
  list=required_member(definition,"exclude","list")
  for(i=0;i<sizes[list];i++) {
   entry=members[list,i];if(types[entry]!="map")fail("matrix exclude entries must be objects")
   for(j=0;j<matrix_original_count;j++)if(matrix_matches(matrix_original[j],entry))matrix_alive[j]=0
  }
 }
 if((definition SUBSEP "include") in members) {
  list=required_member(definition,"include","list")
  if(sizes[list]>256)fail("matrix include list exceeds supported bound")
  for(i=0;i<sizes[list];i++) {
   entry=members[list,i];if(types[entry]!="map")fail("matrix include entries must be objects")
   applied=0
   for(j=0;j<matrix_original_count;j++) {
    if(!matrix_alive[j])continue
    compatible=1
    for(k=0;k<sizes[entry];k++) {key=order[entry,k];if((matrix_original[j] SUBSEP key) in members && !matrix_field_same(matrix_original[j],entry,key))compatible=0}
    if(!compatible)continue
    for(k=0;k<sizes[entry];k++) {key=order[entry,k];put(matrix_current[j],labels[entry,key],members[entry,key])}
    applied=1
   }
   if(!applied) {if(matrix_tuple_count>=256)fail("matrix expansion exceeds 256 combinations");matrix_tuple[matrix_tuple_count++]=matrix_copy(entry)}
  }
 }
 matrix_added_count=matrix_tuple_count
 for(i=0;i<matrix_added_count;i++)matrix_added[i]=matrix_tuple[i]
 matrix_tuple_count=0
 for(j=0;j<matrix_original_count;j++)if(matrix_alive[j])matrix_tuple[matrix_tuple_count++]=matrix_current[j]
 for(i=0;i<matrix_added_count;i++) {if(matrix_tuple_count>=256)fail("matrix expansion exceeds 256 combinations");matrix_tuple[matrix_tuple_count++]=matrix_added[i]}
 if(!matrix_tuple_count)fail("matrix expands to no jobs")
 return matrix_tuple_count
}
function matrix_emit_node(id,path,tuple, depth,t,i,key,child) {
 if(depth>64)fail("matrix value nesting exceeds supported bound")
 t=types[id]
 if(t!~/^(map|list)$/) {print "scalar\t" tuple "\t" enc(path) "\t" t "\t" enc(values[id]);return}
 print t "\t" tuple "\t" enc(path)
 for(i=0;i<sizes[id];i++) {key=order[id,i];child=(t=="map"?json_pointer(labels[id,key]):key);matrix_emit_node(members[id,key],path "/" child,tuple,depth+1)}
}

function matrix_source_value(text, start,end,i,ref,id,part) {
 part=text
 while((start=index(part,"${{"))>0) {
  part=substr(part,start+3);end=template_end(part)
  for(i in references)delete references[i];reference_count=0
  inspection=1;evaluate_expression(substr(part,1,end-1));inspection=0
  if(has_status)fail("status functions are unavailable during matrix expansion")
  for(i=0;i<reference_count;i++) {ref=reference_order[i];sub(/\/.*$/,"",ref);if(ref!~/^(github|needs|vars|inputs)$/)fail("unsupported matrix expression context")}
  part=substr(part,end+2)
 }
 return template_value(text)
}
function matrix_source_begin(base, key) {
 matrix_base_path=base;matrix_definition=0
 for(key in matrix_source_path)delete matrix_source_path[key]
}
function matrix_source_add(nodekind,path,node_type,text, id,parent,key,pid) {
 if(path!=matrix_base_path && index(path,matrix_base_path "/")!=1)return
 if(nodekind=="scalar" && node_type=="string" && index(text,"${{"))id=matrix_source_value(text);else id=make(nodekind=="scalar"?node_type:nodekind,nodekind=="scalar"?text:"")
 matrix_source_path[path]=id
 if(path==matrix_base_path) {matrix_definition=id;return}
 parent=path;sub(/\/[^\/]*$/,"",parent);key=pointer_decode(substr(path,length(parent)+2));pid=matrix_source_path[parent]
 if(!pid || types[pid]!~/^(map|list)$/ || (pid SUBSEP fold(key)) in members)fail("unsupported matrix source shape or key collision")
 put(pid,key,id)
}
