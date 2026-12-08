import importlib.util,os,time,json
spec=importlib.util.spec_from_file_location('ab','E:/项目/Veyra/tests/pi-mf-225/ab-compare3.py'); ab=importlib.util.module_from_spec(spec); spec.loader.exec_module(ab)
spec2=importlib.util.spec_from_file_location('la','E:/项目/Veyra/tests/pi-mf-225/lat-analyze.py'); la=importlib.util.module_from_spec(spec2); spec2.loader.exec_module(la)
ab.root=ab.Path('E:/项目/Veyra/tests/pi-mf-225/lat-final')
os.environ.pop('VEYRA_AB_PRESENTMON',None)
os.environ['VEYRA_TEST_PACING_TRACE']='1'
cfg={'mfnv12':('capture-llano-mf-vfg','3840x2160:NV12'),'mfmjpeg':('capture-llano-mf-vfg','3840x2160:MJPEG'),'dsmjpeg':('capture-llano-dshow-vfg','3840x2160:MJPEG')}
rounds=[['mfnv12','dsmjpeg','mfmjpeg'],['dsmjpeg','mfmjpeg','mfnv12']]
for i,rd in enumerate(rounds,1):
    for c in rd:
        sc,mode=cfg[c]; tag=f'{c}-{i}'
        os.environ['VEYRA_TEST_CAPTURE_MODE']=mode
        os.environ['VEYRA_TEST_CAPTURE_TS_LOG']=str(ab.root/tag/'ts.csv')
        (ab.root/tag).mkdir(parents=True,exist_ok=True)
        r=ab.one(tag,sc)
        lat=la.analyze(ab.root/tag,warm_s=12.0)
        (ab.root/tag/'latency.json').write_text(json.dumps(lat,indent=1))
        print('LAT',tag,json.dumps(lat),flush=True); time.sleep(5)
