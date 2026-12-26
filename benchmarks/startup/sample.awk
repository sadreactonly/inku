/^exec_us / { launch=$2 }
/^sample 0 S / { split($4,r,"="); split($5,s,"="); frames++ }
/^Finished: 1 changed frames/ { finished++ }
END {
    begin=ENVIRON["BEGIN_US"]+0
    before=ENVIRON["BEFORE_US"]+0
    after=ENVIRON["AFTER_US"]+0
    if (frames!=1 || finished!=1 || !begin || before<=begin || after<=before || launch<after || r[2]<=0) {
        print "Invalid startup measurement" > "/dev/stderr"
        exit 1
    }
    printf "trial %d %s engine_ms=%.3f app_ms=%.3f total_ms=%.3f submit_ms=%.3f\n",round,codec,(after-before)/1000,r[2]/1000,(launch-begin+r[2])/1000,s[2]/1000
}
