# Strict JSON parser; emits JSON-pointer<TAB>type<TAB>escaped scalar.
# Strings use line-safe escapes in output; ASCII unicode escapes are decoded.
# Non-ASCII codepoints become '?' (selected release IDs/URLs must be ASCII).
function fail(){BAD=1;exit 1}
function ws(){while(substr(S,I,1)~/[ \t\r\n]/&&I<=length(S))I++}
function hex(s, r,k,x){r=0;for(k=1;k<=length(s);k++){x=index("0123456789abcdef",tolower(substr(s,k,1)));if(!x)fail();r=r*16+x-1}return r}
function string( c,r,u,n){
    if(substr(S,I++,1)!="\"")fail();r=""
    while(I<=length(S)){
        c=substr(S,I++,1)
        if(c=="\"")return r
        if(c=="\\"){
            c=substr(S,I++,1)
            if(c=="u"){
                u=substr(S,I,4);if(length(u)!=4)fail();I+=4;n=hex(u)
                if(n==0)r=r "\\u0000"
                else if(n<128)r=r sprintf("%c",n)
                else r=r "?"
            }else if(c=="n")r=r "\n"
            else if(c=="r")r=r "\r"
            else if(c=="t")r=r "\t"
            else if(c=="b")r=r sprintf("%c",8)
            else if(c=="f")r=r sprintf("%c",12)
            else if(c=="\""||c=="\\"||c=="/")r=r c
            else fail()
        }else{if(c~/[[:cntrl:]]/)fail();r=r c}
    }
    fail()
}
function esc(s){gsub(/\\/,"\\\\",s);gsub(/\t/,"\\t",s);gsub(/\r/,"\\r",s);gsub(/\n/,"\\n",s);return s}
function keyesc(s){gsub(/~/,"~0",s);gsub(/\//,"~1",s);return esc(s)}
function emit(path,type,s){print path "\t" type "\t" esc(s)}
function value(path,depth, c,k,n,start,t){
    if(depth>128)fail();ws();c=substr(S,I,1)
    if(c=="{"){
        I++;ws();if(substr(S,I,1)=="}"){I++;return}
        while(1){ws();k=string();ws();if(substr(S,I++,1)!=":")fail();value(path "/" keyesc(k),depth+1);ws();c=substr(S,I++,1);if(c=="}")return;if(c!=",")fail()}
    }else if(c=="["){
        I++;n=0;ws();if(substr(S,I,1)=="]"){I++;return}
        while(1){value(path "/" n++,depth+1);ws();c=substr(S,I++,1);if(c=="]")return;if(c!=",")fail()}
    }else if(c=="\""){t=string();emit(path,"string",t)}
    else if(c=="t"&&substr(S,I,4)=="true"){I+=4;emit(path,"boolean","true")}
    else if(c=="f"&&substr(S,I,5)=="false"){I+=5;emit(path,"boolean","false")}
    else if(c=="n"&&substr(S,I,4)=="null"){I+=4;emit(path,"null","null")}
    else{
        t=substr(S,I)
        if(!match(t,/^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?/))fail()
        n=RLENGTH;emit(path,"number",substr(t,1,n));I+=n
    }
}
{S=S $0 "\n"}
END{if(!BAD){I=1;value("",0);ws();if(I<=length(S))fail()}}
