#!/bin/bash
# Compressed TAR (.tar.gz/.tgz, .tar.bz2/.tbz2/.tbz, .tar.xz/.txz): opening, extraction, creation,
# in-place save and name handling.
# TABAJARA_LARGE_TGZ_TEST=1 also checks a .tar.gz whose TAR exceeds 4 GiB (gzip ISIZE wraps).
set -euo pipefail
cd "$(dirname "$0")"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/TabajaraCompressedTar.XXXXXX")"
trap 'chmod -R u+rwX "$test_dir"; rm -rf "$test_dir"' EXIT
export TARGZ_TEST_ROOT="$test_dir"
export TABAJARA_7ZZ="${TABAJARA_7ZZ:-$PWD/Resources/Tools/7zz}"
export TABAJARA_LOG_DIRECTORY="$test_dir/logs"
python3 - <<'PY'
import os,pathlib,tarfile,io,json,subprocess
root=pathlib.Path(os.environ['TARGZ_TEST_ROOT']); src=root/'src'/'projeto'
files={}
for n in range(24):
    path=f'pasta {n%3}/ação[{n}]*.txt'; files[path]='conteúdo:'+path
files['bin/run.sh']='#!/bin/sh\necho ok\n'; files['zero.bin']=''
for path,data in files.items():
    f=src/path; f.parent.mkdir(parents=True,exist_ok=True); f.write_text(data,encoding='utf-8')
(src/'bin/run.sh').chmod(0o755); (src/'vazia').mkdir()
for mode,long,short,flag in [('gz','tar.gz','tgz','-z'),('bz2','tar.bz2','tbz2','-j'),('xz','tar.xz','txz','-J')]:
    # Python writer, with ./ prefixes as produced by `tar -C dir .`
    with tarfile.open(str(root/('python.'+long)),'w:'+mode) as t: t.add(src,arcname='./projeto')
    # System tar writer (GNU tar on Linux, bsdtar on macOS), saved with the short extension
    subprocess.run(['tar','-c',flag,'-f',str(root/('system.'+short)),'-C',str(root/'src'),'projeto'],check=True)
    # Python with the short extension (gzip stores "python.tgz" as the member name)
    with tarfile.open(str(root/('python.'+short)),'w:'+mode) as t: t.add(src,arcname='projeto')
import shutil; shutil.copy(root/'system.tbz2',root/'system.tbz')
# A .tgz whose gzip member is named nota.txt and holds no TAR still opens as that member
import gzip
with open(root/'not-tar.tgz','wb') as raw, gzip.GzipFile(filename='nota.txt',mode='wb',fileobj=raw) as g: g.write(b'just text')
(root/'manifest.json').write_text(json.dumps({'projeto/'+k:v for k,v in files.items()},ensure_ascii=False),encoding='utf-8')
for long in ['tar.gz','tar.bz2','tar.xz']:
    data=(root/('python.'+long)).read_bytes(); (root/('truncated.'+long)).write_bytes(data[:len(data)//2])
if os.environ.get('TABAJARA_LARGE_TGZ_TEST')=='1':
    class Zeros(io.RawIOBase):
        def __init__(s,n): s.left=n
        def readable(s): return True
        def readinto(s,b):
            n=min(len(b),s.left); b[:n]=bytes(n); s.left-=n; return n
    size=(4<<30)+12345
    with tarfile.open(str(root/'large.tar.gz'),'w|gz',compresslevel=1) as t:
        i=tarfile.TarInfo('grande/zeros.bin'); i.size=size; t.addfile(i,io.BufferedReader(Zeros(size),1<<20))
PY
swiftc -parse-as-library Sources/ArchiveEngine.swift Tests/CompressedTarTests.swift -o "$test_dir/CompressedTarTests" -module-cache-path "${TMPDIR:-/tmp}/zipdesk-module-cache"
"$test_dir/CompressedTarTests"
