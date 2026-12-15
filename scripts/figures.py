"""Plot only observations. Run after analyze.py."""
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from analyze import ROOT,read,aggregate

plt.rcParams.update({"font.family":"DejaVu Sans","font.size":9,"axes.spines.top":False,
    "axes.spines.right":False,"axes.edgecolor":"#bac6ce","axes.labelcolor":"#243754",
    "text.color":"#203651","axes.titleweight":"bold","xtick.color":"#405570",
    "ytick.color":"#405570","legend.frameon":False,"pdf.fonttype":42,"svg.fonttype":"none",
    "svg.hashsalt":"mr","axes.axisbelow":True})
colors=["#325694","#D67618","#008578"]
methods=["ADMM","ET","Adaptive"]
labels=["ADMM","ET-ADMM","Adaptive ET"]
def chart(title,sub,w=8,h=4):
    fig,ax=plt.subplots(figsize=(w,h))
    fig.subplots_adjust(left=.115,bottom=.17,top=.78,right=.965)
    fig.text(.055,.915,title,fontsize=14,weight="bold")
    fig.text(.055,.845,sub,color="#526782")
    ax.grid(axis="y",color="#e5ecf0")
    return fig,ax
def save(fig,name):
    for fmt in ("png","svg","pdf"):
        fig.savefig(ROOT/"figures"/(name+"."+fmt),dpi=300,bbox_inches="tight",pad_inches=.14)
    plt.close(fig)
def legend(ax):
    ax.legend(ncol=3,loc="upper center",bbox_to_anchor=(.5,-.21))
stats=aggregate()
traces=read("traces")
def group(prof,m,n=6,l=.02):
    return next(d for d in stats if (d["profile"],d["method"],d["n"],d["threshold"])==(prof,m,n,l))
fig,ax=chart("Price consensus under mild impairment","Seed 1009   /   10% loss and 0–1 tick delay   /   residuals below 10⁻¹² drawn at the floor")
for j,m in enumerate(methods):
    vals=[max(r["primal"],1e-12) for r in traces if r["profile"]=="mild" and r["method"]==m]
    ax.semilogy(range(1,len(vals)+1),vals,color=colors[j],label=labels[j],lw=1.55)
ax.axhline(.001,ls=":",color="#728095")
ax.set(xlabel="Simulation tick",ylabel="Primal residual")
legend(ax)
save(fig,"convergence")
profiles=["mild","severe","burst","delay","recovery"]
for name,title,sub,field,ylabel in [
    ("communication","Messages sent over 600 ticks","Mean of 30 seeds   /   retries included   /   disabled edges send nothing","sent","Directed sends"),
    ("objective","Absolute deviation from the central cost","All 30 seeds, including infeasible iterates   /   lower cost alone does not imply an improvement","gap","Mean |cost − optimum|"),
    ("monte-carlo","Global success at the final tick","30 seeds per condition   /   95% Wilson intervals   /   global mode, residuals and KKT ≤ 0.001","rate","Success probability"),
    ("recovery","Time to sustained convergence after repair","Conditional means   /   labels show recovered runs out of 30   /   repair at tick 160","recovery","Ticks since repair")]:
    fig,ax=chart(title,sub)
    cases=profiles if name!="recovery" else ["outage","recovery","anomaly"]
    x=np.arange(len(cases))
    for j,m in enumerate(methods):
        g=[group(p,m) for p in cases]
        y=np.array([d[field] for d in g])
        pos=x+.24*(j-1)
        if field=="rate":
            err=np.array([[max(0,d["rate"]-d["wilsonLow"]) for d in g],[max(0,d["wilsonHigh"]-d["rate"]) for d in g]])
            ax.errorbar(pos,y,yerr=err,fmt="o",color=colors[j],capsize=4,label=labels[j])
            ax.set_ylim(-.05,1.07)
        elif field=="gap":
            ax.scatter(pos,y,color=colors[j],s=44,marker=["o","s","D"][j],label=labels[j])
            ax.set_yscale("log")
        else:
            bars=ax.bar(pos,y,.21,color=colors[j],label=labels[j],yerr=[d[field+"High"]-d[field] for d in g],error_kw={"ecolor":"#213654","capsize":2})
            if field=="recovery":
                ax.bar_label(bars,labels=[str(d["recoveryCount"])+"/30" for d in g],padding=4,fontsize=8)
                ax.set_ylim(0,460)
    ax.set_xticks(x,[p.capitalize() for p in cases])
    ax.set_ylabel(ylabel)
    legend(ax)
    save(fig,name)
