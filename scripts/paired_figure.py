"""Plot the paired endpoints. Requires Matplotlib, no production dependencies."""
from pathlib import Path
import csv
import matplotlib
matplotlib.use('Agg')
from matplotlib import pyplot as plt

root = Path(__file__).resolve().parents[1] / 'results' / 'v020'
with (root / 'summary.csv').open(encoding='utf8') as stream:
    data = {(r['method'],r['profile']):r for r in csv.DictReader(stream) if r['count']=='200'}
profiles = ['mild','severe','burst','recovery']
fig, axes = plt.subplots(1,2,figsize=(12.8,5.5))
fig.subplots_adjust(left=.12,right=.954,top=.755,bottom=.18,wspace=.28)
fig.text(.04,.90,'Allocation under communication faults',size=19,weight='bold',color='#14374a')
fig.text(.04,.83,'6-node ring    /    600 ticks    /    200 paired seeds per condition',size=11,color='#496176')
for method,label,color,symbol,dy in [
        ('standard','Standard ADMM','#526480','s',-.21),
        ('previous','Adaptive 0.1','#c85514','D',0),
        ('adaptive','Adaptive 0.2','#007b67','o',.21)]:
    for axis in axes:
        for index,profile in enumerate(profiles):
            r=data[method,profile]
            y=index+dy
            if axis is axes[0]:
                x=100*int(r['passed'])/int(r['count'])
                right=100*float(r['wilsonHigh'])
                axis.plot([100*float(r['wilsonLow']),right],[y,y],color=color,lw=1.5)
                text=f'{x:g}%'
            else:
                right=x=float(r['sent'])
                text=f'{x:,.0f}'
            axis.scatter([x],[y],label=label if index==0 else None,s=44,color=color,marker=symbol,zorder=3)
            axis.annotate(text,(right,y),xytext=(7,0),textcoords='offset points',
                          va='center',color=color,fontsize=9)
for i,ax in enumerate(axes):
    ax.spines[:].set_visible(False)
    ax.set_yticks(range(4),['Mild','Severe','Burst','Rejoin'] if i==0 else ['']*4)
    ax.set_ylim(3.48,-.48)
    ax.set_xlim((-3,119) if i==0 else (0,8400))
    ax.set_xticks([0,25,50,75,100] if i==0 else [0,2000,4000,6000,8000])
    ax.tick_params(length=0,colors='#496176',pad=7)
    ax.grid(axis='x',color='#dfe7ee',lw=.8)
    ax.set_axisbelow(True)
    ax.set_title(['Success (%) with 95% Wilson intervals','Mean directed sends, including failures'][i],
                 loc='left',fontsize=12,weight='bold',color='#14374a',pad=12)
fig.legend(*axes[0].get_legend_handles_labels(),ncol=3,frameon=False,loc='lower center',bbox_to_anchor=(.5,.02))
fig.savefig(root/'paired.png',dpi=300)
fig.savefig(root/'paired.pdf',metadata={'CreationDate':None})
if __name__=='__main__' and '--preview' in __import__('sys').argv:
    fig.savefig(root.parent.parent/'_build'/'paired-proof.png',dpi=80)
