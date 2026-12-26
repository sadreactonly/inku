function val(field, a) { split(field,a,"="); return a[2]+0 }
/^sample / {
    if($2!=n+0 || NF!=7 || val($4)<0 || val($7)<=0) bad=1
    seq=seq $3
    if (!n) start=val($4)
    if ($3=="N" || $3=="B") {
        t=val($4)
        for(i=n;i>1 && times[i-1]>t;i--) times[i]=times[i-1]
        times[i]=t
        cpu+=val($6)
        submit+=val($5)
        pixels+=val($7)
    }
    if ($3=="J") jumps[++j]=val($4)
    n++
}
/^idle / {wall=val($2); idle=val($3)}
/^peak_rss_kib=.* steps=16$/ {peak++; rss=val($1)}
END {
    if(bad || seq!="SNNNNNNBBBBBBJJJ" || peak!=1 || wall<=0) {
        print "INVALID: incomplete bookshelf run" > "/dev/stderr"
        exit 1
    }
    printf "summary %s startup_ms=%.3f median_ms=%.3f worst_ms=%.3f cpu_ms=%.3f submit_ms=%.3f pixels=%.0f middle_ms=%.3f end_ms=%.3f home_ms=%.3f idle_pct=%.3f peak_mib=%.2f\n",app,start/1000,(times[6]+times[7])/2000,times[12]/1000,cpu/12000,submit/12000,pixels/12,jumps[1]/1000,jumps[2]/1000,jumps[3]/1000,idle*100/wall,rss/1024
}