for name,title,sub,field,xlabel,ylabel,xx in [
    ("scale","Simulation time by ring size","Mean and 95% t intervals   /   5 repetitions   /   600 ticks, including telemetry, regardless of convergence","ms","Resource nodes","Elapsed time (ms)",[5,10,20,50,100]),
    ("sensitivity","Event threshold and message volume","Mild impairment   /   30 seeds   /   same channel draws for every threshold","sent","Initial price threshold","Directed sends",[0,.002,.01,.02,.05,.2])]:
    fig,ax=chart(title,sub)
    for j,m in enumerate(methods):
        if name=="sensitivity" and j==0: continue
        g=[group("scale",m,n=k) if name=="scale" else group("mild",m,l=k) for k in xx]
        ax.errorbar(range(len(g)),[d[field] for d in g],yerr=[d[field+"High"]-d[field] for d in g],
            lw=1.6,marker=["o","s","D"][j],capsize=3,label=labels[j],color=colors[j])
    ax.set_xticks(range(len(xx)),xx)
    ax.set(xlabel=xlabel,ylabel=ylabel)
    legend(ax)
    save(fig,name)
for name,title,unit in [("virtual_power_plant","Generation and battery dispatch","kW"),("edge_resource_allocation","Fractional compute placement","vCPU"),("industrial_iot","Industrial bandwidth assignment","Mbps")]:
    frames=read(name)
    f=frames[-1]
    nodes=f["nodes"]
    fig,ax=chart(title,"Tick 600   /   vertical lines show node bounds   /   a negative lower bound allows charging")
    x=np.arange(len(nodes))
    ax.vlines(x,[n["lo"] for n in nodes],[n["hi"] for n in nodes],color="#ced8e2",lw=6)
    ax.scatter(x,[n["x"] for n in nodes],label="Allocation",color=colors[2],s=48,zorder=3)
    ax.scatter(x,[n["demand"] for n in nodes],label="Demand share",color=colors[1],marker="D",s=32,zorder=4)
    ax.set_xticks(x)
    ax.set(xlabel="Node ID",ylabel=unit)
    legend(ax)
    save(fig,name)
fig,axes=plt.subplots(1,4,figsize=(10.2,3))
fig.suptitle("Industrial access chain   /   connectivity through a fault sequence",weight="bold",fontsize=13)
for ax,tick in zip(axes,[1,101,150,600]):
    f=frames[tick-1]
    xy=np.array([(i%5 if i<5 else 9-i,1 if i<5 else 0) for i in range(10)])
    for e in f["edges"]:
        a,b=xy[e["a"]],xy[e["b"]]
        ax.plot(*zip(a,b),color="#5c7b8a" if e["active"] else "#d6b3a6",lw=2,ls="-" if e["active"] else ":")
    groups=sorted(set(n["cluster"] for n in f["nodes"]))
    for n,(x,y) in zip(f["nodes"],xy):
        c=colors[groups.index(n["cluster"])%3] if len(groups)<10 else "#65798b"
        if not n["online"]:c="#a73339"
        ax.scatter(x,y,color=c,s=290,zorder=3)
        ax.text(x,y,str(n["id"]),ha="center",va="center",color="white",zorder=4)
    ax.set(xlim=(-.55,4.55),ylim=(-.6,1.6))
    ax.set_title(f"Tick {tick} · {f['mode']}",fontsize=10)
    ax.axis("off")
fig.text(.5,.02,"Dotted links are inactive. Red marks a quarantined endpoint. Grey nodes run independently.",ha="center")
save(fig,"topology")

