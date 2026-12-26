function value(field, parts) {
    split(field, parts, "=")
    return parts[2]+0
}
/^sample / {
    if ($2 != n+0 || NF != 7 || value($4) < 0) bad=1
    seq=seq $3
    if (n==0) startup=value($4)
    else {
        t=value($4)
        for (i=n; i>1 && times[i-1]>t; i--) times[i]=times[i-1]
        times[i]=t
        submit+=value($5)
        cpu+=value($6)
        pixels+=value($7)
    }
    n++
}
/^idle / {idle++; wall=value($2); idlecpu=value($3)}
/^peak_rss_kib=.* steps=18$/ {peak++; rss=value($1)}
END {
    if (bad || seq!="S++++++++++--R--+R" || idle!=1 || peak!=1 || wall<=0) {
        print "INVALID: incomplete counter run"
        exit 1
    }
    printf "summary startup_ms=%.3f median_ready_ms=%.3f max_ready_ms=%.3f mean_submit_ms=%.3f mean_cpu_ms=%.3f mean_pixels=%.0f idle_cpu_pct=%.3f peak_mib=%.2f\n", startup/1000,times[9]/1000,times[17]/1000,submit/17000,cpu/17000,pixels/17,idlecpu*100/wall,rss/1024
}
