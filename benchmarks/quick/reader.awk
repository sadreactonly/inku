function val(field, a) { split(field,a,"="); return a[2]+0 }
/^sample / {
    if ($2!=n+0 || NF!=7 || val($4)<0) bad=1
    seq=seq $3
    if (!n) start=val($4)
    if ($3=="N" || $3=="B") {
        t=val($4)
        for(i=n;i>1 && times[i-1]>t;i--) times[i]=times[i-1]
        times[i]=t
        sum+=t
        cpu+=val($6)
        refresh+=val($5)
        pixels+=val($7)
    }
    n++
}
/^idle / {idle++; wall=val($2); idlecpu=val($3)}
/^peak_rss_kib=.* steps=20$/ {peak++; rss=val($1)}
END {
    for(i=0;i<6;i++){forward=forward "N"; back=back "B"}
    if(bad || seq!="S" forward back "MMFFDDJ" || idle!=1 || peak!=1 || wall<=0) {
        print "INVALID: incomplete book run"
        exit 1
    }
    printf "summary startup_ms=%.3f median_ms=%.3f p95_ms=%.3f worst_ms=%.3f mean_ms=%.3f cpu_ms=%.3f submit_ms=%.3f pixels=%.0f idle_pct=%.3f peak_mib=%.2f\n", start/1000,(times[6]+times[7])/2000,times[12]/1000,times[12]/1000,sum/12000,cpu/12000,refresh/12000,pixels/12,idlecpu*100/wall,rss/1024
}
