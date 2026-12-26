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
    total=kind=="reader"?12:17
    split("freetype native flutter lua",names," ")
    for(j=1;j<=4;j++) {
        app=names[j]
        if (runs[app]!=1 || n[app]!=total) exit 1
        med[app]=(t[app,int((total+1)/2)]+t[app,int(total/2)+1])/2000
        printf "combined %s %s n=%d startup_ms=%.3f median_ms=%.3f p95_ms=%.3f worst_ms=%.3f cpu_ms=%.3f submit_ms=%.3f pixels=%.0f idle_pct=%.3f peak_mib=%.2f\n",kind,app,total,startup[app]/1000,med[app],t[app,int((95*total+99)/100)]/1000,t[app,total]/1000,cpu[app]/total/1000,submit[app]/total/1000,pixels[app]/total,idle[app],peak[app]/1024
    }
    if (med["freetype"]<=0) exit 1
    printf "%s median time relative to previous FreeType: native %.3fx, Flutter Ink %.3fx, LuaJIT %.3fx\n",kind,med["native"]/med["freetype"],med["flutter"]/med["freetype"],med["lua"]/med["freetype"]
}
