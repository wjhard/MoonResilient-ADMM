"""Check both the attached data and local reruns. Needs Python 3.10+; no dependencies."""
from pathlib import Path
from statistics import mean, median
import csv
import math
import json

ROOT = Path(__file__).resolve().parent


def read(name, size):
    with (ROOT / name).open(encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))
    assert len(rows) == size, (name, len(rows))
    return rows


def sub(data, **kwargs):
    return [r for r in data if all(r[k] == str(v) for k, v in kwargs.items())]


def count(rows, col="pass600"):
    return sum(r[col] == "true" for r in rows)


def check(condition, label):
    if not condition:
        raise ValueError(label)
    print("OK", label)


if not __debug__:
    raise SystemExit("Run without the -O option.")
a = read("results-audit.csv", 2816)
b = read("results-follow.csv", 2292)
s = read("sustained.csv", 3000)
l = read("large.csv", 800)
c = read("chord.csv", 200)

clean = sub(a, batch="clean")
assert len({(r["scene"], r["n"]) for r in clean}) == len(clean) == 776
check([count(sub(clean, scene=i)) for i in range(8)] == [96,97,20,97,97,93,97,97],
      "clean 694/776 at 600")
check(count(clean, "pass300") == 418 and sum(float(r["first_kkt"]) > .001 for r in clean) == 9,
      "418/776 at 300; 9 first-stop mismatches")
r, = sub(clean, scene=2, n=33)
assert int(r["first"]) == 561 and int(r["strict"]) == -1 and math.isclose(float(r["first_kkt"]), .0017479104170550208)
p = sub(b, batch="path", scene=2)
for rho, hb, passed in [(5,5,0),(55,5,0),(5,1,0),(55,1,1)]:
    row, = [x for x in p if float(x["rho"]) == rho and int(x["hb"]) == hb]
    assert int(row["pass_at_budget"] == "true") == passed
check(int(row["strict"]) == 462 and int(row["sent"]) == 118800, "100-node chain controls")
q = sub(b, batch="extra", profile="burst")
assert len(q)==20 and all(int(r["strict"])>0 for r in q)
check(count(q, "pass_at_budget")==8 and max(int(r["end_streak"]) for r in q)<30, "extended burst 8/20 at 2000")
check(count(sub(b, batch="shuffle"), "pass_at_budget") == 24, "24/40 deterministic permutations")
q = [r for r in sub(a, batch="cross", profile="combo", relay="true") if r["n"] in {"10","13"}]
check(len(q)==40 and sum(int(r["hops"]) for r in q)==40383 and not sum(int(r["accepted"]) for r in q), "40383 relay hops, 0 accepted")

sets = [{r["seed"]: r for r in sub(s, method=m)} for m in (0,2,3)]
assert all(set(rs)=={str(1009+7919*i) for i in range(10000,11000)} for rs in sets)
hold = sub(a, batch="holdout")
assert len(hold) == 1000
bad = sub(hold,pass600="false")
assert len(bad)==8
assert [r["seed"] for r in bad if int(r["strict"])<0]==["85827131"]
assert [r["seed"] for r in bad if float(r["primal"])>.001 and float(r["kkt"])>.001 and int(r["resyncs"])>0]==["80085856","81915145","85827131","86175567"]
assert [r["seed"] for r in bad if int(r["blocked"])>0]==["80798566","81669656"]
assert [r["seed"] for r in bad if int(r["streak"]) in [1,2]]==["83095076","86508165"]
assert sum(float(x["first_kkt"])>.001 and x["pass600"]=="true" for x in clean)==8
print("OK 8 endpoint failures by seed; 8/9 clean early mismatches later passed")
for i, group in enumerate([sub(b,batch="baseline",style="std"),sub(b,batch="baseline",style="ui"),hold]):
    assert count(group, "pass300") == [985,361,400][i]
    for r in group:
        ref = sets[i][r["seed"]]
        assert ref["sent"] == r["sent"] and ref["end_streak"]==r["end_streak"]
        assert ref["final"] == r.get("pass600", r.get("pass_at_budget"))
        assert int(ref["hit"]) == max(0, int(r["strict"]))
assert [sum(int(r["hit"])>0 for r in rs.values()) for rs in sets] == [1000,999,999]
assert [median(int(r["hit"]) for r in rs.values() if int(r["hit"])>0) for rs in sets] == [176,327,321]
for k, exp, pair in [(1,[981,966,992],(15,4)),(30,[894,850,970],(86,10)),(100,[722,609,913],(216,25))]:
    passed=[{seed for seed,r in rs.items() if int(r["end_streak"])>=k} for rs in sets]
    assert [len(g) for g in passed]==exp and (len(passed[2]-passed[0]),len(passed[0]-passed[2]))==pair
    print("OK last", k, exp, "v030 only / standard only",pair)
lost = [r for r in sets[2].values() if int(r["post_fail"])]
assert len(lost)==227 and count(lost,"final")==220
check([sum(int(r[x])>0 for r in lost) for x in ["post_stale_only","post_numeric"]]==[222,7],"post-hit diagnostics")
for k, n, ratio in [("sent",1000,-37.49),("to_hit",999,14.52),("to_stable",999,6.22)]:
    common=[seed for seed in sets[0] if all(int(rs[seed][k])>0 for rs in sets)]
    av=[mean(int(rs[seed][k]) for seed in common) for rs in sets]
    assert len(common)==n and round(100*(av[2]/av[0]-1),2)==ratio
    print("OK", k,n,[round(v,3) for v in av],ratio,"%")
for p, std, ui, kkt, avg in [("mild",100,98,100,63395.54),("severe",0,0,0,76494.31),
                            ("burst",9,0,14,74706.78),("combo",0,0,0,70440.57)]:
    g=sub(l,profile=p,style="ui")
    h=sub(l,profile=p,style="std")
    assert len(g)==len(h)==100 and {r["seed"] for r in g}=={r["seed"] for r in h}
    assert count(g)==ui and count(h)==std and sum(float(r["kkt"])<=.001 for r in g)==kkt
    assert mean(int(r["sent"]) for r in g)==avg and sum(int(r["hops"]) for r in g)==0
    print("OK",p,std,ui,avg)
for p, exp in [("burst",[0,3,18]),("combo",[0,1,1])]:
    actual=[count(sub(c,batch="chord",profile=p,style=k,relay=t)) for k,t in [("same","true"),("sparse","false"),("sparse","true")]]
    check(actual==exp,"chord "+p+" "+str(actual))
if (ROOT.parents[1]/"v030/trials.csv").is_file():
    with (ROOT.parents[1]/"v030/trials.csv").open(encoding="utf-8-sig",newline="") as f:
        index={r["seed"]:r for r in csv.DictReader(f) if r["batch"]=="holdout" and r["method"]=="v030"}
    for r in hold:
        y=index[r["seed"]]
        assert r["sent"]==y["sent"] and r["first"]==y["first"]
        assert math.isclose(float(r["kkt"]),float(y["kkt"])) and (r["pass600"]=="true")==bool(int(y["success"]))
    print("OK 1000 holdout records vs project archive")
if (ROOT/"dense.json").exists():
    d=json.loads((ROOT/"dense.json").read_text(encoding="utf-8-sig"))
    assert d["full"]>128*1024*1024 and d["compact"]<16000
    print("OK replay bytes",d["full"],d["compact"])
print("All checks passed.")
