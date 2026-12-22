"""Rules + careful bot for the level generator (mirror of Core/Sort.swift)."""
import random, copy
KEY=-2   # kind of the key pieces (open padlocked shelves)
RAINBOW=-3   # wild stone: completes any pair
FUSE=8; BANG=3; TAIL=10
def is_triple(row):
    f=[x for x in row if x]; return len(f)==3 and len(set(k for _,k in f if k!=RAINBOW))<=1
def triple_kind(row):
    ks=[x[1] for x in row if x and x[1]!=RAINBOW]; return ks[0] if ks else RAINBOW
COLS=3
def blocked(t): return t['ice']>0 or t.get('lock',0) or t.get('w',0)
def pick_blocked(t): return blocked(t) or t.get('g',0)
def after_triple(sh,t,kind):
    """Shared consequences of a triple on shelf t (mirror of Rules.afterTriple in Sort.swift)."""
    for x in sh:
        if x['ice']>0: x['ice']-=1
    r,c=divmod(t,COLS)
    for n in (t-1 if c>0 else None, t+1 if c<COLS-1 else None, t-COLS, t+COLS):
        if n is not None and 0<=n<len(sh): sh[n]['ch']=[0,0,0]; sh[n]['w']=0
    sh[t]['g']=0; sh[t]['bm']=0
    if kind==KEY:
        for x in sh: x['lock']=0
def tick(sh):
    extra=0
    for x in sh:
        if x.get('bm',0)>0:
            x['bm']-=1
            if x['bm']==0: extra+=BANG; x['bm']=FUSE
    return extra
def sweep(sh):
    sh[:COLS]=[sh[COLS-1]]+sh[:COLS-1]
def magnet(sh,kind):
    """After a rainbow triple: the odd leftovers of that kind fly to the hoard too (keeps every kind in threes)."""
    spots=[(i,None,k) for i,t in enumerate(sh) for k in range(3) if t['f'][k] and t['f'][k][1]==kind]
    spots+=[(i,l,k) for i,t in enumerate(sh) for l in range(len(t['b'])) for k in range(3) if t['b'][l][k] and t['b'][l][k][1]==kind]
    extra=len(spots)%3
    for i,l,k in spots[:extra]:
        if l is None: sh[i]['f'][k]=None; sh[i]['ch'][k]=0
        else: sh[i]['b'][l][k]=None
    for t in sh: t['b']=[l for l in t['b'] if any(l)]
def cage_accepts(t,kind):
    """A cage only lets in what completes its pair (or a rainbow stone). Mirror: Rules.cageAccepts."""
    if not t.get('g') or kind==RAINBOW: return True
    inside={x[1] for x in t['f'] if x and x[1]!=RAINBOW}
    return not inside or inside=={kind}
def only_rainbows(sh):
    ks=[x[1] for t in sh for row in [t['f']]+t['b'] for x in row if x]
    return bool(ks) and all(k==RAINBOW for k in ks)
class S:
    def __init__(s,shelves,noise,calm=2,tail=False):
        s.calm=calm; s.tail=tail; s.mv=0
        s.sh=[{'f':list(x['f']),'b':[list(l) for l in x['b']],'ice':x['ice'],'ch':list(x.get('ch',[0,0,0])),'lock':x.get('lock',0),
               'w':x.get('w',0),'g':x.get('g',0),'bm':x.get('bm',0)} for x in shelves]; s.noise=0; s.max=noise; s.state='p'
    def can_drop(s,i): return s.state=='p' and not blocked(s.sh[i]) and None in s.sh[i]['f']
    def items(s): return sum(sum(1 for x in t['f'] if x)+sum(sum(1 for x in l if x) for l in t['b']) for t in s.sh)
    def step(s,i):
        t=s.sh[i]
        while all(x is None for x in t['f']) and t['b']: t['f']=t['b'].pop(0); t['ch']=[0,0,0]
    def move(s,a,p,to):
        t=s.sh[to]; k=t['f'].index(None); it=s.sh[a]['f'][p]; s.sh[a]['f'][p]=None; t['f'][k]=it
        s.step(a); s.mv+=1
        if is_triple(t['f']):
            kind=triple_kind(t['f']); wild=any(x[1]==RAINBOW for x in t['f']); t['f']=[None]*3; t['ch']=[0,0,0]; s.noise=max(0,s.noise-s.calm)
            after_triple(s.sh,to,kind)
            if wild:
                magnet(s.sh,kind)
                for i in range(len(s.sh)): s.step(i)
            s.step(to)
        else: s.noise=min(s.max,s.noise+1)
        s.noise=min(s.max,s.noise+tick(s.sh))
        if s.tail and s.mv%TAIL==0: sweep(s.sh)
        if s.items()==0 or only_rainbows(s.sh): s.state='won'
        elif s.noise>=s.max: s.state='woke'
        elif not moves(s): s.state='stuck'
    def hint(s):
        fr=[(i,k,s.sh[i]['f'][k][1]) for i in range(len(s.sh)) if not pick_blocked(s.sh[i]) for k in range(3) if s.sh[i]['f'][k] and not s.sh[i]['ch'][k]]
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
# "Light sleep" levels: a busier board (more kinds, one hole fewer) with a tight limit, so the dragon
# visibly stirs in the first ten minutes. Same list as LevelDef.lightSleep in Core/Levels.swift.
LIGHT={8,13,18,23,28,33,38}
def shape(n):
    sh=tame(_shape(n),n)
    if n in LIGHT: sh=(sh[0],sh[1],sh[2]+3,sh[3]-1)+sh[4:]
    return sh
