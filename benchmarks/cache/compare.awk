/^trial / {
    codec=$3
    n[codec]++
    for(k=4;k<=6;k++){
        split($k,a,"=")
        v=a[2]+0
        for(i=n[codec];i>1 && t[codec,k,i-1]>v;i--) t[codec,k,i]=t[codec,k,i-1]
        t[codec,k,i]=v
    }
}
END {
    if(n["gzip"]!=4 || n["cold"]!=4 || n["warm"]!=4) exit 1
    split("gzip cold warm",codecs," ")
    for(j=1;j<=3;j++){
        c=codecs[j]
        for(k=4;k<=6;k++) mid[c,k]=(t[c,k,2]+t[c,k,3])/2
        printf "%s median_engine_ms=%.3f median_app_ms=%.3f median_total_ms=%.3f\n",c,mid[c,4],mid[c,5],mid[c,6]
    }
    printf "Warm cache saves %.3f ms (%.1f%%) vs gzip\n",mid["gzip",6]-mid["warm",6],100*(1-mid["warm",6]/mid["gzip",6])
}
