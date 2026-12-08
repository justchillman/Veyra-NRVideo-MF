import ctypes,os,re,subprocess,sys,time,json,collections
from ctypes import wintypes
from pathlib import Path
k=ctypes.WinDLL('kernel32',use_last_error=True)
k.OpenThread.restype=wintypes.HANDLE; k.OpenThread.argtypes=[wintypes.DWORD,wintypes.BOOL,wintypes.DWORD]
k.CreateToolhelp32Snapshot.restype=wintypes.HANDLE
class TE(ctypes.Structure): _fields_=[('dwSize',wintypes.DWORD),('cntUsage',wintypes.DWORD),('th32ThreadID',wintypes.DWORD),('th32OwnerProcessID',wintypes.DWORD),('tpBasePri',wintypes.LONG),('tpDeltaPri',wintypes.LONG),('dwFlags',wintypes.DWORD)]
def tids(pid):
    s=k.CreateToolhelp32Snapshot(4,0); out=[]; e=TE(); e.dwSize=ctypes.sizeof(e)
    ok=k.Thread32First(s,ctypes.byref(e))
    while ok:
        if e.th32OwnerProcessID==pid: out.append(e.th32ThreadID)
        ok=k.Thread32Next(s,ctypes.byref(e))
    k.CloseHandle(s); return out
def tcpu(tid):
    h=k.OpenThread(0x800,False,tid)
    if not h: return None
    try:
        a=[wintypes.FILETIME() for _ in range(4)]
        if not k.GetThreadTimes(h,*[ctypes.byref(x) for x in a]): return None
        v=lambda x:((x.dwHighDateTime<<32)|x.dwLowDateTime)/1e7
        return v(a[2])+v(a[3])
    finally: k.CloseHandle(h)
def tname(tid):
    h=k.OpenThread(0x800,False,tid)
    if not h: return ''
    try:
        p=ctypes.c_wchar_p()
        if k.GetThreadDescription(h,ctypes.byref(p)) >=0 and p.value: return p.value
        return ''
    except Exception: return ''
    finally: k.CloseHandle(h)
r=Path('E:/项目/Veyra/tests/pi-mf-225'); stage=r/'pacing-noconsole-stage'
def run(tag,scenario,content,sec=60,w0=18,w1=48):
    out=r/'thr'/tag; out.mkdir(parents=True,exist_ok=True)
    e=os.environ.copy(); e.update(VEYRA_TEST_PACING_FULLSCREEN='1',VEYRA_TEST_SCANOUT_LOG=str(out/'scanout.csv'),VEYRA_LOCAL_DATA_DIR=str(out/'profile'),TEMP=str(out/'tmp'),TMP=str(out/'tmp'),VEYRA_VERBOSE_FRAME_LOGS='0')
    (out/'tmp').mkdir(exist_ok=True)
    if content: e['VEYRA_TEST_PACING_CONTENT']=content
    f=(out/'stdout.txt').open('wb')
    p=subprocess.Popen([str(stage/'veyra_presentation_pacing_tests.exe'),'unused',str(out),'-1','2','2',str(sec),scenario],cwd=stage,env=e,stdout=f,stderr=subprocess.STDOUT)
    time.sleep(w0); t0=time.time(); a={t:tcpu(t) for t in tids(p.pid)}
    time.sleep(w1-w0); t1=time.time(); b={t:tcpu(t) for t in tids(p.pid)}; names={t:tname(t) for t in b}
    p.wait(timeout=200); f.close()
    log=(out/'engine.log').read_text(encoding='utf8',errors='replace') if (out/'engine.log').exists() else ''
    tags=collections.defaultdict(collections.Counter)
    for m in re.finditer(r't=(\d+) \[[A-Z]+ *\] \[([^\]]+)\]',log): tags[int(m.group(1))][m.group(2)]+=1
    dt=t1-t0; rows=[]
    for t,v in b.items():
        if v is None: continue
        d=v-(a.get(t) or 0.0)
        if d>0.002: rows.append((d/dt*100,t,names.get(t,''),','.join(x for x,_ in tags[t].most_common(3))))
    rows.sort(reverse=True)
    tot=sum(x[0] for x in rows)
    res={'tag':tag,'scenario':scenario,'content':content,'windowSec':round(dt,1),'totalCorePct':round(tot,1),'threads':[{'corePct':round(c,2),'tid':t,'name':n,'logTags':g} for c,t,n,g in rows[:12]]}
    (out/'threads.json').write_text(json.dumps(res,indent=1,ensure_ascii=False)); return res
if __name__=='__main__':
    for tag,sc,ct in [('mf-60to30','capture-llano-mf-vfg','60to30'),('ds-60to30','capture-llano-dshow-vfg','60to30'),('mf-transport','capture-llano-mf-vfg',''),('ds-transport','capture-llano-dshow-vfg','')]:
        r_=run(tag,sc,ct); print(json.dumps(r_,ensure_ascii=False),flush=True); time.sleep(5)
