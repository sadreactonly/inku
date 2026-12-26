# Combine the 200 normal page turns per engine, excluding control actions.
function value(field, parts) { split(field,parts,"="); return parts[2]+0 }
/^Run / { app=$3; runs[app]++ }
/^summary / { summaries[app]++; startup[app]+=value($2); peak[app]+=value($NF) }
/^sample [0-9]+ [NB] / {
    t=value($4)
    for (i=++count[app];i>1 && times[app,i-1]>t;i--) times[app,i]=times[app,i-1]
    times[app,i]=t
    cpu[app]+=value($6)
    submit[app]+=value($5)
}
END {
    split("ink flutter", names, " ")
    for(j=1;j<=2;j++) {
        app=names[j]
        if(count[app]!=200 || runs[app]!=2 || summaries[app]!=2) exit 1
        median[app]=(times[app,100]+times[app,101])/2000
        printf "%s turns=200 startup_ms=%.2f median_ms=%.3f p95_ms=%.3f cpu_ms=%.3f submit_ms=%.3f peak_mib=%.2f\n",app,startup[app]/2,median[app],times[app,190]/1000,cpu[app]/200000,submit[app]/200000,peak[app]/2
    }
    printf "Flutter / Ink UI median render time ratio = %.3f\n",median["flutter"]/median["ink"]
}
