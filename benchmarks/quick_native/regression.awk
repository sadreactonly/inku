# Paperwhite 6, result-20261225-152707. Use only on hardware logs.
# awk -f benchmarks/quick_native/regression.awk result-*.txt (one run at a time)
BEGIN {
    baseline["counter"]=0.773
    baseline["reader"]=47.827
    expected["counter"]="S++++++++++--R--+R"
    expected["reader"]="SNNNNNNBBBBBBMMFFDDJ"
    if (margin=="") margin=20
    workload=kind
}
/^Workload / { workload=$2; active=0 }
/^Run / {
    active=($3=="native")
    if (active) runs[workload]++
}
active && /^Ink UI: native compositing/ { renderer[workload]++ }
active && /^glyph_cache hits=[1-9][0-9]* misses=[1-9]/ { cache[workload]++ }
active && /^sample / {
    if ($2!=length(seq[workload]) || $4!~/^ready_us=[0-9]+$/) bad=1
    seq[workload]=seq[workload] $3
    if ($3=="S" || (workload=="reader" && $3!="N" && $3!="B")) next
    split($4,a,"=")
    v=a[2]/1000
    for (i=++n[workload]; i>1 && t[workload,i-1]>v; i--) t[workload,i]=t[workload,i-1]
    t[workload,i]=v
}
/^PASS: eight runs/ { complete++ }
/^Exit code: 0$/ { success++ }
END {
    if (!kind && (complete!=1 || success!=1)) bad=1
    for (k in baseline) {
        if (kind && k!=kind) continue
        if (runs[k]!=1 || renderer[k]!=1 || cache[k]!=1 || seq[k]!=expected[k]) bad=1
    }
    if (bad || (kind && !(kind in baseline))) {
        print "INVALID: incomplete or malformed native benchmark"
        exit 2
    }
    for (k in baseline) {
        if (kind && k!=kind) continue
        m=(t[k,int((n[k]+1)/2)]+t[k,int(n[k]/2)+1])/2
        limit=baseline[k]*(1+margin/100)
        printf "%s %s median %.3f ms, baseline %.3f ms, limit %.3f ms\n",(m>limit?"REGRESSION":"OK"),k,m,baseline[k],limit
        if (m>limit) slow=1
    }
    exit slow+0
}
