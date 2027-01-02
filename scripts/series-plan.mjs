// Balanced AB / BA order. All labels have the same byte length.
export function plan(id) {
  if (!/^[a-zA-Z0-9_-]{6,36}$/.test(id)) throw Error('Use a new 6-36 character trial ID')
  const trials = []
  const profiles = ['clean', 'delay', 'loss', 'burst', 'clean']
  for (let repeat=0; repeat<2; repeat++) {
    for (let k=0; k<profiles.length; k++) {
      for (const compact of (repeat+k)%2 ? [true,false] : [false,true]) {
        const index = trials.length
        trials.push({ experiment:id+'-'+String(index+1).padStart(2,'0'),
          profile:profiles[k], compact, pair:Math.floor(index/2)+1 })
      }
    }
  }
  return trials
}

export function quantile(values, p) {
  const sorted = [...values].sort((a,b)=>a-b)
  return sorted[Math.ceil(p*sorted.length)-1]
}
