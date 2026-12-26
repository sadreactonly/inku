function val(field,a){split(field,a,"=");return a[2]+0}
function phase(k){return k<=27?"cold":(k<=32?"warm":"return")}
function push(group,t, i){
    i=++count[group]
    while(i>1 && times[group,i-1]>t){times[group,i]=times[group,i-1];i--}
    times[group,i]=t
}
function median(group,n){n=count[group];return (times[group,int((n+1)/2)]+times[group,int(n/2)+1])/2000}
BEGIN {
    split("26 27 26 27 26 25 24 23 0",endpages," ")
    for(i=1;i<=27;i++)expected=expected "N"
    expected="S" expected "BNBNBBBBJ"
}
/load page=/ {
    sub(/^.*load page=/,"page=")
    k=loads+0
    p=k<=27?k:endpages[k-27]
    d=phase(k)=="warm"?0:9
    if(val($1)!=p || val($2)!=d || val($3)!=(k<2?0:d) || NF!=4)bad=1
    if(k>0) push("load_" phase(k),val($4))
    decoded+=val($2);evicted+=val($3);loads++
}
/^sample / {
    if($2!=n+0 || NF!=7 || val($4)<=0 || val($7)<=0)bad=1
    seq=seq $3
    if(n==0)start=val($4)
    else {
        g=phase(n)
        push(g,val($4))
        cpu[g]+=val($6)
        submit[g]+=val($5)
    }
    n++
}
/^peak_rss_kib=.* steps=37$/ {peak++;rss=val($1)}
END{
    if(bad||seq!=expected||peak!=1||loads!=37||decoded!=288||evicted!=270){
        print "INVALID pressure run",app,seq,loads,decoded,evicted > "/dev/stderr"
        exit 1
    }
    printf "summary %s startup_ms=%.3f cold_ms=%.3f warm_ms=%.3f return_ms=%.3f peak_mib=%.2f decoded=%d evicted=%d\n",app,start/1000,median("cold"),median("warm"),median("return"),rss/1024,decoded,evicted
    split("cold warm return",groups," ")
    for(i=1;i<=3;i++){
        g=groups[i]
        printf "phase %s %s n=%d load_ms=%.3f cpu_ms=%.3f submit_ms=%.3f worst_ms=%.3f\n",app,g,count[g],median("load_" g),cpu[g]/count[g]/1000,submit[g]/count[g]/1000,times[g,count[g]]/1000
    }
}
