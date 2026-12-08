import importlib.util,json,os,statistics,subprocess,sys,time
from pathlib import Path
r=Path('E:/项目/Veyra/tests/pi-mf-225'); stage=r/'pacing-noconsole-stage'; root=r/'ab-final'
spec=importlib.util.spec_from_file_location('gate','E:/LowLatencyCaptureCard/Veyra-NRVideo-MF/scripts/acceptance/frame-pacing-60hz-gate.py')
import sys as _s; _s.path.insert(0,'E:/LowLatencyCaptureCard/Veyra-NRVideo-MF/scripts/acceptance')
gate=importlib.util.module_from_spec(spec); spec.loader.exec_module(gate)
import ctypes
from ctypes import wintypes
k=ctypes.WinDLL('kernel32',use_last_error=True)
k.OpenProcess.restype=wintypes.HANDLE
def cpu_seconds(pid):
    h=k.OpenProcess(0x1000,False,pid)
    if not h: return None
    try:
        a,b,c,d=(wintypes.FILETIME(),wintypes.FILETIME(),wintypes.FILETIME(),wintypes.FILETIME())
        if not k.GetProcessTimes(h,ctypes.byref(a),ctypes.byref(b),ctypes.byref(c),ctypes.byref(d)): return None
        v=lambda x:((x.dwHighDateTime<<32)|x.dwLowDateTime)/1e7
        return v(c)+v(d)
    finally: k.CloseHandle(h)
SEC=60; SKIP=15.0
def sys_times():
    a,b,c=(wintypes.FILETIME(),wintypes.FILETIME(),wintypes.FILETIME())
    k.GetSystemTimes(ctypes.byref(a),ctypes.byref(b),ctypes.byref(c))
    v=lambda x:((x.dwHighDateTime<<32)|x.dwLowDateTime)
    return v(a),v(b)+v(c),v(b)   # idle, kernel+user(kernel includes idle)->handled below
def sys_busy_pct(s0,s1):
    idle=s1[0]-s0[0]; total=s1[1]-s0[1]
    return 100*(1-idle/total)
def one(tag,scenario):
    out=root/tag; out.mkdir(parents=True,exist_ok=True)
    e=os.environ.copy()
    e.update(VEYRA_TEST_PACING_CONTENT='60to30',VEYRA_TEST_PACING_FULLSCREEN='1',VEYRA_TEST_SCANOUT_LOG=str(out/'scanout.csv'),VEYRA_LOCAL_DATA_DIR=str(out/'profile'),TEMP=str(out/'tmp'),TMP=str(out/'tmp'))
    (out/'tmp').mkdir(exist_ok=True)
    f=(out/'stdout.txt').open('wb')
    p=subprocess.Popen([str(stage/'veyra_presentation_pacing_tests.exe'),'unused',str(out),'-1','2','2',str(SEC),scenario],cwd=stage,env=e,stdout=f,stderr=subprocess.STDOUT)

    # sample CPU only during the measurement window: start after 12s warm-up
    time.sleep(SKIP-3)
    pm=None
    if os.environ.get('VEYRA_AB_PRESENTMON'):
        pm=subprocess.Popen([os.environ['VEYRA_AB_PRESENTMON'],'--process_id',str(p.pid),'--output_file',str(out/'presentmon.csv'),'--v2_metrics','--no_console_stats','--timed','38','--terminate_after_timed','--session_name','VeyraAB','--stop_existing_session'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    cpu0=cpu_seconds(p.pid); t0=time.time(); sy0=sys_times()
    deadline=time.time()+SEC-(SKIP-3)-5
    while time.time()<deadline and p.poll() is None: time.sleep(0.5)
    cpu_pct=None
    sy1=sys_times()
    c1=cpu_seconds(p.pid) if p.poll() is None else None
    if c1 is not None and cpu0 is not None: cpu_pct=100*(c1-cpu0)/(time.time()-t0)/(os.cpu_count() or 1)
    p.wait(timeout=180); f.close()
    if pm:
        try: pm.wait(timeout=30)
        except Exception: pm.kill()
    qf,P,S=gate.parse_scanout_csv(out/'scanout.csv')
    sc=gate.analyze_real_scanout(P,S,qf,SKIP)
    rows=[l.split(',') for l in (out/'capture-snapshots.csv').read_text().splitlines()[1:] if l]
    # use rows after the same warm-up window
    rows=[x for x in rows if int(x[0])>=int(rows[0][0])+int(SKIP*1e7)] if rows else rows
    age=[float(x[10]) for x in rows]; p95=[float(x[11]) for x in rows]
    sub=[float(x[9]) for x in rows]
    res=dict(tag=tag,exit=p.returncode,scanout=sc,
        dropped=int(rows[-1][2])-int(rows[0][2]) if rows else None,
        received=int(rows[-1][1])-int(rows[0][1]) if rows else None,
        captureAgeMeanMs=round(statistics.mean(age),2) if age else None, captureAgeP95Ms=round(statistics.mean(p95),2) if p95 else None,
        submitFpsMean=round(statistics.mean(sub),2) if sub else None, cpuPctOfAllThreads=round(cpu_pct,2) if cpu_pct is not None else None,systemBusyPct=round(sys_busy_pct(sy0,sy1),2))
    if pm and (out/'presentmon.csv').exists():
        import csv
        rows=list(csv.DictReader(open(out/'presentmon.csv',encoding='utf8',errors='replace')))
        def col(*names):
            for n in names:
                if rows and n in rows[0]: return [float(r[n]) for r in rows if r.get(n) not in ('','NA',None)]
            return []
        until=col('DisplayLatency','MsUntilDisplayed'); btw=col('DisplayedTime','MsBetweenDisplayChange'); api=col('FrameTime','MsInPresentAPI')
        pctl=lambda v,q:round(sorted(v)[int(q*(len(v)-1))],3) if v else None
        res['presentmon']={'rows':len(rows),'displayLatencyP50':pctl(until,.5),'displayLatencyP95':pctl(until,.95),'displayedTimeP50':pctl(btw,.5),'displayedTimeP99':pctl(btw,.99),'frameTimeP50':pctl(api,.5),'frameTimeP99':pctl(api,.99),'modes':sorted({r.get('PresentMode','?') for r in rows}),'cols':list(rows[0].keys())[:40] if rows else []}
    (out/'result.json').write_text(json.dumps(res,indent=1))
    print(json.dumps(res),flush=True)
    return res
if __name__=='__main__':
    order=[('mf1','capture-llano-mf-vfg'),('ds1','capture-llano-dshow-vfg'),('ds2','capture-llano-dshow-vfg'),('mf2','capture-llano-mf-vfg'),('mf3','capture-llano-mf-vfg'),('ds3','capture-llano-dshow-vfg')]
    for tag,sc in order:
        one(tag,sc); time.sleep(5)