def _shape(n):
    """(rows, cols, kinds, empty front slots, ice shelves, noise margin, hidden, chains, locks)."""
    inch=(n-1)%20+1; boss=inch==20; rest=inch<=3 and n>20
    if n==1: return (2,3,4,6,0,6,0,0,0)
    if n==2: return (2,3,6,5,0,6,0,0,0)
    if n==3: return (3,3,7,5,0,5,0,0,0)
    if n<=6: return (3,3,8+(n-4),4,0,5,0,0,0)
    k=min(14,8+min(6,n//15)+(2 if boss else 0)-(2 if rest else 0))
    ice=0 if n<9 else (1 if inch%3==0 else 0)+(1 if n>60 and inch%5==0 else 0)
    hidden=1 if n>=21 and inch%2==1 else 0
    chains=0 if n<41 else (0 if inch%3==1 else 1+(n>100)+(boss))
    locks=0 if n<61 else (1 if inch%4 in (2,3) or boss else 0)+(1 if n>120 and boss else 0)
    if n>60:
        # at most two obstacle kinds per level, rotating, so boards stay readable on small phones
        mix=[('ice','hidden'),('chains','hidden'),('ice','locks'),('chains','locks'),('ice','chains')][(n//7+inch)%5]
        if boss: mix=('chains','locks')
        if 'ice' not in mix: ice=0
        elif ice==0: ice=1
        if 'hidden' not in mix: hidden=0
        if 'chains' not in mix: chains=0
        elif chains==0: chains=1
        if 'locks' not in mix: locks=0
        elif locks==0: locks=1
    rows=4
    if n>40 and (rest or inch%5==1): rows=3; k=max(7,k-3)   # small deep cabinet: big items, fewer kinds
    margin=5+(2 if rest else 0)+(1 if chains or locks else 0)-(1 if boss else 0)
    return (rows,3,k,6 if n<100 else 5 if n<300 else 4,ice,margin,hidden,chains,locks)
NEW_RULES=['web','bomb','cage','rainbow']
def new_rule(n):
    """The chapter's new rule (levels 81+): sky web, ship bomb, haunted cage, forge rainbow; from 161 every chapter cycles them."""
    if n<=80: return None
    ch=(n-1)//20%8; inch=(n-1)%20+1
    rule=NEW_RULES[ch-4] if n<=160 else NEW_RULES[ch%4]
    if inch==3: return None                       # rest level after the boss
    if inch<=2 or inch==20 or inch%3!=0: return rule
    return None
def has_tail(n): return n%20==0 and n>=40
def tame(sh,n):
    """With a new rule on, keep at most one old obstacle kind so the board stays readable."""
    if not new_rule(n): return sh
    r,c,k,empty,ice,margin,hidden,chains,locks=sh
    old=[x for x,v in (('ice',ice),('hidden',hidden),('chains',chains),('locks',locks)) if v]
    keep=old[:1]
    return (r,c,k,empty,ice if 'ice' in keep else 0,margin+1,hidden if 'hidden' in keep else 0,chains if 'chains' in keep else 0,locks if 'locks' in keep else 0)
def add_rule(shelves,rule,n,rng):
    """Places the new rule on a built board; None when it can't be placed fairly."""
    cells=len(shelves); inch=(n-1)%20+1
    free=lambda q: not shelves[q]['ice'] and not shelves[q]['lock'] and not shelves[q].get('w') and not shelves[q].get('g')
    if rule=='web':
        cand=[q for q in range(cells) if free(q) and any(shelves[q]['f'])]; rng.shuffle(cand)
        for q in cand[:1 if inch<=10 else 2]: shelves[q]['w']=1
    elif rule=='bomb':
        cand=[q for q in range(cells) if free(q) and any(shelves[q]['f'])]; rng.shuffle(cand)
        if not cand: return None
        shelves[cand[0]]['bm']=FUSE
    elif rule=='rainbow':
        # An extra wild stone in an empty front slot (every kind keeps its full threes).
        holes=[(q,k) for q in range(cells) for k in range(3) if shelves[q]['f'][k] is None and free(q)]
        if not holes: return None
        q,k=rng.choice(holes); shelves[q]['f'][k]=(9999,RAINBOW)
    elif rule=='cage':
        # A caged shelf holds a pair of one kind and a free slot, nothing behind: complete the triple to open it.
        cand=[q for q in range(cells) if free(q) and not shelves[q]['b'] and not shelves[q].get('hid')]; rng.shuffle(cand)
        if not cand: return None
        q=cand[0]
        fronts=[(a,k) for a in range(cells) for k in range(3) if a!=q and shelves[a]['f'][k] and shelves[a]['f'][k][1]>=0 and not shelves[a]['ch'][k] and free(a)]
        by={}
        for a,k in fronts: by.setdefault(shelves[a]['f'][k][1],[]).append((a,k))
        pairs=[v for v in by.values() if len(v)>=2]
        if not pairs: return None
        two=rng.choice(pairs)[:2]
        holes=[(a,k) for a in range(cells) for k in range(3) if a!=q and shelves[a]['f'][k] is None and free(a)]
        old=[x for x in shelves[q]['f'] if x]
        moved=[shelves[a]['f'][k] for a,k in two]
        for a,k in two: shelves[a]['f'][k]=None
        spare=[(a,k) for a,k in two]+holes
        if len(spare)<len(old): return None
        for it,(a,k) in zip(old,spare): shelves[a]['f'][k]=it
        shelves[q]['f']=[moved[0],moved[1],None]; shelves[q]['g']=1
    for t in shelves:
        if is_triple(t['f']): return None
        if all(x is None for x in t['f']) and t['b']: return None
    return shelves
def build(sh,rng,n=0):
    b=_build(sh,rng)
    rule=new_rule(n)
    if b is None or not rule: return b
    return add_rule(b,rule,n,rng)
def _build(sh,rng):
    r,c,kn,empty,ice,_,hidden,chains,locks=sh; cells=r*c
    pool=rng.sample(range(16),kn)
    if kn>=10: pool+=pool[:kn//4]
    if locks: pool=pool[:-1]+[KEY]
    bag=[];i=0
    for k in pool:
        for _ in range(3): bag.append((i,k)); i+=1
    rng.shuffle(bag)
    shelves=[{'f':[None]*3,'b':[],'ice':0,'ch':[0,0,0],'lock':0,'hid':0} for _ in range(cells)]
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
    if locks:
        haskey=lambda q: any(x and x[1]==KEY for row in [shelves[q]['f']]+shelves[q]['b'] for x in row)
        cand=[q for q in range(cells) if shelves[q]['ice']==0 and any(shelves[q]['f']) and not haskey(q)]; rng.shuffle(cand)
        if len(cand)<locks: return None
        for q in cand[:locks]: shelves[q]['lock']=1
    if chains:
        cand=[(q,k) for q in range(cells) for k in range(3) if shelves[q]['f'][k] and not blocked(shelves[q])]; rng.shuffle(cand)
        for q,k in cand[:chains]: shelves[q]['ch'][k]=1
    if hidden:
        for q in range(cells):
            if shelves[q]['b'] and rng.random()<0.6: shelves[q]['hid']=1
    return shelves

def key(s): return tuple((tuple(x[1] if x else -1 for x in t['f']), t['ice'], len(t['b']), tuple(t['ch']), t['lock'], t['w'], t['g'], t['bm']) for t in s.sh)
def moves(s):
    out=[]
    for a in range(len(s.sh)):
        if pick_blocked(s.sh[a]): continue
        for k in range(3):
            it=s.sh[a]['f'][k]
            if not it or s.sh[a]['ch'][k]: continue
            for t in range(len(s.sh)):
                if t!=a and s.can_drop(t) and cage_accepts(s.sh[t],it[1]): out.append((a,k,t))
    return out
def score(s,m,rng):
    a,k,t=m; kind=s.sh[a]['f'][k][1]
    src=[x[1] for x in s.sh[a]['f'] if x]; dst=[x[1] for x in s.sh[t]['f'] if x]
    sc=rng.random()*3
    if len(dst)==2 and len(set(k for k in dst+[kind] if k!=RAINBOW))<=1: sc+=100
    elif (kind==RAINBOW or RAINBOW in dst) and len(dst)==1: sc+=20
    elif len(dst)==1 and dst[0]==kind: sc+=25
    elif len(dst)==0: sc+=4
    else: sc-=12
    if len(src)==1 and s.sh[a]['b']: sc+=18
    if src.count(kind)==2: sc-=30          # breaking a pair
    if len(src)==3 and src.count(kind)==1 and len(set(src))==2: sc+=20  # odd one out of a pair
    return sc
def run(shelves,rng,limit=300,calm=2,tail=False):
    s=S(shelves,999,calm,tail); pk=0; seen=set()
    for _ in range(limit):
        if s.state!='p': break
        ms=moves(s)
        if not ms: return None
        ms.sort(key=lambda m:-score(s,m,rng))
        for m in ms[:6]:
            import copy
            # avoid loops: prefer a move leading to unseen state
            a,k,t=m
            snap=([dict(f=list(x['f']),b=[list(l) for l in x['b']],ice=x['ice'],ch=list(x['ch']),lock=x['lock'],w=x['w'],g=x['g'],bm=x['bm']) for x in s.sh],s.noise,s.state,s.mv)
            s.move(a,k,t); kk=key(s)
            if kk not in seen: seen.add(kk); break
            s.sh,s.noise,s.state,s.mv=snap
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
