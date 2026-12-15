"""Aggregate every fixed-budget trial. Missing recovery is never encoded as zero."""
import csv, json, math, statistics as st
from collections import defaultdict
from pathlib import Path
from scipy.stats import t
ROOT=Path(__file__).resolve().parents[1]/"results"
def read(name):
    return [json.loads(line) for line in (ROOT/"raw"/(name+".jsonl")).read_text().splitlines()]
def save(name,rows):
    with (ROOT/"summary"/(name+".csv")).open("w",newline="",encoding="utf-8") as f:
        w=csv.DictWriter(f,fieldnames=rows[0])
        w.writeheader()
        w.writerows(rows)
def wilson(k,n):
    z=1.95996398454
    p=k/n
    center=(p+z*z/(2*n))/(1+z*z/n)
    half=z*math.sqrt(p*(1-p)/n+z*z/(4*n*n))/(1+z*z/n)
    return max(0,center-half),min(1,center+half)
def aggregate():
    trials=read("trials")
    assert len(trials)==json.loads((ROOT/"logs/run.json").read_text())["count"]
    keys=["profile","n","threshold","seed"]
    idx={tuple(r[k] for k in keys)+(r["method"],):r for r in trials}
    assert len(idx)==len(trials)
    data=defaultdict(list)
    for r in trials:
        base=idx[tuple(r[k] for k in keys)+("ADMM",)]
        f=r["frame"]
        assert f["step"]==600 and r["scene"]==base["scene"] and r["config"]["channel"]==base["config"]["channel"]
        assert f["sent"]>=f["received"]+f["lost"]+f["stale"]
        assert not f["converged"] or (f["balance"]<=.001 and f["primal"]<=.001 and f["dual"]<=.001)
        row={k:f[k] for k in ("step","cost","balance","primal","dual","sent","received","lost","stale","latency","switches","unmet","surplus","shortage","quality","saving")}
        row.update({k:r[k] for k in ("ms","rss","gap","box","kkt","first","recovery","peakUnmet","peakShortage")})
        row.update(optimum=r["reference"]["cost"],pairedSaving=1-f["sent"]/base["frame"]["sent"],
                   maxViolation=max(r["box"],f["balance"],f["unmet"],f["surplus"]),success=f["converged"] and r["kkt"]<=.001)
        data[r["profile"],r["n"],r["threshold"],r["method"]].append(row)
    summary=[]
    for key,group in data.items():
        d=dict(zip(["profile","n","threshold","method"],key))
        n=len(group)
        k=sum(v["success"] for v in group)
        d.update(reps=n,success=k,rate=k/n)
        d["wilsonLow"],d["wilsonHigh"]=wilson(k,n)
        for name in group[0]:
            if name=="success":continue
            a=[v[name] for v in group if name not in ("first","recovery") or v[name]>=0]
            if name in ("first","recovery"):d[name+"Count"]=len(a)
            m=st.mean(a) if a else None
            sd=st.stdev(a) if len(a)>1 else None
            h=t.ppf(.975,len(a)-1)*sd/math.sqrt(len(a)) if sd is not None else None
            d[name],d[name+"Sd"]=m,sd
            d[name+"Low"],d[name+"High"]=(m-h,m+h) if h is not None else (None,None)
        summary.append(d)
    save("statistics",summary)
    save("comparison",[{k:d[k] for k in ("profile","n","threshold","method","reps","success","sent","pairedSaving","balance","gap","kkt","ms","recoveryCount","recovery")} for d in summary])
    return summary
if __name__=="__main__":
    print(len(aggregate()),"groups")

