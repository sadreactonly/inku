"""Compare completed Kindle counter logs. Pass the original log first."""
from collections import defaultdict
from pathlib import Path
from statistics import mean, median
import re
import sys


def read_runs(path):
    text = Path(path).read_text()
    if not text.rstrip().endswith("Exit code: 0") or "PASS:" not in text:
        raise ValueError(f"{path}: incomplete benchmark")
    runs = re.split(r"^Run \d+ ", text, flags=re.M)[1:]
    order = [r.split()[0] for r in runs]
    if order not in (["ink", "flutter", "flutter", "ink"],
                     ["ink", "gray", "rgba", "rgba", "gray", "ink"],
                     "ink previous flutter previous flutter ink flutter ink previous".split()):
        raise ValueError(f"{path}: unexpected run order {order}")
    groups = defaultdict(list)
    for name, run in zip(order, runs):
        rows = re.findall(
            r"^sample (\d+) (.) ready_us=(\d+) submit_us=(\d+) cpu_us=(\d+) pixels=(\d+)",
            run, re.M)
        if ([int(row[0]) for row in rows] != list(range(18)) or
                "".join(row[1] for row in rows) != "S++++++++++--R--+R"):
            raise ValueError(f"{path}: incomplete samples for {name}")
        groups[name].append(run)
    return groups


def numbers(pattern, text):
    return [int(n) for n in re.findall(pattern, text)]


def summarize(runs):
    samples = "\n".join(runs)
    changes = "\n".join(re.findall(r"^sample [1-9].*", samples, re.M))
    times = numbers(r"ready_us=(\d+)", changes)
    frames = "\n".join(re.findall(r"^Frame (?!1:).*", samples, re.M))
    copy = numbers(r"copy_us=(\d+)", frames)
    before = numbers(r"before_present_us=(\d+)", frames)
    idle = re.findall(r"idle wall_us=(\d+) cpu_us=(\d+)", samples)
    return dict(
        start_ms=mean(numbers(r"sample 0 S ready_us=(\d+)", samples))/1000,
        median_ms=median(times)/1000,
        worst_ms=max(times)/1000,
        cpu_ms=mean(numbers(r"cpu_us=(\d+)", changes))/1000,
        submit_ms=mean(numbers(r"submit_us=(\d+)", changes))/1000,
        peak_MiB=mean(numbers(r"peak_rss_kib=(\d+)", samples))/1024,
        idle_pct=mean(100*int(cpu)/int(wall) for wall, cpu in idle),
        pixels=mean(numbers(r"pixels=(\d+)", changes)),
        before_ms=median(before)/1000 if before else None,
        copy_ms=median(copy)/1000 if copy else None,
    )


if __name__ == "__main__":
    for filename in sys.argv[1:]:
        print(Path(filename).name)
        groups = read_runs(filename)
        base = summarize(groups["ink"])["median_ms"]
        for name, runs in groups.items():
            stats = summarize(runs)
            print(name, " ".join(f"{k}={v:.3f}" for k, v in stats.items()
                                 if v is not None),
                  f"vs_ink={stats['median_ms']/base:.2f}x")
