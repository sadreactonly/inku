function val(field, parts) { split(field,parts,"="); return parts[2]+0 }
/^Run / { app=$3; runs[app]++ }
/^idle / { idle[app]+=100*val($3)/val($2) }
/^peak_rss_kib=/ { peak[app]+=val($1) }
/^sample 0 S / { startup[app]+=val($4) }
/^sample [1-9]/ {
    if (kind=="reader" && $3!="N" && $3!="B") next
    value=val($4)
    for(i=++n[app];i>1 && t[app,i-1]>value;i--) t[app,i]=t[app,i-1]
    t[app,i]=value
    cpu[app]+=val($6)
    submit[app]+=val($5)
    pixels[app]+=val($7)
}
END {
    total=kind=="reader"?200:34
    split("ink flutter lua",names," ")
    for(j=1;j<=3;j++) {
        app=names[j]
        if (runs[app]!=2 || n[app]!=total) exit 1
        med[app]=(t[app,total/2]+t[app,total/2+1])/2000
        printf "combined %s %s n=%d startup_ms=%.3f median_ms=%.3f p95_ms=%.3f worst_ms=%.3f cpu_ms=%.3f submit_ms=%.3f pixels=%.0f idle_pct=%.3f peak_mib=%.2f\n",kind,app,total,startup[app]/2000,med[app],t[app,int((95*total+99)/100)]/1000,t[app,total]/1000,cpu[app]/total/1000,submit[app]/total/1000,pixels[app]/total,idle[app]/2,peak[app]/2048
    }
    if (med["lua"]<=0) exit 1
    printf "%s median latency relative to LuaJIT: Flutter %.3fx, Ink UI %.3fx\n",kind,med["flutter"]/med["lua"],med["ink"]/med["lua"]
}
