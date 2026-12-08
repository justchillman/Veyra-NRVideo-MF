import csv,statistics as st,sys
from pathlib import Path
def analyze(run,warm_s=15.0):
    ts={}
    for r in csv.DictReader(open(run/'ts.csv',encoding='utf8')):
        ts[int(r['arrivalHost'])]=int(r['deviceHost'])
    rows=[]
    for line in open(run/'frame-trace.csv',encoding='utf8'):
        if line.startswith('#') or line.startswith('event,'): continue
        rows.append(line.rstrip('\n').split(','))
    hdr=next(l for l in open(run/'frame-trace.csv',encoding='utf8') if l.startswith('event,')).strip().split(',')
    ix={n:i for i,n in enumerate(hdr)}
    pres=[r for r in rows if r[0]=='Present']
    t0=min(int(r[ix['host']]) for r in pres)
    d2a=[];a2p=[];d2p=[];n=0;matched=0;gen=0
    for r in pres:
        if int(r[ix['host']])<t0+int(warm_s*1e7): continue
        if r[ix['frameKind']]!='real': gen+=1; continue
        n+=1
        arr=int(r[ix['arrivalHost']]); pe=int(r[ix['presentEndHost']]); dev=ts.get(arr)
        a2p.append((pe-arr)/1e4)
        if dev and dev>0:
            matched+=1; d2a.append((arr-dev)/1e4); d2p.append((pe-dev)/1e4)
    q=lambda v,p:round(sorted(v)[int(p*(len(v)-1))],2) if v else None
    return dict(realFrames=n,matched=matched,generatedFrames=gen,
        deviceToCallbackP50=q(d2a,.5),deviceToCallbackP95=q(d2a,.95),
        callbackToPresentReturnP50=q(a2p,.5),callbackToPresentReturnP95=q(a2p,.95),
        deviceToPresentReturnP50=q(d2p,.5),deviceToPresentReturnP95=q(d2p,.95))
if __name__=='__main__':
    for p in sys.argv[1:]: print(p,analyze(Path(p),warm_s=1.0))
