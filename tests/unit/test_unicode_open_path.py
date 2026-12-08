"""Windows acceptance check: media paths with non-ASCII characters must open.

Usage: python test_unicode_open_path.py PLAYER_EXE SAMPLE_MEDIA
Run PLAYER_EXE from a complete, disposable staged app directory. Requires a GPU/display.
"""
import os, shutil, subprocess, sys, tempfile
from pathlib import Path

if len(sys.argv) != 3:
    raise SystemExit(__doc__)
exe, media = Path(sys.argv[1]).resolve(strict=True), Path(sys.argv[2]).resolve(strict=True)
cases = {'ascii': ('a', 'video.mp4'), 'cn-dir': ('项目', 'video.mp4'),
         'cn-file': ('a', '视频.mp4'), 'cn-both': ('项目', '视频.mp4')}
failed = []
with tempfile.TemporaryDirectory(prefix='veyra-unicode-') as tmp:
    for name, (folder, filename) in cases.items():
        root = Path(tmp) / name
        target = root / 'media' / folder / filename
        target.parent.mkdir(parents=True)
        shutil.copyfile(media, target)
        log = root / 'player.log'
        env = os.environ.copy()
        env.update(VEYRA_LOG_FILE=str(log), VEYRA_LOCAL_DATA_DIR=str(root / 'profile'),
                   TEMP=str(root), TMP=str(root), LOCALAPPDATA=str(root / 'local'), APPDATA=str(root / 'roaming'))
        subprocess.run([str(exe), '--managed-portable', '--data-dir', str(root / 'profile'),
                        '--exit-after', '5000', str(target)], cwd=exe.parent, env=env, timeout=60)
        text = log.read_text(encoding='utf-8', errors='replace') if log.exists() else ''
        ok = '[source-file] first-frame' in text and 'demuxer open failed' not in text
        print(('PASS ' if ok else 'FAIL ') + name)
        if not ok:
            failed.append(name)
raise SystemExit(1 if failed else 0)
