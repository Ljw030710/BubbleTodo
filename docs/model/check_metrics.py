"""Recount the published development results using the standard library."""
import csv
from pathlib import Path
from statistics import mean

DATA = Path(__file__).resolve().parent / "metrics"


def read(name):
    with (DATA / name).open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def stats(rows, method):
    selected = [row for row in rows if row["method"] == method]
    main = [row for row in selected if row["id"].startswith("main-")]
    pos = [row for row in main if int(row["expected"])]
    neg = [row for row in main if not int(row["expected"])]
    pairs = {row["id"]: row for row in selected if row["id"].startswith("pair-")}
    multi = [row for row in selected if row["dataset"] == "challenge" and int(row["expected"]) > 1]
    cancelled = [row for row in selected if row["scenario"] == "cancelled"]
    assert len({(r["dataset"], r["id"]) for r in selected}) == len(selected) == 328
    assert (len(pos), len(neg), len(pairs), len(multi), len(cancelled)) == (56, 42, 140, 18, 12)

    def returned(row):
        return row["valid"] == "True" and int(row["predicted"]) > 0

    def correct(row):
        return row["valid"] == "True" and int(row["predicted"]) == int(row["expected"]) == int(row["slots"])

    assert all(correct(row) == (row["hard_pass"] == "True") for row in selected)
    paired = sum(all(correct(pairs[f"pair-{i:03d}-{j}"]) for j in (0, 1)) for i in range(70))
    return (sum(map(returned, pos)), sum(map(correct, pos)), sum(map(returned, neg)),
            sum(r["valid"] == "False" for r in main), paired,
            sum(r["all_known"] == "True" for r in multi), sum(map(returned, cancelled)))


if __name__ == "__main__":
    scores = read("scores.csv")
    print("method | returned/56 | count+time/56 | false/42 | invalid/98 | paired/70 | multi/18 | cancelled false/12")
    for label in ("V3", "V4", "V3-system", "V4-system", "V4-bias-time"):
        print(label, *stats(scores, label), sep=" | ")
    steps = read("steps.csv")
    for phase, n in (("initial", 359), ("v3", 42), ("v4", 40)):
        stage = [row for row in steps if row["phase"] == phase]
        assert [int(row["step"]) for row in stage] == list(range(1, n+1))
        losses = [float(row["mean_loss"]) for row in stage]
        print(f"{phase}: {n} updates, first/last 8 mean loss {mean(losses[:8]):.4f} / {mean(losses[-8:]):.4f}")
    for row in read("quantization.csv"):
        if row["version"] in ("二轮 Q4", "二轮 Q8"):
            count = int(row["all_times_and_count_correct"]) + int(row["other_valid_returns"])
            print(f"{row['version']}: {count}/56 returned")
