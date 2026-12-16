"""Rules + careful bot for the level generator (mirror of Core/Sort.swift)."""
import random, copy
def is_triple(row):
    f=[x for x in row if x]; return len(f)==3 and len(set(k for _,k in f))==1
class S:
    def __init__(s,shelves,noise):
        s.sh=[{'f':list(x['f']),'b':[list(l) for l in x['b']],'ice':x['ice']} for x in shelves]; s.noise=0; s.max=noise; s.state='p'
    def can_drop(s,i): return s.state=='p' and s.sh[i]['ice']==0 and None in s.sh[i]['f']
    def items(s): return sum(sum(1 for x in t['f'] if x)+sum(sum(1 for x in l if x) for l in t['b']) for t in s.sh)
    def step(s,i):
        t=s.sh[i]
        while all(x is None for x in t['f']) and t['b']: t['f']=t['b'].pop(0)
    def move(s,a,p,to):
        t=s.sh[to]; k=t['f'].index(None); it=s.sh[a]['f'][p]; s.sh[a]['f'][p]=None; t['f'][k]=it
        s.step(a)
        if is_triple(t['f']):
            t['f']=[None]*3; s.noise=max(0,s.noise-2)
            for x in s.sh:
                if x['ice']>0: x['ice']-=1
            s.step(to)
        else: s.noise=min(s.max,s.noise+1)
        if s.items()==0: s.state='won'
        elif s.noise>=s.max: s.state='woke'
        elif not any(x['ice']==0 and None in x['f'] for x in s.sh): s.state='stuck'
    def hint(s):
        fr=[(i,k,s.sh[i]['f'][k][1]) for i in range(len(s.sh)) if s.sh[i]['ice']==0 for k in range(3) if s.sh[i]['f'][k]]
        cnt=lambda i: sum(1 for x in s.sh[i]['f'] if x)
        for i in range(len(s.sh)):
            if not s.can_drop(i): continue
            f=[x for x in s.sh[i]['f'] if x]
            if len(f)==2 and f[0][1]==f[1][1]:
                for a,k,kind in fr:
                    if kind==f[0][1] and a!=i: return (a,k,i)
        for i in range(len(s.sh)):
            if not s.can_drop(i): continue
            f=[x for x in s.sh[i]['f'] if x]
            if len(f)==1:
                for a,k,kind in fr:
                    if kind==f[0][1] and a!=i and cnt(a)!=2: return (a,k,i)
        for a,k,kind in fr:
            if cnt(a)==1 and s.sh[a]['b']:
                for t in range(len(s.sh)):
                    if t!=a and s.can_drop(t): return (a,k,t)
        for a,k,kind in fr:
            for t in range(len(s.sh)):
                if t!=a and s.can_drop(t): return (a,k,t)
        return None
def shape(n):
    inch=(n-1)%20+1; boss=inch==20
    if n==1: return (2,3,4,6,0,6)
    if n==2: return (2,3,6,5,0,6)
    if n==3: return (3,3,7,5,0,5)
    if n<=6: return (3,3,8+(n-4),4,0,5)
    k=min(16,9+n//6+(2 if boss else 0)); ice=0 if n<8 else (1 if inch%3==0 else 0)+(1 if n>40 and inch%4==0 else 0)
    return (4,3,k,max(3,5-n//25),ice,2 if boss else (4 if n<20 else 3))
def build(sh,rng):
    r,c,kn,empty,ice,_=sh; cells=r*c
    pool=rng.sample(range(16),kn)
    if kn>=10: pool+=pool[:kn//4]
    bag=[];i=0
    for k in pool:
        for _ in range(3): bag.append((i,k)); i+=1
    rng.shuffle(bag)
    shelves=[{'f':[None]*3,'b':[],'ice':0} for _ in range(cells)]
    slots=[(a,b) for a in range(cells) for b in range(3)]; rng.shuffle(slots)
    for a,b in slots[:min(cells*3-empty,len(bag))]: shelves[a]['f'][b]=bag.pop()
    j=rng.randrange(cells)
    while bag:
        take=min(len(bag),2 if len(bag)==4 else rng.randint(2,3)); layer=[None]*3; pos=[0,1,2]; rng.shuffle(pos)
        for _ in range(take): layer[pos.pop()]=bag.pop()
        shelves[j]['b'].append(layer); j=(j+1+rng.randrange(2))%cells
    for s in shelves:
        if is_triple(s['f']) or any(is_triple(l) for l in s['b']): return None
    for s in shelves:
        if all(x is None for x in s['f']) and s['b']: s['f']=s['b'].pop(0)
    if ice:
        cand=[q for q in range(cells) if any(shelves[q]['f'])]; rng.shuffle(cand)
        for q in cand[:ice]: shelves[q]['ice']=2+rng.randint(0,1)
    return shelves

def key(s): return tuple((tuple(x[1] if x else -1 for x in t['f']), t['ice'], len(t['b'])) for t in s.sh)
def moves(s):
    out=[]
    for a in range(len(s.sh)):
        if s.sh[a]['ice']: continue
        for k in range(3):
            it=s.sh[a]['f'][k]
            if not it: continue
            for t in range(len(s.sh)):
                if t!=a and s.can_drop(t): out.append((a,k,t))
    return out
def score(s,m,rng):
    a,k,t=m; kind=s.sh[a]['f'][k][1]
    src=[x[1] for x in s.sh[a]['f'] if x]; dst=[x[1] for x in s.sh[t]['f'] if x]
    sc=rng.random()*3
    if len(dst)==2 and dst[0]==dst[1]==kind: sc+=100
    elif len(dst)==1 and dst[0]==kind: sc+=25
    elif len(dst)==0: sc+=4
    else: sc-=12
    if len(src)==1 and s.sh[a]['b']: sc+=18
    if src.count(kind)==2: sc-=30          # breaking a pair
    if len(src)==3 and src.count(kind)==1 and len(set(src))==2: sc+=20  # odd one out of a pair
    return sc
def run(shelves,rng,limit=300):
    s=S(shelves,999); pk=0; seen=set()
    for _ in range(limit):
        if s.state!='p': break
        ms=moves(s)
        if not ms: return None
        ms.sort(key=lambda m:-score(s,m,rng))
        for m in ms[:6]:
            import copy
            # avoid loops: prefer a move leading to unseen state
            a,k,t=m
            snap=([dict(f=list(x['f']),b=[list(l) for l in x['b']],ice=x['ice']) for x in s.sh],s.noise,s.state)
            s.move(a,k,t); kk=key(s)
            if kk not in seen: seen.add(kk); break
            s.sh,s.noise,s.state=snap
        else:
            s.move(*ms[0])
        pk=max(pk,s.noise)
    return pk if s.state=='won' else None
def peak_and_path(shelves,seed):
    rng=random.Random(seed); best=None
    for r in range(4):
        p=run(shelves,rng)
        if p is not None and (best is None or p<best): best=p
    return best
