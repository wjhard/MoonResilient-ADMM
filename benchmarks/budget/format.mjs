export const header =
  'n,channel,seed,method,ticks,rho,cap,peak,first,first_sent,valid,streak,longest,drops,stale_ticks,reason,sent,hops,accepted,reused,postponed,expired,superseded,resyncs,blocked,balance,primal,dual,kkt,last100,edges'
export const methods = ['diverse', 'budget', 'triangles', 'reserve', 'cascade', 'triangle_standard']

export const stabilityHeader =
  header + ',tail_blocked,tail_streak,tail_numeric,tail_partition,bypasses,pruned'
export const scaleMethods = [...methods, 'reroute']
