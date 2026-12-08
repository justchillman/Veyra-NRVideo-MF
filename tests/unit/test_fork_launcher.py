"""Exercise the actual fork launcher with an inert child, on Windows.

Usage: python test_fork_launcher.py LAUNCHER_EXE CHILD_EXE
Build ForkLauncherTestChild.cpp with MSVC; never point this at a real package.
"""
import hashlib, json, os, shutil, subprocess, sys, tempfile
from pathlib import Path
if len(sys.argv) != 3:
    raise SystemExit('usage: test_fork_launcher.py LAUNCHER_EXE CHILD_EXE')
launcher=Path(sys.argv[1]).resolve(strict=True)
child=Path(sys.argv[2]).resolve(strict=True)
with tempfile.TemporaryDirectory(prefix='veyra-fork-launcher-') as d:
    root=Path(d); app=root/'app'; app.mkdir()
    shutil.copy2(launcher,root/'Veyra.exe'); shutil.copy2(child,app/'veyra_qml_ui.exe')
    (root/'portable-package.txt').write_bytes(b'VEYRA_PORTABLE_V1\nNVIDIA\n')
    (root/'current-version.txt').write_bytes(b'2.2.5\n2.2.4\n')
    for folder in ('versions/2.2.5','rollback','updates'):
        (root/folder).mkdir(parents=True)
    shutil.copy2(child,root/'versions/2.2.5/veyra_qml_ui.exe')
    shutil.copy2(child,root/'rollback/veyra_qml_ui.exe')
    (root/'updates/pending.json').write_bytes(b'untouched staged update')
    (root/'app/old-unused.dll').write_bytes(b'untouched extra DLL')
    (root/'Veyra.exe.old').write_bytes(b'untouched old launcher')
    rows=[{'path':'veyra_qml_ui.exe','size':child.stat().st_size}]
    rows += [{'path':f'allowed-{i}.dll','size':1} for i in range(60)]
    (app/'package-manifest.json').write_text(json.dumps({'version':'2.2.5','gpuPackage':'NVIDIA','files':rows}),encoding='utf8')
    protected=[root/'current-version.txt',root/'updates/pending.json',root/'app/old-unused.dll',root/'Veyra.exe.old',root/'rollback/veyra_qml_ui.exe']
    before={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
    for code in (0,43):
        log=root/f'child-{code}.txt'; env=os.environ.copy()
        env.update(FORK_TEST_CHILD_LOG=str(log), FORK_TEST_EXIT=str(code))
        p=subprocess.run([str(root/'Veyra.exe'),'--data-dir',str(root/f'profile-{code}')],env=env,timeout=20)
        assert p.returncode==(0 if code==0 else 1), (code,p.returncode)
        lines=log.read_text(encoding='utf-8').splitlines()
        assert Path(lines[0]).parent==app,(code,lines)
        assert lines[1]=='--managed-portable',lines
        after={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in protected}
        assert before==after,(code,before,after)
        print('PASS exit',code,'runs stable app; stale rollback/update and extra files unchanged')
